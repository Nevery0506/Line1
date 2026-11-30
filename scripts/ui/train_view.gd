class_name TrainView
extends Control
## 차량 내부 화면 (임시 도형 그래픽).
## - 출발 가속/도착 감속에 맞춰 창밖 풍경 속도가 변하고, 달리는 동안 차체가 흔들린다.
## - 역에 가까워지면 창밖에 승강장이 보이고, 정차하면 출입문이 열린다.
## - 롱시트에 앉은 승객, 서 있는 승객, 역마다 타고 내리는 승객.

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

var session: GameSession
var crowd := Crowd.new(2)
var player := Person.new(424242)

var _scroll: float = 0.0
var _last_t := -1.0
var _train_id := -1
var _handled_stop := ""


func _ready() -> void:
	player.is_player = true


func _process(_delta: float) -> void:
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
		out.append({ "seat_x": x, "door_x": x + SEAT_W, "priority": k == 0 })
		x += SEAT_W + DOOR_W
		k += 1
	return out


func _door_centers() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for s in _sections():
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
	var level := session.crowd_level()
	crowd.width = size.x
	if tr.id != _train_id:
		_train_id = tr.id
		_handled_stop = ""
		_build_crowd(level)

	var st := tr.status_at(t)
	var doors_open := false
	if st["phase"] == Train.Phase.DWELLING:
		var door := tr.door_open_at(st["index"], t)
		doors_open = door > 0.6
		var key := "%d:%d" % [tr.id, st["index"]]
		if doors_open and _handled_stop != key:
			_handled_stop = key
			crowd.leave_some(_door_centers(), 0.25)
			crowd.enter_from_doors(_door_centers(), int(lerpf(1.0, 7.0, level)))
			_reseat(0.2, level)
	crowd.update(dt, doors_open)

	var villain: Person = null
	if session.has_active_event():
		for p in crowd.people:
			if villain == null or absf(p.x - player.x) < absf(villain.x - player.x):
				villain = p
	for p in crowd.people:
		p.alert = p == villain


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
		if crowd.rng.randf() < 0.3 + 0.65 * level:
			var p := Person.new(crowd.rng.randi(), sx, 9)
			p.state = Person.State.SIT
			crowd.people.append(p)
	crowd.fill(int(level * 9.0))
	var doors := _door_centers()
	player.x = doors[mini(1, doors.size() - 1)] - 12.0
	player.target_x = player.x
	player.lane = 0


## 정차할 때 앉은 승객 일부가 바뀌고, 한산하면 빈자리가 채워지기도 한다.
func _reseat(ratio: float, level: float) -> void:
	for p in crowd.people:
		if p.state == Person.State.SIT and crowd.rng.randf() < ratio:
			p.look = crowd.rng.randi()
	if crowd.rng.randf() < level:
		return
	for sx in _seat_positions():
		if crowd.rng.randf() < 0.1:
			var taken := false
			for p in crowd.people:
				if p.state == Person.State.SIT and absf(p.x - sx) < 1.0:
					taken = true
					break
			if not taken:
				var np := Person.new(crowd.rng.randi(), sx, 9)
				np.state = Person.State.SIT
				crowd.people.append(np)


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

	draw_rect(Rect2(0, 0, w, h), WALL)
	draw_rect(Rect2(0, 0, w, 27), CEILING)
	_draw_route_map(tr, Rect2(8, 2, w - 16, 24), font)

	var win_top := _win_top() + bob
	var win_h := roundf(h * 0.30)
	var floor_y := _floor_y()
	var near_station := dwelling or speed < 0.35
	var station_name := ""
	if dwelling:
		station_name = session.network.station_name(tr.station_at(st["index"]))

	for s in _sections():
		var sx: float = s["seat_x"]
		var dx: float = s["door_x"]
		# 창문과 창밖
		_draw_outside(Rect2(sx + 10, win_top, SEAT_W - 20, win_h), near_station, station_name)
		# 손잡이
		for k in 4:
			var hx := sx + 20 + k * 36 + bob
			draw_rect(Rect2(hx, 27, 1, 6), POLE)
			draw_rect(Rect2(hx - 3, 33, 7, 3), POLE)
		# 롱시트
		var seat_color: Color = PRIORITY_SEAT if s["priority"] else SEAT
		draw_rect(Rect2(sx + 4, floor_y - 26, SEAT_W - 8, 10), seat_color)
		draw_rect(Rect2(sx + 4, floor_y - 16, SEAT_W - 8, 16), seat_color.darkened(0.35))
		# 출입문 (열리면 바깥 승강장이 보인다)
		var door_rect := Rect2(dx, win_top - 6, DOOR_W, floor_y - win_top + 6)
		if door > 0.0:
			_draw_outside(door_rect, true, "")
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
		if p.state != Person.State.SIT:
			p.draw(self, Vector2(p.x, floor_y + 26 - p.lane * 9 + bob), false, ps)
	player.draw(self, Vector2(player.x, floor_y + 30 + bob), false, ps)

	if session.block_next_alight:
		draw_string(font, Vector2(0, h - 2), "! 출입문 앞이 막혀 있다", HORIZONTAL_ALIGNMENT_CENTER, w, 12, LedStyle.RED)


