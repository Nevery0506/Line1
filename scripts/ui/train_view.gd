class_name TrainView
extends Control
## 차량 내부 화면 (임시 도형 그래픽).
## - 출발 가속/도착 감속에 맞춰 창밖 풍경 속도가 변하고, 달리는 동안 차체가 흔들린다.
## - 역에 가까워지면 창밖에 승강장이 보이고, 정차하면 출입문이 열린다.
## - 롱시트에 앉은 승객, 서 있는 승객(3줄), 역마다 타고 내리는 승객. 출퇴근 시간엔 늘 꽉 찬다.
## - 환승역: 승객이 한꺼번에 우르르 내린 뒤, 잠시 후 한꺼번에 우르르 탄다 (빈자리도 새 승객이 채운다).
## - 진상 이벤트가 일어나면 근처 승객이 그 진상을 연기한다 (VillainActor)
## - 서 있으면 ←/→(A/D)로 직접 움직이고, 빈자리 앞에 닿으면 자동으로 앉는다. 주변 승객도 빈자리를 노린다.
## - 아주 붐비면 앞줄(카메라 쪽)까지 사람이 들어차 플레이어가 가려진다.
## - 급행이 통과역을 지날 때는 창밖으로 승강장이 휙 지나간다.
## (노선·다음 정차역 정보는 화면 위 열차 위치 정보와 아래 LED 콘솔이 보여 준다)

const WALL := Color("d8dde3")
const CEILING := Color("eef0f2")
const FLOOR := Color("6b6f78")
const SEAT := Color("3d6fb6")
const PRIORITY_SEAT := Color("c8506e")  ## 교통약자 배려석
const DOOR := Color("b4bac3")
const POLE := Color("9ea6b0")
const PLATFORM_WALL := Color("b9b3a6")

const SEAT_W := 150.0       ## 좌석 한 구간 폭 (7인석)
const DOOR_W := 46.0
const MAX_SPEED := 90.0     ## 최고 속도일 때 창밖 풍경 이동(게임 초당 px)
const PEOPLE_SCALE := 3     ## 차내는 가까이서 보는 화면이라 승객을 3배로 그린다
const FRONT_LANE := -1      ## 플레이어보다 앞(카메라 쪽)에 서는 줄
const SIT_REACH := 5.0      ## 빈자리와 이만큼 가까우면 앉는다
const PASS_WINDOW := 6.0    ## 통과역 앞뒤 이 시간(게임 초) 동안 창밖에 승강장이 보인다
const PASS_SIGN_GAP := 170.0

var session: GameSession
var crowd := Crowd.new(2)
var player := Person.new(424242)
var villain := VillainActor.new(crowd)
var _wave_at := -1.0      ## 환승역에서 새 승객이 한꺼번에 타는 시각
var _wave_count := 0

var _scroll: float = 0.0
var _seat_x: float = -1.0       ## 플레이어가 앉은 자리 (앉아 있지 않으면 -1)
var _last_t := -1.0
var _train_id := -1
var _handled_stop := ""
var _front_spawn_pending := false
var _annoy_key := ""           ## 지금 연기 중인 앉은 자리 방해 (seat_annoy)
var _annoy_actor: Person = null
var _annoy_temp := false
var _stood_x: float = -1.0   ## 방금 일어난 자리 (다시 앉으려면 한 번 벗어나야 한다)
var _passing := ""          ## 지금 통과 중인 역 이름 (급행)
var _plat_under := true     ## 창밖 승강장이 지하역인지
var _left_under := false    ## 창밖 왼쪽(지나온 쪽) 풍경이 터널인지
var _right_under := false   ## 창밖 오른쪽(가는 쪽) 풍경이 터널인지
var _portal_x := INF        ## 터널 입구의 화면 x (없으면 INF)
var _river := false         ## 지금 한강 다리 위를 달리는 중
var _bubble_key := ""       ## 지금 말풍선을 띄운 장면 문구
var _bubble_who: Person = null


func _ready() -> void:
	player.is_player = true
	crowd.lanes = 3


## 이 열차의 혼잡도: 시간대·역 혼잡도에 열차마다 차이(급행은 더 붐빈다)를 더한다
func _train_level() -> float:
	var tr := session.train
	if tr.is_limited():
		return 0.08   # 특급: 지정석 손님만, 서 있는 사람 없음
	var bias := (float(absi(tr.id * 7919) % 100) / 100.0 - 0.5) * 0.3
	if tr.is_express():
		bias += 0.1
	return clampf(session.crowd_level() + bias, 0.0, 1.0)


## 플레이어 이동 (main.gd가 ←/→·A/D 입력으로 실제 시간 기준 호출). dir: -1 왼쪽, 1 오른쪽
func move_player(dir: float, real_delta: float) -> void:
	if session == null or not session.can_move() or _seat_x >= 0.0:
		return
	var level := _train_level()
	var spd := lerpf(110.0, 45.0, clampf(level, 0.0, 1.0))   # 붐비면 비집고 가느라 느리다
	player.x = clampf(player.x + dir * spd * real_delta, 12.0, size.x - 12.0)
	player.target_x = player.x
	player.anim_t += real_delta * 6.0


func _process(_delta: float) -> void:
	if session != null and not session.item_used.is_connected(_on_item_used):
		session.item_used.connect(_on_item_used)
	if not is_visible_in_tree() or session == null or session.train == null:
		return
	var t := session.clock.time_sec
	var dt := 0.0 if _last_t < 0.0 else clampf(t - _last_t, 0.0, 10.0)
	_last_t = t
	_scroll += session.train.speed_at(t) * MAX_SPEED * dt
	_update_crowd(dt)
	queue_redraw()


# ── 배치 ───────────────────────────────────────────────────

func _win_top() -> float:
	return 38.0


func _floor_y() -> float:
	return roundf(size.y * 0.80)


