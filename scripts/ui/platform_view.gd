class_name PlatformView
extends Control
## 승강장 화면 (임시 도형 그래픽).
## - 열차 접근(감속) → 정차 → 출입문·스크린도어 열림/닫힘 → 출발(가속) 애니메이션
##   열차는 왼쪽에서 들어와 오른쪽으로 떠난다 = 역명판의 "다음역 ▶" 방향 (차내 창밖 풍경 방향과도 같다)
## - 승객: 스크린도어 양옆마다 줄을 서서 대기 (맨 앞부터 타고 뒷사람이 앞으로), 하차 승객은 줄 앞쪽으로 흩어진다
##   환승역에서는 한꺼번에 많이 내린다. 플레이어도 줄 하나에 서 있다.
## - 진상 이벤트가 일어나면 근처 승객이 그 진상을 연기한다 (VillainActor)
## 도트 그림이 준비되면 _draw_*() 함수들을 스프라이트 그리기로 교체하면 된다.

const WALL := Color("2b2f3a")
const CEILING_LIGHT := Color("f4f1d0")
const FLOOR := Color("55575d")
const SAFETY_LINE := Color("f2c230")
const TRACK := Color("121419")
const PSD_FRAME := Color("8f98a3")
const PSD_GLASS := Color(0.75, 0.85, 0.95, 0.12)
const PSD_DOOR := Color(0.75, 0.85, 0.95, 0.22)
const CAR_BODY := Color("c9ced6")
const CAR_GAP := Color("2a2d33")
const CAR_WINDOW := Color("1d2a44")
const CAR_DOOR := Color("aeb4bd")
const EXPRESS_RED := Color("d7263d")

const CAR_W := 160.0
const CARS := 10
const DOOR_W := 28.0
const APPROACH_SEC := 18.0   ## 접근 애니메이션 길이(게임 초)
const DEPART_SEC := 18.0
const PEOPLE_SCALE := 2      ## 열차 높이 대비 실제 사람 키 비율에 맞춘 배율
const PASS_BEFORE := 6.0     ## 통과 열차: 지나가는 시각 앞뒤로 보이는 시간(게임 초)
const PASS_AFTER := 6.0
const PASS_SPEED := 190.0    ## 통과 속도 (게임 초당 픽셀, 보통 속도로 약 1.6초에 10량이 지나간다)

var session: GameSession
var crowd := Crowd.new(1)
var player := Person.new(424242)
var villain := VillainActor.new(crowd)

var _crowd_key := ""
var _last_t := -1.0
var _spawn_timer := 0.0
var _handled_doors: Dictionary = {}  ## 이미 승하차 처리한 "열차id:역" 키
var _player_boarding := false        ## 플레이어가 문으로 들어가는 중 (탑승 직후 잠깐 승강장 화면을 보여 준다)
var emerge_player := false           ## 다음에 승강장을 만들 때 플레이어가 열차 문에서 내려오며 나타난다


## 탑승 연출: 플레이어가 가장 가까운 문으로 걸어가 문턱을 넘어 사라진다
func play_board() -> void:
	if not crowd.people.has(player):
		return
	_player_boarding = true
	player.spot = -1
	player.lane = 0
	player.delay = 0.0
	player.target_x = Crowd._nearest(_open_door_centers(), player.x)
	player.state = Person.State.BOARD


func end_board() -> void:
	_player_boarding = false
	crowd.people.erase(player)
	player.alpha = 1.0
	player.lift = 0.0
	player.door_t = -1.0
	_crowd_key = ""   # 다음에 승강장에 서면 새로 만든다


func _ready() -> void:
	player.is_player = true
	crowd.queue_mode = true
	crowd.max_depth = 5


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or session == null:
		return
	var t := session.clock.time_sec
	var dt := 0.0 if _last_t < 0.0 else clampf(t - _last_t, 0.0, 10.0)
	_last_t = t
	_update_crowd(dt)
	queue_redraw()


# ── 배치 ───────────────────────────────────────────────────

func _track_top() -> float:
	return roundf(size.y * 0.36)


func _floor_y() -> float:
	return roundf(size.y * 0.74)


## 지금 서 있는 열차가 실제로 여는 문 (특급은 칸마다 문이 하나라서 스크린도어도 하나 걸러 하나만 열린다)
func _open_door_centers() -> PackedFloat32Array:
	var info := _platform_train()
	var all := _door_centers()
	if info.is_empty() or not (info["train"] as Train).is_limited():
		return all
	var out := PackedFloat32Array()
	for k in all.size():
		if k % 2 == 0:
			out.append(all[k])
	return out