## 창밖: 달리는 중에는 하늘·건물·전신주, 역 근처에서는 승강장.
func _draw_outside(r: Rect2, at_station: bool, station_name: String) -> void:
	if at_station:
		draw_rect(r, PLATFORM_WALL)
		var x := fmod(-_scroll, 40.0)
		while x < r.size.x:
			if x >= 0.0:
				draw_rect(Rect2(r.position.x + x, r.position.y, 3, r.size.y), Color("8e887c"))
			x += 40.0
		draw_rect(Rect2(r.position.x, r.end.y - 6, r.size.x, 6), Color("f2c230").darkened(0.2))
		if not station_name.is_empty() and r.size.x > 60.0:
			var sign := Rect2(r.position.x + r.size.x * 0.5 - 34, r.position.y + 6, 68, 16)
			draw_rect(sign, Color.WHITE)
			draw_rect(Rect2(sign.position.x, sign.end.y - 3, sign.size.x, 3), LedStyle.LINE1_BLUE)
			draw_string(get_theme_default_font(), Vector2(sign.position.x, sign.position.y + 11), station_name,
					HORIZONTAL_ALIGNMENT_CENTER, sign.size.x, 12, Color("111111"))
		return
	var sky := _sky_color()
	draw_rect(r, sky)
	# 먼 건물 (느리게)
	var far := _scroll * 0.25
	var bx := -fmod(far, 24.0)
	var idx := int(floor(far / 24.0))
	while bx < r.size.x:
		var bh := 8.0 + float(absi(idx * 7919) % 17)
		var x0 := maxf(bx, 0.0)
		var x1 := minf(bx + 22.0, r.size.x)
		if x1 > x0:
			draw_rect(Rect2(r.position.x + x0, r.end.y - bh - 6, x1 - x0, bh), sky.darkened(0.35))
		bx += 24.0
		idx += 1
	# 가까운 전신주 (빠르게)
	var px := -fmod(_scroll * 1.6, 70.0)
	while px < r.size.x:
		if px >= 0.0:
			draw_rect(Rect2(r.position.x + px, r.position.y, 2, r.size.y), Color("3a3f48"))
		px += 70.0
	draw_rect(Rect2(r.position.x, r.end.y - 6, r.size.x, 6), Color("4a4f57"))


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


## 출입문 위 노선도: 지나온 역은 흐리게, 정차역은 점, 통과역은 작은 점, 현재 위치 강조.
func _draw_route_map(tr: Train, r: Rect2, font: Font) -> void:
	var st := tr.status_at(session.clock.time_sec)
	var cur: int = st["index"]
	var first := maxi(0, cur - 2)
	var last := mini(tr.last_index(), first + 7)
	var count := last - first + 1
	if count < 2:
		return
	var step := r.size.x / float(count - 1) * 0.92
	var y := r.position.y + 3
	var x0 := r.position.x + 14
	draw_rect(Rect2(x0, y - 1, step * (count - 1), 3), LedStyle.LINE1_BLUE)
	for k in count:
		var i := first + k
		var px := x0 + step * k
		var stop := tr.stops_at_index(i)
		var c := Color("999999") if i < cur else (Color("111111") if stop else Color("8a8a8a"))
		if i == cur:
			c = LedStyle.RED
		draw_circle(Vector2(px, y + 0.5), 3.0 if stop else 1.5, c)
		draw_string(font, Vector2(px - 30, y + 18), session.network.station_name(tr.station_at(i)),
				HORIZONTAL_ALIGNMENT_CENTER, 60, 12, c)