## 좌석 구간과 출입문의 x 위치
func _sections() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var x := -40.0
	var k := 0
	while x < size.x:
		out.append({ "seat_x": x, "door_x": x + SEAT_W, "priority": k == 0, "index": k })
		x += SEAT_W + DOOR_W
		k += 1
	return out


func _door_centers() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var limited := session != null and session.train != null and session.train.is_limited()
	for s in _sections():
		if limited and int(s["index"]) % 2 == 1:
			continue   # 특급: 문이 없는 자리
		out.append(s["door_x"] + DOOR_W * 0.5)
	return out


func _seat_positions() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for s in _sections():
		for k in 7:
			out.append(s["seat_x"] + 13.0 + k * 20.5)
	return out


# ── 승객 ───────────────────────────────────────────────────

func _update_crowd(dt: float) -> void:
	var tr := session.train
	var t := session.clock.time_sec
	var level := _train_level()
	crowd.width = size.x
	if tr.vehicle_id() != _train_id:   # 순환선 이어 달리기는 같은 차량이라 승객을 새로 만들지 않는다
		_train_id = tr.vehicle_id()
		_handled_stop = ""
		_seat_x = -1.0
		_stood_x = -1.0
		_build_crowd(level)

	var st := tr.status_at(t)
	var doors_open := false
	if st["phase"] == Train.Phase.DWELLING:
		var door := tr.door_open_at(st["index"], t)
		doors_open = door > 0.6
		var key := "%d:%d" % [tr.id, st["index"]]
		if doors_open and _handled_stop != key:
			_handled_stop = key
			_front_spawn_pending = true
			if session.is_transfer_station(tr.station_at(st["index"])):
				# 환승역: 우르르 내리고, 잠시 뒤 우르르 탄다
				crowd.leave_some(_door_centers(), 0.75)
				_wave_at = t + 7.0
				_wave_count = int(lerpf(8.0, 20.0, level))
			else:
				crowd.leave_some(_door_centers(), 0.15)
				crowd.enter_from_doors(_door_centers(), int(lerpf(2.0, 6.0, level)), _free_seats(0.5))
		if _wave_at > 0.0 and t >= _wave_at and doors_open:
			_wave_at = -1.0
			crowd.enter_from_doors(_door_centers(), _wave_count, _free_seats(0.95))
	else:
		_wave_at = -1.0
	crowd.update(dt, doors_open)
	if player.door_t >= 0.0:
		player.tick_door(dt)
	elif player.is_walking() and _seat_x < 0.0:
		player.step(dt)
	player.show_marker = level < 0.88   # 꽉 찬 열차에서는 내가 어디 있는지 표시하지 않는다
	if not doors_open:
		_top_up_front(level)
	_rivals_seek(dt, level)
	_try_auto_sit()
	_update_player_seat()
	_update_annoy_actor()
	villain.update(session, player)


## 플레이어가 앉으면 가까운 좌석을 차지하고(앉아 있던 승객은 비킨다), 일어나면 다시 선다.
func _update_player_seat() -> void:
	if session.seated and _seat_x < 0.0:
		var best := -1.0
		for sx in _seat_positions():
			if sx > 10.0 and sx < size.x - 10.0 and (best < 0.0 or absf(sx - player.x) < absf(best - player.x)):
				best = sx
		_seat_x = best
		for p in crowd.people.duplicate():
			if p.state == Person.State.SIT and absf(p.x - _seat_x) < 1.0:
				crowd.people.erase(p)
	elif not session.seated and _seat_x >= 0.0:
		player.x = _seat_x
		player.target_x = _seat_x
		_stood_x = _seat_x
		_seat_x = -1.0


## 앉아 있을 때 방해: 앞에 서서 째려보는 어르신 / 옆자리 승객의 동작
func _update_annoy_actor() -> void:
	var a := session.seat_annoy
	var key := "" if a.is_empty() else "%s:%s" % [a["id"], a["until"]]
	if key == _annoy_key:
		if _annoy_actor != null and _annoy_temp and _seat_x >= 0.0:
			_annoy_actor.target_x = _seat_x + 4.0   # 내 앞에 버티고 선다
		return
	# 끝난 연기 정리
	if _annoy_actor != null:
		_annoy_actor.alert = false
		if _annoy_temp:
			_annoy_actor.act = ""
			_annoy_actor.state = Person.State.LEAVE
			_annoy_actor.target_x = -30.0 if _annoy_actor.x < size.x * 0.5 else size.x + 30.0
		else:
			_annoy_actor.act = ""
	_annoy_actor = null
	_annoy_temp = false
	_annoy_key = key
	if a.is_empty() or _seat_x < 0.0:
		return
	if a["actor"] == "front":
		var doors := _door_centers()
		var p := Person.new(crowd.rng.randi(), Crowd._nearest(doors, _seat_x), 0)
		p.elder = bool(a.get("elder", false))
		p.target_x = _seat_x + 4.0
		p.state = Person.State.WALK
		p.act = "glare"
		p.alert = true
		crowd.people.append(p)
		_annoy_actor = p
		_annoy_temp = true
	else:
		var best: Person = null
		for p in crowd.people:
			if p.state == Person.State.SIT and absf(p.x - _seat_x) > 1.0 and (best == null or absf(p.x - _seat_x) < absf(best.x - _seat_x)):
				best = p
		if best == null:
			return
		best.act = str(a.get("act", ""))
		best.facing = 1 if best.x < _seat_x else -1
		best.alert = true
		_annoy_actor = best