func _door_centers() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var x := CAR_W * 0.25
	while x < size.x:
		out.append(x)
		x += CAR_W * 0.5
	return out


## 현재 승강장에 보이는 열차와 애니메이션 상태
func _platform_train() -> Dictionary:
	var info := session.scheduler.train_near_platform(session.station_id, session.direction,
			session.clock.time_sec, APPROACH_SEC, DEPART_SEC, session.platform_filter())
	if info.is_empty():
		return {}
	var tr: Train = info["train"]
	var i: int = info["index"]
	var t := session.clock.time_sec
	var leave := tr.dep(i) if i < tr.last_index() else tr.arr(i) + 60.0
	var ox := 0.0
	if t < tr.arr(i):
		var p := 1.0 - (tr.arr(i) - t) / APPROACH_SEC          # 0 → 1
		ox = -(1.0 - _ease_out(p)) * (CAR_W * CARS)             # 왼쪽(이전역 쪽)에서 감속하며 들어옴
	elif t > leave:
		var p := (t - leave) / DEPART_SEC
		ox = _ease_in(p) * (size.x + 40.0)                      # 오른쪽(다음역 쪽)으로 가속하며 나감
	info["offset"] = roundf(ox)
	info["door"] = tr.door_open_at(i, t)
	return info


static func _ease_out(p: float) -> float:
	p = clampf(p, 0.0, 1.0)
	return 1.0 - (1.0 - p) * (1.0 - p) * (1.0 - p)


static func _ease_in(p: float) -> float:
	p = clampf(p, 0.0, 1.0)
	return p * p


# ── 승객 ───────────────────────────────────────────────────

## 비둘기 호루라기: 비둘기 떼가 날아들고, 내 줄 앞사람들이 흩어져 내가 맨 앞에 선다
func _on_item_used(id: String) -> void:
	if id != "whistle" or player.spot < 0:
		return
	for p in crowd.people:
		if p.is_player or p.spot != player.spot or p.lane >= player.lane:
			continue
		p.spot = -1
		p.state = Person.State.LEAVE
		p.target_x = -30.0 if p.x < size.x * 0.5 else size.x + 30.0
		p.alert = true
	player.lane = 0
	for k in 4:
		var bird := Person.new(crowd.rng.randi(), player.x + crowd.rng.randf_range(-50.0, 50.0), crowd.max_depth + 1)
		bird.act = "pigeon"
		bird.state = Person.State.LEAVE
		bird.speed = 18.0 + crowd.rng.randf() * 10.0
		bird.target_x = -30.0 if crowd.rng.randf() < 0.5 else size.x + 30.0
		crowd.people.append(bird)


