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
	player.target_x = Crowd._nearest(_door_centers(), player.x)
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
			var unload := crowd.spawn_alight(_door_centers(), off)
			if info["index"] < tr.last_index():
				# 내릴 사람이 다 내린 뒤, 줄 맨 앞부터 차례로 탄다
				crowd.board_all(_door_centers(), 0.3 if session.is_train_blocked(tr) else 0.9, unload * 0.6)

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
		# 지하역: 벽, 형광등
		draw_rect(Rect2(0, 0, w, h), WALL)
		for x in range(0, int(w), 16):
			draw_rect(Rect2(x, 0, 1, track_top), Color(1, 1, 1, 0.04))
		for x in range(10, int(w), 72):
			draw_rect(Rect2(x, 2, 44, 2), CEILING_LIGHT)
		draw_rect(track_rect, TRACK)
	else:
		# 지상역: 하늘·먼 건물, 지붕(캐노피)과 기둥, 선로 건너편 난간
		var sky := _sky_color()
		draw_rect(Rect2(0, 0, w, floor_y), sky)
		for k in int(w / 26.0) + 1:
			var bh := 10.0 + float(absi(k * 7919 + hash(session.station_id)) % 22)
			draw_rect(Rect2(k * 26.0, track_top - bh + 8.0, 24, bh), sky.darkened(0.3))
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

	_draw_screen_doors(track_top, floor_y, door)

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
	_draw_station_sign(Rect2(roundf((w - sign_w) * 0.5), 6, sign_w, 46), font)
	# 승강장이 나뉜 역: 승강장 번호와 이 승강장에 서는 열차
	var net := session.network
	if net.platform_count(session.station_id) > 1:
		var plate := Rect2(roundf((w - sign_w) * 0.5) + sign_w + 6, 6, 34, 34)
		if plate.end.x > w - 4:
			plate.position.x = roundf((w - sign_w) * 0.5) - 40
		draw_rect(plate, Color("1b1f27"))
		draw_rect(plate.grow(-2), Color("f2c230"))
		draw_string(font, Vector2(plate.position.x, plate.position.y + 26), str(session.platform), HORIZONTAL_ALIGNMENT_CENTER, plate.size.x, 24, Color("1b1f27"))
		var summary := "%d번 승강장: %s" % [session.platform, net.platform_summary(session.station_id, session.direction, session.platform)]
		var sw := font.get_string_size(summary, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10
		var sr := Rect2(roundf((w - sw) * 0.5), 54, sw, 15)
		draw_rect(sr, Color("1b1f27"))
		draw_string(font, Vector2(sr.position.x + 5, sr.position.y + 12), summary, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("f2c230"))


func _draw_screen_doors(top: float, bottom: float, open: float) -> void:
	var w := size.x
	draw_rect(Rect2(0, top - 4, w, 4), PSD_FRAME)
	var centers := _door_centers()
	var prev_right := 0.0
	for c in centers:
		var left := c - DOOR_W * 0.5
		# 고정 유리벽
		draw_rect(Rect2(prev_right, top, left - prev_right, bottom - top), PSD_GLASS)
		draw_rect(Rect2(left - 3, top, 3, bottom - top), PSD_FRAME)
		draw_rect(Rect2(c + DOOR_W * 0.5, top, 3, bottom - top), PSD_FRAME)
		# 미닫이 문 두 짝
		var slide := roundf(open * (DOOR_W * 0.5 - 2.0))
		draw_rect(Rect2(left - slide, top, DOOR_W * 0.5, bottom - top), PSD_DOOR)
		draw_rect(Rect2(c + slide, top, DOOR_W * 0.5, bottom - top), PSD_DOOR)
		prev_right = c + DOOR_W * 0.5 + 3.0
	draw_rect(Rect2(prev_right, top, w - prev_right, bottom - top), PSD_GLASS)


func _draw_train(tr: Train, r: Rect2, ox: float, open: float, font: Font) -> void:
	var top := r.position.y + 4.0
	var hgt := r.size.y - 6.0
	var stripe := EXPRESS_RED if tr.is_express() else session.network.line_color(tr.station_at(0))
	for k in CARS:
		var cx := ox + k * CAR_W
		if cx > size.x or cx + CAR_W < 0.0:
			continue
		draw_rect(Rect2(cx, top, CAR_W - 4.0, hgt), CAR_BODY)
		draw_rect(Rect2(cx + CAR_W - 4.0, top + 6, 4, hgt - 10), CAR_GAP)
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
		draw_rect(Rect2(led.position.x + 2, led.position.y + 3, 32, 3), EXPRESS_RED if tr.is_express() else LedStyle.AMBER)
	# 측면 큰 행선 표시: 진행 방향(오른쪽)이 앞. 화면에 보이는 칸 중 가장 앞쪽 칸에 표시
	var front_car := CARS - 1
	while front_car > 0 and ox + front_car * CAR_W > size.x - 120.0:
		front_car -= 1
	var front := Rect2(ox + front_car * CAR_W + 46, top - 1, 104, 13)
	if front.end.x > 0.0 and front.position.x < size.x:
		draw_rect(front, LedStyle.BG)
		var c := EXPRESS_RED if tr.is_express() else LedStyle.AMBER
		draw_string(font, Vector2(front.position.x, LedStyle.baseline_y(font, 12, front.position.y, front.size.y)),
				tr.display_name(), HORIZONTAL_ALIGNMENT_CENTER, front.size.x, 12, c)
		LedStyle.draw_dot_mask(self, front)


## 역 이름·이전/다음역 이름이 잘리지 않을 만큼 넓게
func _sign_width(font: Font) -> float:
	var net := session.network
	var sid := session.station_id
	var other := Train.Dir.UP if session.direction == Train.Dir.DOWN else Train.Dir.DOWN
	var name_w := font.get_string_size(net.station_name(sid), HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	var band_w := font.get_string_size("◀ " + _names(net.next_stations(sid, other)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x \
			+ font.get_string_size(_names(net.next_stations(sid, session.direction)) + " ▶", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	return minf(size.x - 8.0, roundf(maxf(280.0, maxf(name_w + 70.0, band_w + 30.0))))


func _draw_station_sign(r: Rect2, font: Font) -> void:
	var net := session.network
	var sid := session.station_id
	draw_rect(r, Color.WHITE)
	var band := Rect2(r.position.x, r.end.y - 13, r.size.x, 13)
	var lc := net.line_color(sid)
	draw_rect(band, lc)
	var badge := Vector2(r.position.x + 13, r.position.y + 12)
	draw_circle(badge, 7, lc)
	draw_string(font, Vector2(badge.x - 3, badge.y + 4), net.line_of(sid), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	draw_string(font, Vector2(r.position.x, r.position.y + 20), net.station_name(sid),
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 24, Color("111111"))
	draw_string(font, Vector2(r.position.x, r.position.y + 31), net.station_name_en(sid),
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, Color("555555"))
	var other := Train.Dir.UP if session.direction == Train.Dir.DOWN else Train.Dir.DOWN
	var prev_names := _names(net.next_stations(sid, other))
	var next_names := _names(net.next_stations(sid, session.direction))
	var by := band.position.y + 11
	if not prev_names.is_empty():
		draw_string(font, Vector2(band.position.x + 4, by), "◀ " + prev_names, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	if not next_names.is_empty():
		draw_string(font, Vector2(band.position.x, by), next_names + " ▶", HORIZONTAL_ALIGNMENT_RIGHT, band.size.x - 4, 12, Color.WHITE)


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