## 아이템 연출: 마늘 도시락(주변이 물러나고 근처 좌석이 빈다), 녹음기(우르르 하차)
func _on_item_used(id: String) -> void:
	if session.train == null:
		return
	match id:
		"garlic":
			var freed := false
			var seated_near: Array[Person] = []
			for p in crowd.people:
				if p.is_player or p.state == Person.State.BOARD or p.state == Person.State.LEAVE:
					continue
				var d := p.x - player.x
				if p.state == Person.State.SIT:
					if absf(d) < 90.0:
						seated_near.append(p)
				elif absf(d) < 70.0:
					p.target_x = clampf(player.x + signf(d if d != 0.0 else 1.0) * 85.0, 8.0, size.x - 8.0)
					p.state = Person.State.WALK
					p.sit_on_arrive = false
			seated_near.sort_custom(func(a: Person, b: Person) -> bool: return absf(a.x - player.x) < absf(b.x - player.x))
			for p in seated_near.slice(0, 2):
				p.state = Person.State.LEAVE
				p.lane = crowd.lanes - 1
				p.target_x = -30.0 if p.x < player.x else size.x + 30.0
				freed = true
			if freed:
				player.alert = false
		"recorder":
			crowd.leave_some(_door_centers(), 0.85)
			_wave_at = -1.0


## 비어 있는 좌석인지: 앉은 사람도, 앉으러 가는 사람이 이미 거의 닿은 것도 아니면 빈자리
func _seat_free(sx: float, ignore_walkers: bool) -> bool:
	if _seat_x >= 0.0 and absf(sx - _seat_x) < 1.0:
		return false
	for p in crowd.people:
		if p.state == Person.State.SIT and absf(p.x - sx) < 1.0:
			return false
		if not ignore_walkers and p.sit_on_arrive and absf(p.target_x - sx) < 1.0:
			return false
	return true


func _is_priority_seat(sx: float) -> bool:
	for s in _sections():
		if s["priority"] and sx >= float(s["seat_x"]) and sx <= float(s["seat_x"]) + SEAT_W:
			return true
	return false


## 서 있는 플레이어가 빈자리 앞에 닿으면 앉는다. 그 자리로 오던 승객은 단념하고 선다.
func _try_auto_sit() -> void:
	if not session.can_move() or _seat_x >= 0.0:
		return
	# 방금 일어난 자리는, 그 자리에서 벗어났다가 다시 와야 앉는다 (R로 일어서자마자 다시 앉는 문제)
	if _stood_x >= 0.0:
		if absf(player.x - _stood_x) > SIT_REACH * 2.5:
			_stood_x = -1.0
		else:
			return
	for sx in _seat_positions():
		if absf(sx - player.x) > SIT_REACH or sx < 6.0 or sx > size.x - 6.0 or not _seat_free(sx, true):
			continue
		for p in crowd.people:
			if p.sit_on_arrive and absf(p.target_x - sx) < 1.0:
				p.sit_on_arrive = false
				p.target_x = sx + (14.0 if p.x > sx else -14.0)
		player.x = sx
		session.sit_down(_is_priority_seat(sx))
		return


## 빈자리가 나면 근처에 서 있던 승객이 잠시 뒤 그 자리로 간다 (붐빌수록 빨리 채워진다)
func _rivals_seek(dt: float, level: float) -> void:
	if dt <= 0.0:
		return
	var rate := lerpf(0.04, 0.12, clampf(level, 0.0, 1.0))   # 빈자리 하나당 게임 초당 확률
	for sx in _seat_positions():
		if sx < 6.0 or sx > size.x - 6.0 or not _seat_free(sx, false) or crowd.rng.randf() > rate * dt:
			continue
		var best: Person = null
		for p in crowd.people:
			if p.is_player or p.state != Person.State.WAIT or p.lane == FRONT_LANE:
				continue
			if absf(p.x - sx) < 140.0 and (best == null or absf(p.x - sx) < absf(best.x - sx)):
				best = p
		if best != null:
			best.target_x = sx
			best.sit_on_arrive = true
			best.state = Person.State.WALK


## 아주 붐비면 플레이어 앞줄까지 사람이 찬다 (문이 열렸을 때 들어온 걸로 친다)
func _top_up_front(level: float) -> void:
	if not _front_spawn_pending:
		return
	_front_spawn_pending = false
	var target := int(clampf(inverse_lerp(0.7, 0.92, level), 0.0, 1.0) * 36.0)
	var have := 0
	for p in crowd.people:
		if p.lane == FRONT_LANE and p.state != Person.State.BOARD and p.state != Person.State.LEAVE:
			have += 1
	_add_front(target - have)


## 앞줄 승객 n명. 처음 채울 때(even)는 빈틈없이 고르게 세운다.
func _add_front(n: int, even: bool = false) -> void:
	for k in n:
		var x := crowd.rng.randf_range(8.0, size.x - 8.0)
		if even:
			x = (float(k) + 0.5) * size.x / float(n) + crowd.rng.randf_range(-4.0, 4.0)
		var p := Person.new(crowd.rng.randi(), x, FRONT_LANE)
		p.target_x = p.x
		p.state = Person.State.WAIT
		p.anim_t = crowd.rng.randf() * 3.0
		crowd.people.append(p)


func _build_crowd(level: float) -> void:
	crowd.clear()
	var spots := PackedFloat32Array()
	for s in _sections():
		spots.append(s["door_x"] + 8.0)
		spots.append(s["door_x"] + DOOR_W - 8.0)
		for k in 4:
			spots.append(s["seat_x"] + 20.0 + k * 36.0)
	crowd.spots = spots
	for sx in _seat_positions():
		if crowd.rng.randf() < 0.3 + 0.68 * level:
			var p := Person.new(crowd.rng.randi(), sx, 9)
			p.state = Person.State.SIT
			crowd.people.append(p)
	crowd.fill(int(level * 16.0))
	_front_spawn_pending = false
	_add_front(int(clampf(inverse_lerp(0.7, 0.92, level), 0.0, 1.0) * 36.0), true)
	var doors := _door_centers()
	player.x = doors[mini(1, doors.size() - 1)]
	player.target_x = player.x - 12.0
	player.lane = 0
	player.start_door(true)   # 문으로 들어와 문턱을 넘으며 나타난다