func _update_crowd(dt: float) -> void:
	if not session.item_used.is_connected(_on_item_used):
		session.item_used.connect(_on_item_used)
	var key := "%s:%d" % [session.station_id, session.direction]
	var level := session.crowd_level()
	var target := int(lerpf(8.0, 42.0, level))
	crowd.width = size.x
	if key != _crowd_key:
		_crowd_key = key
		crowd.clear()
		crowd.spots = PackedFloat32Array()
		for d in _door_centers():
			crowd.spots.append(d - DOOR_W * 0.5 - 8.0)
			crowd.spots.append(d + DOOR_W * 0.5 + 8.0)
		crowd.fill(target)
		# 플레이어는 가운데쯤 줄의 맨 뒤에 선다
		var mid := clampi(crowd.spots.size() / 2 - 1, 0, crowd.spots.size() - 1)
		player.spot = mid
		player.lane = crowd.queue_counts()[mid] if not crowd.spots.is_empty() else 0
		player.lane_vis = -1.0
		player.x = crowd.spots[mid] if not crowd.spots.is_empty() else size.x * 0.5
		player.target_x = player.x
		player.state = Person.State.WAIT
		player.alpha = 1.0
		player.lift = 0.0
		player.door_t = -1.0
		player.delay = 0.0
		if emerge_player:
			# 방금 내렸다: 문에서 내려와 승강장 앞쪽에 선다
			emerge_player = false
			var doors := _door_centers()
			player.spot = -1
			player.x = Crowd._nearest(doors, size.x * 0.5)
			player.target_x = player.x + 10.0
			player.lane = crowd.max_depth
			player.lane_vis = 0.0
			player.state = Person.State.WALK
			player.start_door(true)
		crowd.people.append(player)

	var info := _platform_train()
	var doors_open := false
	if not info.is_empty():
		var tr: Train = info["train"]
		doors_open = info["door"] > 0.6
		var hkey := "%d:%d" % [tr.id, info["index"]]
		if doors_open and not _handled_doors.has(hkey):
			_handled_doors[hkey] = true
			var transfer := session.is_transfer_station(session.station_id)
			var off := int(lerpf(10.0, 30.0, level)) if transfer else int(lerpf(4.0, 14.0, level))
			var odoors := _open_door_centers()
			var unload := crowd.spawn_alight(odoors, off)
			if info["index"] < tr.last_index():
				# 내릴 사람이 다 내린 뒤, 줄 맨 앞부터 차례로 탄다 (특급은 표 있는 몇 사람만)
				var ratio := 0.3 if session.is_train_blocked(tr) else 0.9
				if tr.is_limited():
					ratio = 0.08
				crowd.board_all(odoors, ratio, unload * 0.6)

	_spawn_timer -= dt
	if _spawn_timer <= 0.0 and crowd.waiting_count() < target:
		crowd.spawn_walk_in(1 if level < 0.7 else 2)
		_spawn_timer = randf_range(0.8, 2.5) / maxf(level, 0.2)
	# 급행이 통과하는 동안 승객들이 바람에 흔들린다
	var passing := info.is_empty() and not session.scheduler.train_passing(session.station_id, session.direction, session.clock.time_sec, PASS_BEFORE * 0.5, PASS_AFTER * 0.5).is_empty()
	for p in crowd.people:
		p.jostle = 1.0 if passing else 0.0
	crowd.update(dt, doors_open)
	# 내려서 문 앞에 선 플레이어는 곧 줄 하나에 가서 선다
	if not _player_boarding and player.state == Person.State.WAIT and player.spot < 0 and crowd.people.has(player):
		if crowd.join_queue(player):
			player.state = Person.State.WALK
	villain.update(session, player)


# ── 그리기 ─────────────────────────────────────────────────