## 비어 있는 좌석 x 위치들 (ratio: 그중 이만큼만 채울 몫으로 돌려준다)
func _free_seats(ratio: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for sx in _seat_positions():
		if sx < 6.0 or sx > size.x - 6.0 or (_seat_x >= 0.0 and absf(sx - _seat_x) < 1.0):
			continue
		var taken := false
		for p in crowd.people:
			if (p.state == Person.State.SIT or p.sit_on_arrive) and absf(p.x - sx) < 1.0 or (p.sit_on_arrive and absf(p.target_x - sx) < 1.0):
				taken = true
				break
		if not taken and crowd.rng.randf() < ratio:
			out.append(sx)
	return out


# ── 그리기 ─────────────────────────────────────────────────

func _draw() -> void:
	if session == null or session.train == null:
		return
	var w := size.x
	var h := size.y
	var font := get_theme_default_font()
	var tr := session.train
	var t := session.clock.time_sec
	var speed := tr.speed_at(t)
	var st := tr.status_at(t)
	var dwelling: bool = st["phase"] == Train.Phase.DWELLING
	var door := tr.door_open_at(st["index"], t) if dwelling else 0.0
	# 달리는 동안 차체가 1px씩 흔들린다
	var bob := 1.0 if speed > 0.3 and int(_scroll / 11.0) % 2 == 0 else 0.0

	var wall_c := WALL if not tr.is_limited() else Color("e8e1d3")   # 특급: 따뜻한 베이지 실내
	draw_rect(Rect2(0, 0, w, h), wall_c)
	draw_rect(Rect2(0, 0, w, 27), CEILING)
	# 천장 조명
	for lx in range(20, int(w), 96):
		draw_rect(Rect2(lx, 4, 56, 3), Color("fffdf0"))

	var win_top := _win_top() + bob
	var win_h := roundf(h * 0.30)
	var floor_y := _floor_y()
	var near_station := tr.near_station_at(t)   # 역 사이 신호 대기 중에는 바깥 풍경 그대로 멈춤
	# 승강장이 창밖에서 어디쯤 있는지: 출발하면 가속하며 서서히 뒤로 빠지고, 도착할 때는 감속하며 들어온다
	var plat := _platform_shift(tr, t)
	var shift: float = plat[0]
	var station_name: String = plat[1]
	_plat_under = plat[2]
	_passing = "" if (near_station or shift != INF) else _passing_station(tr, t)
	_update_env(tr, t)

	# 창밖은 화면 폭 전체에 한 번 그리고, 창문 사이는 벽으로 덮는다
	# (창문마다 따로 그리면 역명판이 창틀에 걸릴 때 사라졌다 나타나며 깜빡인다)
	var band := Rect2(0, win_top, w, win_h)
	if not _passing.is_empty():
		_draw_passing(band)
	else:
		_draw_outside(band, shift, station_name)
	var prev_x := 0.0
	for s in _sections():
		var wx0: float = float(s["seat_x"]) + 10.0
		if wx0 > prev_x:
			draw_rect(Rect2(prev_x, win_top - 1, wx0 - prev_x, win_h + 2), wall_c)
		draw_rect(Rect2(wx0, win_top - 1, SEAT_W - 20, 1), Color("9aa3ad"))          # 창틀
		draw_rect(Rect2(wx0, win_top + win_h, SEAT_W - 20, 1), Color("9aa3ad"))
		prev_x = wx0 + SEAT_W - 20.0
	if prev_x < w:
		draw_rect(Rect2(prev_x, win_top - 1, w - prev_x, win_h + 2), wall_c)

	for s in _sections():
		var sx: float = s["seat_x"]
		var dx: float = s["door_x"]
		# 손잡이
		for k in 4:
			var hx := sx + 20 + k * 36 + bob
			draw_rect(Rect2(hx, 27, 1, 6), POLE)
			draw_rect(Rect2(hx - 3, 33, 7, 3), POLE)
		# 롱시트
		var seat_color: Color = PRIORITY_SEAT if s["priority"] else SEAT
		if tr.is_limited():
			# 특급: 앞을 보는 높은 등받이 좌석 (흰 머리 덮개), 위에는 짐받이
			draw_rect(Rect2(sx + 6, win_top - 7, SEAT_W - 12, 2), Color("9aa3ad"))
			for kx in range(0, int(SEAT_W - 16), 22):
				var bx := sx + 8 + kx
				draw_rect(Rect2(bx, win_top - 5, 1, 4), Color("9aa3ad"))
				draw_rect(Rect2(bx + 12, floor_y - 34, 7, 30), Color("24305a"))       # 등받이
				draw_rect(Rect2(bx + 12, floor_y - 34, 7, 5), Color("f1f3f6"))        # 머리 덮개
				draw_rect(Rect2(bx + 4, floor_y - 12, 15, 5), Color("2d3a6b"))        # 방석
				draw_rect(Rect2(bx + 6, floor_y - 7, 2, 7), Color("4b5563"))          # 다리
		else:
			draw_rect(Rect2(sx + 4, floor_y - 26, SEAT_W - 8, 10), seat_color)
			draw_rect(Rect2(sx + 4, floor_y - 16, SEAT_W - 8, 16), seat_color.darkened(0.35))
		# 특급: 기차처럼 문이 적다 — 하나 걸러 문 자리는 벽과 창
		if tr.is_limited() and int(s.get("index", 0)) % 2 == 1:
			draw_rect(Rect2(dx, win_top - 6, DOOR_W, floor_y - win_top + 6), wall_c)
			draw_rect(Rect2(dx + 4, win_top, DOOR_W - 8, win_h), Color("9aa3ad"))
			continue
		# 출입문 (열리면 바깥 승강장이 보인다)
		var door_rect := Rect2(dx, win_top - 6, DOOR_W, floor_y - win_top + 6)
		if door > 0.0:
			_draw_outside(door_rect, shift, "")
		var slide := roundf(door * (DOOR_W * 0.5 - 3.0))
		var half := DOOR_W * 0.5
		draw_rect(Rect2(dx - slide, door_rect.position.y, half, door_rect.size.y), DOOR)
		draw_rect(Rect2(dx + half + slide, door_rect.position.y, half, door_rect.size.y), DOOR)
		draw_rect(Rect2(dx - slide + 6, win_top, 12, win_h * 0.8), Color("23324d"))
		draw_rect(Rect2(dx + half + slide + 6, win_top, 12, win_h * 0.8), Color("23324d"))
		draw_rect(Rect2(dx - 2, 27, 2, floor_y - 27), POLE)
		# 출입문 위 표시등 (정차 중: 열림 초록, 닫힘 빨강)
		var led := Rect2(dx + 2, 28, DOOR_W - 4, 7)
		draw_rect(led, LedStyle.BG)
		if dwelling:
			draw_rect(Rect2(led.position.x + 3, led.position.y + 2, led.size.x - 6, 3),
					LedStyle.GREEN if door > 0.5 else LedStyle.RED)

	draw_rect(Rect2(0, floor_y, w, h - floor_y), FLOOR)

	# 승객: 앉은 사람 → 서 있는 사람(뒷줄부터) → 플레이어
	var ps := PEOPLE_SCALE
	for p in crowd.people:
		if p.state == Person.State.SIT:
			p.draw(self, Vector2(p.x, floor_y - 17 + bob), true, ps)
	for p in crowd.sorted_for_draw():
		if p.state != Person.State.SIT and p.lane != FRONT_LANE:
			p.draw(self, Vector2(p.x, floor_y + 26 - p.vis_lane() * 9 + bob), false, ps)
	if _seat_x >= 0.0:
		player.draw(self, Vector2(_seat_x, floor_y - 17 + bob), true, ps)
	else:
		player.draw(self, Vector2(player.x, floor_y + 30 + bob), false, ps)
	# 앞줄 승객은 플레이어 앞에 그린다 (꽉 찬 열차에서는 내가 어디 있는지 안 보인다)
	for p in crowd.people:
		if p.state != Person.State.SIT and p.lane == FRONT_LANE:
			p.draw(self, Vector2(p.x, floor_y + 32 + bob), false, ps)

	if session.block_next_alight:
		draw_string(font, Vector2(0, h - 2), "! 출입문 앞이 막혀 있다", HORIZONTAL_ALIGNMENT_CENTER, w, 12, LedStyle.RED)
	_draw_ambient(font, floor_y, bob, win_top)


## 가벼운 장면: 옆 승객 말풍선, 주인공 생각 풍선, 한강 창밖 자막 (휴대전화 메시지는 알림으로 뜬다)
func _draw_ambient(font: Font, floor_y: float, bob: float, win_top: float) -> void:
	var am: Dictionary = session.ambient
	if am.is_empty():
		_bubble_key = ""
		_bubble_who = null
		return
	var kind := str(am.get("kind", ""))
	var text := str(am.get("text", ""))
	var ps := float(PEOPLE_SCALE)
	match kind:
		"river":
			var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 16.0
			var box := Rect2(roundf((size.x - tw) * 0.5), win_top + 4.0, tw, 17.0)
			draw_rect(box, Color(0.05, 0.08, 0.15, 0.72))
			draw_string(font, box.position + Vector2(8, 13), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("f4f1e0"))
		"self":
			var head := Vector2(_seat_x, floor_y - 17 + bob - 16.0 * ps) if _seat_x >= 0.0 \
					else Vector2(player.x, floor_y + 30 + bob - 20.0 * ps)
			_draw_bubble(font, head, text, true)
		"chat":
			if _bubble_key != text or _bubble_who == null or not crowd.people.has(_bubble_who):
				_bubble_key = text
				_bubble_who = _pick_speaker()
			if _bubble_who == null:
				return
			var p := _bubble_who
			var head: Vector2
			if p.state == Person.State.SIT:
				head = Vector2(p.x, floor_y - 17 + bob - 16.0 * ps)
			elif p.lane == FRONT_LANE:
				head = Vector2(p.x, floor_y + 32 + bob - 20.0 * ps)
			else:
				head = Vector2(p.x, floor_y + 26 - p.vis_lane() * 9 + bob - 20.0 * ps)
			_draw_bubble(font, head, text, false)


## 말풍선을 띄울 승객: 화면 안에 있는 사람 중 플레이어와 조금 떨어진 사람
func _pick_speaker() -> Person:
	var cands: Array[Person] = []
	for p in crowd.people:
		if p.act == "pigeon" or p.alpha < 0.9:
			continue
		if p.x > 70.0 and p.x < size.x - 70.0 and absf(p.x - player.x) > 30.0:
			cands.append(p)
	if cands.is_empty():
		return null
	return cands[absi(hash(_bubble_key)) % cands.size()]


func _wrap(font: Font, text: String, max_w: float, fs: int) -> PackedStringArray:
	var lines := PackedStringArray()
	var cur := ""
	for word in text.split(" "):
		var cand := word if cur.is_empty() else cur + " " + word
		if not cur.is_empty() and font.get_string_size(cand, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
			lines.append(cur)
			cur = word
		else:
			cur = cand
	if not cur.is_empty():
		lines.append(cur)
	return lines


func _draw_bubble(font: Font, head: Vector2, text: String, thought: bool) -> void:
	const FS := 10
	var lines := _wrap(font, text, 170.0, FS)
	var tw := 0.0
	for ln in lines:
		tw = maxf(tw, font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x)
	var bw := tw + 12.0
	var bh := lines.size() * 12.0 + 6.0
	var tail := 10.0
	var bx := clampf(head.x - bw * 0.5, 4.0, size.x - bw - 4.0)
	var by := maxf(30.0, head.y - tail - bh)
	var bg := Color("e8f0ff") if thought else Color("fffdf5")
	var edge := Color("6b7a99") if thought else Color("3a3f48")
	var box := Rect2(roundf(bx), roundf(by), roundf(bw), roundf(bh))
	draw_rect(box.grow(1.0), edge)
	draw_rect(box, bg)
	if thought:
		# 생각 풍선: 동그라미 두 개
		draw_rect(Rect2(head.x - 2, box.end.y + 3, 4, 3), edge)
		draw_rect(Rect2(head.x - 1, box.end.y + 7, 2, 2), edge)
	else:
		var tx := clampf(head.x, box.position.x + 6.0, box.end.x - 8.0)
		for k in 4:
			draw_rect(Rect2(tx - 3 + k, box.end.y + k, 6 - k * 2 + 1, 1), edge)
			draw_rect(Rect2(tx - 2 + k, box.end.y + k - 1, maxf(1.0, 4 - k * 2 + 1), 1), bg)
	for i in lines.size():
		draw_string(font, box.position + Vector2(6, 11 + i * 12), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, FS,
				Color("2a3350") if thought else Color("262a31"))


## 한강 다리 위: 멀리 강 건너 빌딩, 반짝이는 강물, 휙휙 지나가는 다리 트러스
func _draw_river(r: Rect2, sky: Color) -> void:
	var water_y := r.position.y + r.size.y * 0.52
	var far := Rect2(r.position.x, r.position.y, r.size.x, water_y - r.position.y)
	StationArt.draw_city(self, far, _scroll * 0.08, _scroll * 0.15, sky, 3)
	var night := clampf((0.55 - sky.v) / 0.3, 0.0, 1.0)
	var water := Color("3f6e96").lerp(Color("142238"), night).lerp(sky, 0.18)
	draw_rect(Rect2(r.position.x, water_y, r.size.x, r.end.y - water_y), water)
	# 물결 반짝임
	var glint := sky.lightened(0.35) if night < 0.5 else Color("f6d27a")
	for k in 14:
		var gx := fposmod(float(k) * 53.0 - _scroll * (0.5 + 0.08 * float(k % 3)), r.size.x + 40.0) + r.position.x - 20.0
		var gy := water_y + 4.0 + float((k * 7) % int(maxf(6.0, r.end.y - water_y - 6.0)))
		draw_rect(Rect2(gx, gy, 8.0 + float(k % 3) * 4.0, 1), Color(glint, 0.55))
	# 다리 트러스 (가깝게, 빠르게)
	var near := _scroll * 1.6
	var pk := int(floor((r.position.x + near) / 48.0))
	var px := pk * 48.0 - near
	var steel := Color("5a626e").lerp(Color("2a2f38"), night)
	draw_rect(Rect2(r.position.x, r.position.y + 2, r.size.x, 2), steel)
	while px < r.end.x:
		if px >= r.position.x and px + 2.0 <= r.end.x:
			draw_rect(Rect2(px, r.position.y + 2, 2, r.size.y - 2), steel)
		var mx := px + 24.0
		if mx >= r.position.x and mx + 1.0 <= r.end.x:
			for yy in range(0, int(r.size.y * 0.45), 3):
				var dx := float(yy) * 0.5
				if mx - dx >= r.position.x and mx + dx + 1.0 <= r.end.x:
					draw_rect(Rect2(mx - dx, r.position.y + 4 + yy, 1, 2), steel)
					draw_rect(Rect2(mx + dx, r.position.y + 4 + yy, 1, 2), steel)
		px += 48.0
	draw_rect(Rect2(r.position.x, r.end.y - 4, r.size.x, 4), steel.darkened(0.2))


const ACCEL_SEC := 25.0      ## Train.speed_at과 같은 가속·감속 시간
const PLATFORM_EXTRA := 260.0  ## 승강장 길이 = 화면 폭 + 이만큼

## [승강장 위치(화면 x 이동량, 없으면 INF), 그 역 이름]. 0이면 승강장이 창밖에 딱 맞게 서 있다.
## 출발 뒤에는 왼쪽(뒤)으로, 도착 전에는 오른쪽(앞)에 있다. 속도 곡선을 적분한 거리만큼.
func _platform_shift(tr: Train, t: float) -> Array:
	var st := tr.status_at(t)
	var i: int = st["index"]
	var net := session.network
	if st["phase"] == Train.Phase.DWELLING:
		return [0.0, net.station_name(tr.station_at(i)), net.is_underground(tr.station_at(i))]
	if st["phase"] != Train.Phase.RUNNING:
		return [INF, "", false]
	var reach := size.x * 0.5 + (size.x + PLATFORM_EXTRA) * 0.5 + 40.0   # 이보다 멀면 승강장이 안 보인다
	var nxt := tr.next_stop_index(i)
	if nxt >= 0:
		var ra := tr.arr(nxt) - t
		var w := tr.signal_window(nxt)
		var d := INF
		if w != Vector2.ZERO and t > w.y:
			d = MAX_SPEED * 0.35 * maxf(ra, 0.0)          # 신호가 풀린 뒤 천천히 들어온다
		elif w == Vector2.ZERO and ra < ACCEL_SEC:
			d = MAX_SPEED * ra * ra / (2.0 * ACCEL_SEC)
		if d < reach:
			return [d, net.station_name(tr.station_at(nxt)), net.is_underground(tr.station_at(nxt))]
	var prv := tr.prev_stop_index(i - 1)
	if prv >= 0:
		var dd := t - tr.dep(prv)
		if dd >= 0.0 and dd < ACCEL_SEC:
			var d2 := MAX_SPEED * dd * dd / (2.0 * ACCEL_SEC)
			if d2 < reach:
				return [-d2, net.station_name(tr.station_at(prv)), net.is_underground(tr.station_at(prv))]
	return [INF, "", false]


## 창밖: 달리는 중에는 하늘·건물·전신주, 역 근처에서는 승강장(shift만큼 밀려서, 일부만 보일 수도 있다).
func _draw_outside(r: Rect2, shift: float, station_name: String) -> void:
	var a := INF
	var b := -INF
	if shift != INF:
		var plen := size.x + PLATFORM_EXTRA
		a = size.x * 0.5 - plen * 0.5 + shift
		b = a + plen
	var x0 := maxf(r.position.x, a)
	var x1 := minf(r.end.x, b)
	if x0 > r.position.x or x1 < r.end.x:
		_draw_running(r)
	if x1 > x0:
		_draw_platform(Rect2(x0, r.position.y, x1 - x0, r.size.y), a, station_name, _plat_under)


## 승강장 벽·기둥·노란 선·역명판. a = 승강장 왼쪽 끝의 화면 x (기둥·역명판이 승강장과 함께 움직인다)
func _draw_platform(r: Rect2, a: float, station_name: String, under: bool = true) -> void:
	var k0 := int(floor((r.position.x - a) / 40.0))
	var lc := session.network.line_color(session.train.station_at(0))
	if under:
		# 지하역: 모든 역 같은 붉은 벽돌 벽 + 호선 색 띠 (승강장과 함께 움직인다)
		StationArt.draw_bricks(self, r, a)
		if not station_name.is_empty():
			draw_rect(Rect2(r.position.x, r.position.y + 11, r.size.x, 7), lc)
	else:
		# 지상역: 하늘 + 지붕(캐노피) + 가는 기둥 + 뒤쪽 난간
		var sky := _sky_color()
		draw_rect(r, sky)
		StationArt.draw_city(self, Rect2(r.position.x, r.position.y + 6, r.size.x, r.size.y - 19), -a * 0.2, -a * 0.45, sky)
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 5), Color("59606b"))
		draw_rect(Rect2(r.position.x, r.position.y + 5, r.size.x, 1), Color("3a3f48"))
		var x2 := a + k0 * 80.0
		while x2 < r.end.x:
			if x2 >= r.position.x and x2 + 2.0 <= r.end.x:
				draw_rect(Rect2(x2, r.position.y + 5, 2, r.size.y - 11), Color("6b7280"))
			x2 += 80.0
		draw_rect(Rect2(r.position.x, r.end.y - 13, r.size.x, 1), Color("aab1ba"))
		draw_rect(Rect2(r.position.x, r.end.y - 10, r.size.x, 1), Color("aab1ba"))
	draw_rect(Rect2(r.position.x, r.end.y - 6, r.size.x, 6), Color("f2c230").darkened(0.2))
	if station_name.is_empty():
		return
	# 역명판: 섰을 때 창문 가운데에 오도록 (창문 간격마다 하나씩, 승강장과 함께 움직인다)
	var secs := _sections()
	var gap := SEAT_W + DOOR_W
	var c0 := size.x * 0.5
	if secs.size() >= 2:
		gap = float(secs[1]["seat_x"]) - float(secs[0]["seat_x"])
		c0 = float(secs[0]["seat_x"]) + SEAT_W * 0.5
	var a0 := size.x * 0.5 - (size.x + PLATFORM_EXTRA) * 0.5   # 섰을 때 승강장 왼쪽 끝
	var first := c0 + (a - a0)
	var j0 := int(floor((r.position.x - first) / gap)) - 1
	for j in range(j0, j0 + 3 + int(r.size.x / gap)):
		var sign := Rect2(first + j * gap - 40.0, r.position.y + 6, 80, 17)
		if sign.end.x <= r.position.x or sign.position.x >= r.end.x:
			continue
		StationArt.draw_pill(self, sign, station_name, "", "", lc, get_theme_default_font(), false)


## 달리는 중의 창밖: 터널 입구 앞뒤로 지하(터널)·지상(하늘) 풍경을 나눠 그린다
func _draw_running(r: Rect2) -> void:
	var px := clampf(_portal_x, r.position.x, r.end.x)
	if px > r.position.x:
		_draw_env(Rect2(r.position.x, r.position.y, px - r.position.x, r.size.y), _left_under)
	if px < r.end.x:
		_draw_env(Rect2(px, r.position.y, r.end.x - px, r.size.y), _right_under)
	if _portal_x > r.position.x and _portal_x < r.end.x:
		# 터널 입구: 콘크리트 테두리
		draw_rect(Rect2(_portal_x - 3, r.position.y, 6, r.size.y), Color("7b7f86"))
		draw_rect(Rect2(_portal_x - 1, r.position.y, 2, r.size.y), Color("50545b"))


func _draw_env(r: Rect2, under: bool) -> void:
	if under:
		_draw_tunnel(r)
	else:
		_draw_scenery(r)


## 지금 달리는 구간이 지하인지 지상인지, 사이 구간이면 터널 입구가 화면 어디쯤인지
func _update_env(tr: Train, t: float) -> void:
	var net := session.network
	_portal_x = INF
	var st := tr.status_at(t)
	if st["phase"] == Train.Phase.DWELLING:
		_left_under = net.is_underground(tr.station_at(st["index"]))
		_right_under = _left_under
		return
	_river = false
	var pos := tr.position_at(t)
	if pos.is_empty():
		_left_under = false
		_right_under = false
		return
	var a: int = pos["a"]
	var b: int = pos["b"]
	_left_under = net.is_underground(tr.station_at(a))
	_right_under = net.is_underground(tr.station_at(b))
	_river = a != b and AmbientDirector.shared().is_river(tr.station_at(a), tr.station_at(b))
	if _left_under != _right_under:
		# 구간 가운데쯤의 터널 입구가 앞(오른쪽)에서 다가와 뒤(왼쪽)로 지나간다
		var seg_px := maxf(600.0, tr.run_sec[a] * MAX_SPEED * 0.6)
		_portal_x = size.x * 0.5 - (float(pos["f"]) - 0.5) * seg_px
		if _portal_x < -20.0:
			_left_under = _right_under
		elif _portal_x > size.x + 20.0:
			_right_under = _left_under