func _draw() -> void:
	if session == null:
		return
	var w := size.x
	var h := size.y
	var font := get_theme_default_font()
	var track_top := _track_top()
	var floor_y := _floor_y()

	var under := session.network.is_underground(session.station_id)
	var track_rect := Rect2(0, track_top, w, floor_y - track_top)
	if under:
		# 지하역: 모든 역 같은 붉은 벽돌 벽 (선로 건너편 벽은 조금 어둡게)
		draw_rect(Rect2(0, 0, w, h), WALL)
		StationArt.draw_bricks(self, Rect2(0, 0, w, track_top), 0.0)
		StationArt.draw_bricks(self, track_rect, 0.0, 0.45)
		draw_rect(Rect2(0, floor_y - 6, w, 6), TRACK)
	else:
		# 지상역: 하늘·먼 건물, 지붕(캐노피)과 기둥, 선로 건너편 난간
		var sky := _sky_color()
		draw_rect(Rect2(0, 0, w, floor_y), sky)
		var seed := absi(hash(session.station_id)) % 997   # 역마다 다른 동네 풍경
		StationArt.draw_city(self, Rect2(0, 12, w, track_top - 4), float(seed * 13 % 400), float(seed * 29 % 600), sky, seed)
		draw_rect(Rect2(0, track_top + 6, w, 2), Color("8a9099"))      # 건너편 난간
		draw_rect(Rect2(0, track_top + 12, w, 1), Color("8a9099"))
		draw_rect(Rect2(0, floor_y - 10, w, 10), Color("4a4f57"))       # 자갈·선로
		draw_rect(Rect2(0, floor_y - 7, w, 1), Color("9aa0a8"))
		draw_rect(Rect2(0, 0, w, 10), Color("59606b"))                  # 지붕
		draw_rect(Rect2(0, 10, w, 2), Color("3a3f48"))
		for x in range(40, int(w), 160):
			draw_rect(Rect2(x, 12, 4, track_top - 16), Color("6b7280"))  # 지붕 기둥
	var info := _platform_train()
	var door := 0.0
	if not info.is_empty():
		door = info["door"]
		_draw_train(info["train"], track_rect, info["offset"], door, font)
	else:
		# 서 있는 열차가 없을 때 급행이 서지 않고 휙 지나간다
		var pinfo := session.scheduler.train_passing(session.station_id, session.direction, session.clock.time_sec, PASS_BEFORE, PASS_AFTER)
		if not pinfo.is_empty():
			var dtp: float = session.clock.time_sec - float(pinfo["pass_t"])
			var ox := roundf(dtp * PASS_SPEED - CAR_W * CARS * 0.5 + size.x * 0.5)
			_draw_train(pinfo["train"], track_rect, ox, 0.0, font)
			# 바람에 흔들리는 사람들 · 속도선
			for k in 8:
				var ly := track_top + 10.0 + k * 9.0
				var lx := fmod(session.clock.time_sec * 900.0 + k * 97.0, w + 200.0) - 100.0
				draw_rect(Rect2(lx, ly, 40, 1), Color(1, 1, 1, 0.35))

	_draw_screen_doors(track_top, floor_y, door, not info.is_empty() and (info["train"] as Train).is_limited())

	# 승강장 바닥 + 안전선
	draw_rect(Rect2(0, floor_y, w, h - floor_y), FLOOR)
	draw_rect(Rect2(0, floor_y, w, 3), SAFETY_LINE)
	for d in _door_centers():
		draw_rect(Rect2(d - DOOR_W * 0.5, floor_y + 3, DOOR_W, 2), Color("8a8f98"))  # 탑승 위치 표시

	# 승객 (뒷줄부터)
	# 줄 맨 앞(스크린도어 쪽)부터 그려야 뒷사람이 앞에 보인다
	for p in crowd.sorted_for_draw(false):
		if p.is_player and session.player_state != GameSession.PlayerState.ON_PLATFORM and not _player_boarding:
			continue
		var feet_y := minf(size.y - 16.0, floor_y + 12.0 + p.vis_lane() * 8.0)
		p.draw(self, Vector2(p.x, feet_y), false, PEOPLE_SCALE)

	var sign_w := _sign_width(font)
	_draw_station_sign(Rect2(roundf((w - sign_w) * 0.5), 6, sign_w, 44), font)
	# 승강장이 나뉜 역: 승강장 번호와 이 승강장에 서는 열차
	var net := session.network
	if net.platform_count(session.station_id) > 1:
		var plate := Rect2(6, 52, 26, 26)   # 역명판 띠를 가리지 않게 왼쪽 아래
		draw_rect(plate, Color("1b1f27"))
		draw_rect(plate.grow(-2), Color("f2c230"))
		draw_string(font, Vector2(plate.position.x, plate.position.y + 20), str(session.platform), HORIZONTAL_ALIGNMENT_CENTER, plate.size.x, 18, Color("1b1f27"))
		var summary := "%d번 승강장: %s" % [session.platform, net.platform_summary(session.station_id, session.direction, session.platform)]
		var sw := font.get_string_size(summary, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10
		var sr := Rect2(roundf((w - sw) * 0.5), 54, sw, 15)
		draw_rect(sr, Color("1b1f27"))
		draw_string(font, Vector2(sr.position.x + 5, sr.position.y + 12), summary, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("f2c230"))


func _draw_screen_doors(top: float, bottom: float, open: float, every_other: bool = false) -> void:
	var w := size.x
	draw_rect(Rect2(0, top - 4, w, 4), PSD_FRAME)
	var centers := _door_centers()
	var prev_right := 0.0
	for ci in centers.size():
		var c := centers[ci]
		var left := c - DOOR_W * 0.5
		# 고정 유리벽
		draw_rect(Rect2(prev_right, top, left - prev_right, bottom - top), PSD_GLASS)
		draw_rect(Rect2(left - 3, top, 3, bottom - top), PSD_FRAME)
		draw_rect(Rect2(c + DOOR_W * 0.5, top, 3, bottom - top), PSD_FRAME)
		# 미닫이 문 두 짝 (특급: 열차 문이 없는 자리는 닫힌 채)
		var slide := roundf(open * (DOOR_W * 0.5 - 2.0)) if not (every_other and ci % 2 == 1) else 0.0
		draw_rect(Rect2(left - slide, top, DOOR_W * 0.5, bottom - top), PSD_DOOR)
		draw_rect(Rect2(c + slide, top, DOOR_W * 0.5, bottom - top), PSD_DOOR)
		prev_right = c + DOOR_W * 0.5 + 3.0
	draw_rect(Rect2(prev_right, top, w - prev_right, bottom - top), PSD_GLASS)


func _draw_train(tr: Train, r: Rect2, ox: float, open: float, font: Font) -> void:
	if tr.is_limited():
		_draw_limited_train(tr, r, ox, open, font)
		return
	var top := r.position.y + 4.0
	var hgt := r.size.y - 6.0
	var stripe := EXPRESS_RED if tr.is_express() else session.network.line_color(tr.station_at(0))
	var limited := tr.is_limited()   # 특급: 흰 차체에 남색·빨강 띠
	var body := Color("eef1f5") if limited else CAR_BODY
	if limited:
		stripe = Color("c8102e")
	for k in CARS:
		var cx := ox + k * CAR_W
		if cx > size.x or cx + CAR_W < 0.0:
			continue
		draw_rect(Rect2(cx, top, CAR_W - 4.0, hgt), body)
		draw_rect(Rect2(cx + CAR_W - 4.0, top + 6, 4, hgt - 10), CAR_GAP)
		if limited:
			draw_rect(Rect2(cx, top + hgt * 0.56, CAR_W - 4.0, 6), Color("1f2a44"))
		draw_rect(Rect2(cx, top + hgt * 0.64, CAR_W - 4.0, 5), stripe)
		# 창문
		for win: Vector2 in [Vector2(4, 18), Vector2(60, 40), Vector2(138, 14)]:  # (x, 폭) 문 사이 창
			draw_rect(Rect2(cx + win.x, top + 7, win.y, hgt * 0.36), CAR_WINDOW)
		# 출입문 2개 (차량 기준 40, 120)
		for dcx: float in [40.0, 120.0]:
			var dl := cx + dcx - DOOR_W * 0.5
			var slide := roundf(open * (DOOR_W * 0.5 - 2.0))
			draw_rect(Rect2(dl - 1, top + 2, DOOR_W + 2, hgt - 2), Color("15171c"))  # 문 안쪽(어두움)
			draw_rect(Rect2(dl - slide, top + 2, DOOR_W * 0.5, hgt - 2), CAR_DOOR)
			draw_rect(Rect2(dl + DOOR_W * 0.5 + slide, top + 2, DOOR_W * 0.5, hgt - 2), CAR_DOOR)
			draw_rect(Rect2(dl - slide + 3, top + 8, 8, hgt * 0.3), CAR_WINDOW)
			draw_rect(Rect2(dl + DOOR_W * 0.5 + slide + 3, top + 8, 8, hgt * 0.3), CAR_WINDOW)
		# 측면 행선 표시기
		var led := Rect2(cx + 62, top + hgt * 0.42, 36, 9)
		draw_rect(led, LedStyle.BG)
		draw_rect(Rect2(led.position.x + 2, led.position.y + 3, 32, 3), EXPRESS_RED if (tr.is_express() or limited) else LedStyle.AMBER)
	# 측면 큰 행선 표시: 진행 방향(오른쪽)이 앞. 화면에 보이는 칸 중 가장 앞쪽 칸에 표시
	var front_car := CARS - 1
	while front_car > 0 and ox + front_car * CAR_W > size.x - 120.0:
		front_car -= 1
	var front := Rect2(ox + front_car * CAR_W + 46, top - 1, 104, 13)
	if front.end.x > 0.0 and front.position.x < size.x:
		draw_rect(front, LedStyle.BG)
		var c := EXPRESS_RED if (tr.is_express() or limited) else LedStyle.AMBER
		draw_string(font, Vector2(front.position.x, LedStyle.baseline_y(font, 12, front.position.y, front.size.y)),
				tr.display_name(), HORIZONTAL_ALIGNMENT_CENTER, front.size.x, 12, c)
		LedStyle.draw_dot_mask(self, front)


## 역 이름·이전/다음역 이름이 잘리지 않을 만큼 넓게
func _sign_width(font: Font) -> float:
	var net := session.network
	var name_w := font.get_string_size(net.station_name(session.station_id), HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	return minf(size.x * 0.5, roundf(maxf(150.0, name_w + 70.0)))


## 역명판: 실제 역처럼 벽을 가로지르는 호선 색 띠 위에 둥근 역명판.
## 띠 왼쪽은 지나온 역(화살표 없음), 오른쪽은 이 승강장 열차가 가는 다음 역(→)
func _draw_station_sign(r: Rect2, font: Font) -> void:
	var net := session.network
	var sid := session.station_id
	var lc := net.line_color(sid)
	var under := net.is_underground(sid)
	var other := Train.Dir.UP if session.direction == Train.Dir.DOWN else Train.Dir.DOWN
	var prev_ids: Array = net.next_stations(sid, other)
	var next_ids: Array = net.next_stations(sid, session.direction)
	var band_h := 15.0
	var band := Rect2(0, r.get_center().y - band_h * 0.5, size.x, band_h)
	if not under:
		band = Rect2(r.position.x - 150, band.position.y, r.size.x + 300, band_h)   # 지상역: 매달린 안내판 길이만
		band.position.x = maxf(band.position.x, 4.0)
		band.end.x = minf(band.end.x, size.x - 4.0)
	draw_rect(band, lc)
	draw_rect(Rect2(band.position.x, band.position.y, band.size.x, 1), lc.lightened(0.25))
	if not prev_ids.is_empty():
		StationArt.draw_band_label(self, band, r.position.x - 14, true, _names(prev_ids),
				net.station_code(prev_ids[0]) if prev_ids.size() == 1 else "", lc, font, "")
	if not next_ids.is_empty():
		StationArt.draw_band_label(self, band, r.end.x + 12, false, _names(next_ids),
				net.station_code(next_ids[0]) if next_ids.size() == 1 else "", lc, font, "→")
	var code := net.station_code(sid)
	if code.is_empty():
		code = net.line_of(sid)
	StationArt.draw_pill(self, r, net.station_name(sid), net.station_name_en(sid), code, lc, font, true)


func _names(ids: Array) -> String:
	var out := PackedStringArray()
	for sid: String in ids:
		out.append(session.network.station_name(sid))
	return "·".join(out)


## 시간대에 따른 하늘색 (새벽 → 낮 → 노을 → 밤) — 지상역 배경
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


# ── 특급 열차 (도시간 특급 느낌의 독자 디자인) ──────────────────

const LTD_BODY := Color("f3f5f8")
const LTD_NAVY := Color("1f2a44")
const LTD_RED := Color("c8102e")
const LTD_GLASS := Color("16202f")

## 흰 유선형 차체, 이어진 검은 창 띠, 남색 아랫단과 빨간 사선 띠, 플러그 도어, 앞뒤 칸은 비스듬한 코
func _draw_limited_train(tr: Train, r: Rect2, ox: float, open: float, font: Font) -> void:
	var top := r.position.y + 4.0
	var hgt := r.size.y - 6.0
	var bottom := top + hgt
	for k in CARS:
		var cx := ox + k * CAR_W
		if cx > size.x + 40.0 or cx + CAR_W < -40.0:
			continue
		var cw := CAR_W - 4.0
		draw_rect(Rect2(cx, top, cw, hgt), LTD_BODY)
		draw_rect(Rect2(cx, top, cw, 3), Color("c9ced6"))                                  # 지붕
		draw_rect(Rect2(cx + cw, top + 6, 4, hgt - 10), CAR_GAP)
		# 이어진 창 띠 + 은색 창 기둥
		var wy := top + 8.0
		var wh := roundf(hgt * 0.30)
		draw_rect(Rect2(cx + 4, wy, cw - 8, wh), LTD_GLASS)
		var px := cx + 4.0 + 20.0
		while px < cx + cw - 8.0:
			draw_rect(Rect2(px, wy, 2, wh), Color("8d96a3"))
			px += 22.0
		draw_rect(Rect2(cx + 4, wy + wh, cw - 8, 1), Color("8d96a3"))
		# 남색 아랫단 + 빨간 띠 (칸 가운데에서 위로 꺾여 올라가는 사선)
		var sy := top + hgt * 0.66
		draw_rect(Rect2(cx, sy + 6, cw, bottom - sy - 6), LTD_NAVY)
		draw_rect(Rect2(cx, sy + 1, cw * 0.55, 4), LTD_RED)
		draw_colored_polygon(PackedVector2Array([Vector2(cx + cw * 0.55, sy + 1), Vector2(cx + cw * 0.55, sy + 5),
				Vector2(cx + cw * 0.78, sy - 6), Vector2(cx + cw * 0.78, sy - 10)]), LTD_RED)
		draw_rect(Rect2(cx + cw * 0.78, sy - 10, cw * 0.22, 4), LTD_RED)
		# 엠블럼
		draw_string(font, Vector2(cx + 64, sy + 4), "특급", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, LTD_NAVY)
		draw_colored_polygon(PackedVector2Array([Vector2(cx + 56, sy - 4), Vector2(cx + 62, sy - 1), Vector2(cx + 56, sy + 2)]), LTD_RED)
		# 플러그 도어 (스크린도어와 같은 자리)
		for dcx: float in [40.0]:   # 기차처럼 칸마다 문 하나 (나머지는 창)
			var dl := cx + dcx - DOOR_W * 0.5
			var slide := roundf(open * (DOOR_W * 0.5 - 2.0))
			draw_rect(Rect2(dl - 1, top + 2, DOOR_W + 2, hgt - 2), Color("15171c"))
			for half in 2:
				var dx := dl - slide if half == 0 else dl + DOOR_W * 0.5 + slide
				draw_rect(Rect2(dx, top + 2, DOOR_W * 0.5, hgt - 2), LTD_BODY)
				draw_rect(Rect2(dx, top + 2, DOOR_W * 0.5, 1), Color("aeb4bd"))
				draw_rect(Rect2(dx + 4, top + 9, DOOR_W * 0.5 - 8, hgt * 0.22), LTD_GLASS)
				draw_rect(Rect2(dx, bottom - (bottom - sy - 6), DOOR_W * 0.5, bottom - sy - 6), LTD_NAVY)
			draw_rect(Rect2(dl + DOOR_W * 0.5 - 1, top + 2, 2, hgt - 2), Color("7b8390"))
		# 맨 앞(오른쪽)·맨 뒤(왼쪽) 칸: 비스듬한 유선형 코
		if k == CARS - 1:
			_draw_nose(Vector2(cx + cw, top), hgt, 1.0, sy)
		elif k == 0:
			_draw_nose(Vector2(cx, top), hgt, -1.0, sy)
	# 앞쪽 행선 표시
	var front_car := CARS - 1
	while front_car > 0 and ox + front_car * CAR_W > size.x - 120.0:
		front_car -= 1
	var front := Rect2(ox + front_car * CAR_W + 46, top - 1, 104, 13)
	if front.end.x > 0.0 and front.position.x < size.x:
		draw_rect(front, LedStyle.BG)
		draw_string(font, Vector2(front.position.x, LedStyle.baseline_y(font, 12, front.position.y, front.size.y)),
				tr.display_name(), HORIZONTAL_ALIGNMENT_CENTER, front.size.x, 12, EXPRESS_RED)
		LedStyle.draw_dot_mask(self, front)


## 유선형 코: base는 차체 끝 위쪽 모서리, dir 1이면 오른쪽(앞), -1이면 왼쪽(뒤)
func _draw_nose(base: Vector2, hgt: float, dir: float, stripe_y: float) -> void:
	var len := 30.0
	var bottom := base.y + hgt
	var body := PackedVector2Array([base, base + Vector2(dir * len * 0.55, hgt * 0.18), base + Vector2(dir * len, hgt * 0.55),
			Vector2(base.x + dir * len, bottom), Vector2(base.x, bottom)])
	draw_colored_polygon(body, LTD_BODY)
	draw_colored_polygon(PackedVector2Array([Vector2(base.x, stripe_y + 6), Vector2(base.x + dir * len, stripe_y + 6),
			Vector2(base.x + dir * len, bottom), Vector2(base.x, bottom)]), LTD_NAVY)
	draw_colored_polygon(PackedVector2Array([Vector2(base.x, stripe_y + 1), Vector2(base.x + dir * len * 0.9, stripe_y + 1),
			Vector2(base.x + dir * len, stripe_y + 5), Vector2(base.x, stripe_y + 5)]), LTD_RED)
	# 앞유리
	draw_colored_polygon(PackedVector2Array([base + Vector2(dir * 3, 6), base + Vector2(dir * len * 0.5, hgt * 0.2),
			base + Vector2(dir * len * 0.8, hgt * 0.45), base + Vector2(dir * 3, hgt * 0.45)]), LTD_GLASS)
	# 전조등
	draw_rect(Rect2(base.x + dir * (len - 7) - (4 if dir < 0 else 0), stripe_y - 6, 4, 3), Color("ffe9a8") if dir > 0 else LTD_RED)