## 지상: 하늘·먼 건물·전신주 (화면 기준 위치라 잘라 그려도 무늬가 어긋나지 않는다)
func _draw_scenery(r: Rect2) -> void:
	var sky := _sky_color()
	draw_rect(r, sky)
	if _river:
		_draw_river(r, sky)
		return
	# 빌딩 숲 두 겹 (먼 층은 천천히, 가까운 층은 조금 빠르게)
	StationArt.draw_city(self, Rect2(r.position.x, _win_top() - 2.0, r.size.x, r.end.y - 6.0 - _win_top() + 2.0).intersection(r),
			_scroll * 0.18, _scroll * 0.45, sky)
	var near := _scroll * 1.6
	var pk := int(floor((r.position.x + near) / 70.0))
	var px := pk * 70.0 - near
	while px < r.end.x:
		if px >= r.position.x and px + 2.0 <= r.end.x:
			draw_rect(Rect2(px, r.position.y, 2, r.size.y), Color("3a3f48"))
		px += 70.0
	draw_rect(Rect2(r.position.x, r.end.y - 6, r.size.x, 6), Color("4a4f57"))


## 지하: 어두운 터널 벽, 휙휙 지나가는 터널 조명, 케이블, 가끔 신호등
func _draw_tunnel(r: Rect2) -> void:
	draw_rect(r, Color("1c1f25"))
	draw_rect(Rect2(r.position.x, r.position.y + 6, r.size.x, 1), Color("2e333b"))
	draw_rect(Rect2(r.position.x, r.position.y + 9, r.size.x, 1), Color("2a2e35"))
	draw_rect(Rect2(r.position.x, r.end.y - 6, r.size.x, 6), Color("15171b"))
	var near := _scroll * 1.6
	var k := int(floor((r.position.x + near) / 110.0))
	var lx := k * 110.0 - near
	var ly := r.position.y + r.size.y * 0.38
	while lx < r.end.x:
		var x0 := maxf(lx - 6.0, r.position.x)
		var x1 := minf(lx + 18.0, r.end.x)
		if x1 > x0:
			draw_rect(Rect2(x0, ly - 3, x1 - x0, 9), Color(1.0, 0.93, 0.7, 0.10))   # 불빛 번짐
		var l0 := maxf(lx, r.position.x)
		var l1 := minf(lx + 12.0, r.end.x)
		if l1 > l0:
			draw_rect(Rect2(l0, ly, l1 - l0, 3), Color("ffe9a8"))
		if absi(k) % 7 == 3 and lx + 40.0 >= r.position.x and lx + 44.0 <= r.end.x:
			draw_rect(Rect2(lx + 40.0, r.end.y - 16, 4, 4), Color("35d07f"))   # 신호등
		lx += 110.0
		k += 1


## 급행이 서지 않는 역을 지나는 중이면 그 역 이름
func _passing_station(tr: Train, t: float) -> String:
	var st := tr.status_at(t)
	if st["phase"] != Train.Phase.RUNNING:
		return ""
	var i: int = st["index"]
	for k in [i - 1, i]:
		if k <= 0 or k > tr.last_index() or tr.stops_at_index(k):
			continue
		if absf(tr.arr(k) - t) <= PASS_WINDOW:
			return session.network.station_name(tr.station_at(k))
	return ""


## 통과역: 승강장 기둥·역명판·기다리는 사람들이 빠르게 휙휙 지나간다 (창문마다 같은 장면을 이어 그린다)
func _draw_passing(r: Rect2) -> void:
	var lc := session.network.line_color(session.train.station_at(0))
	var under := _left_under or _right_under
	if under:
		StationArt.draw_bricks(self, r, -_scroll * 1.6)
		draw_rect(Rect2(r.position.x, r.position.y + 10, r.size.x, 6), lc)
	else:
		var sky := _sky_color()   # 지상 통과역: 하늘·빌딩과 지붕
		draw_rect(r, sky)
		StationArt.draw_city(self, Rect2(r.position.x, r.position.y + 5, r.size.x, r.size.y - 11), _scroll * 0.18, _scroll * 0.45, sky)
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 5), Color("59606b"))
	if not under:
		var x := -fmod(_scroll * 1.6, 28.0)
		while x < r.end.x:
			if x >= r.position.x:
				draw_rect(Rect2(x, r.position.y + 5, 2, r.size.y - 5), Color("6b7280"))
			x += 28.0
	# 승강장에서 기다리는 사람들 (흐릿한 덩어리)
	var px := -fmod(_scroll * 1.6, 19.0)
	var idx := int(floor(_scroll * 1.6 / 19.0))
	while px < r.end.x:
		var hgt := 9.0 + float(absi(idx * 7919) % 6)
		var x0 := maxf(px, r.position.x)
		var x1 := minf(px + 8.0, r.end.x)
		if x1 > x0 and absi(idx * 31) % 3 != 0:
			draw_rect(Rect2(x0, r.end.y - 6 - hgt, x1 - x0, hgt), Color("4b5563").lerp(PLATFORM_WALL, 0.3))
		px += 19.0
		idx += 1
	# 역명판
	var font := get_theme_default_font()
	var sx := -fmod(_scroll * 1.6, PASS_SIGN_GAP)
	while sx < r.end.x:
		var sign := Rect2(sx, r.position.y + 5, 70, 16)
		if sign.end.x > r.position.x and sign.position.x < r.end.x:
			StationArt.draw_pill(self, sign, _passing, "", "", lc, font, false)
		sx += PASS_SIGN_GAP
	draw_rect(Rect2(r.position.x, r.end.y - 6, r.size.x, 6), Color("f2c230").darkened(0.2))


## 시간대에 따른 하늘색 (새벽 → 낮 → 노을 → 밤)
func _sky_color() -> Color:
	var hour := fmod(session.clock.time_sec / 3600.0, 24.0)
	var day := Color("8fb8de")
	var dusk := Color("d98b5f")
	var night := Color("1b2540")
	if hour < 5.5 or hour > 20.0:
		return night
	if hour < 7.0:
		return night.lerp(day, (hour - 5.5) / 1.5)
	if hour < 17.5:
		return day
	if hour < 19.0:
		return day.lerp(dusk, (hour - 17.5) / 1.5)
	return dusk.lerp(night, (hour - 19.0) / 1.0)
