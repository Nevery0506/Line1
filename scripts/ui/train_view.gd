class_name TrainView
extends Control
## 차량 내부 화면 (임시 도형 그래픽). 롱시트 좌석, 출입문, 창밖 풍경, 차내 노선도.

const WALL := Color("d8dde3")
const CEILING := Color("eef0f2")
const FLOOR := Color("6b6f78")
const WINDOW := Color("23324d")
const SCENERY := Color("3c5270")
const SEAT := Color("3d6fb6")
const PRIORITY_SEAT := Color("c8506e")  ## 노약자석(교통약자 배려석)
const DOOR := Color("b4bac3")
const POLE := Color("9ea6b0")

var session: GameSession
var _scroll: float = 0.0


func _process(delta: float) -> void:
	if not is_visible_in_tree() or session == null or session.train == null:
		return
	var running: bool = session.train.status_at(session.clock.time_sec)["phase"] == Train.Phase.RUNNING
	if running and not session.has_active_event():
		_scroll += delta * (GameClock.FAST_SCALE if session.clock.fast else GameClock.NORMAL_SCALE) * 20.0
	queue_redraw()


func _draw() -> void:
	if session == null or session.train == null:
		return
	var w := size.x
	var h := size.y
	var font := get_theme_default_font()
	var tr := session.train

	draw_rect(Rect2(0, 0, w, h), WALL)
	draw_rect(Rect2(0, 0, w, 27), CEILING)
	_draw_route_map(tr, Rect2(8, 2, w - 16, 24), font)

	var win_top := 38.0
	var win_h := roundf(h * 0.34)
	var floor_y := roundf(h * 0.84)
	# 한 칸 구성: [창+좌석] [문] 반복
	var x := 0.0
	var section := 0
	while x < w:
		var seat_w := 150.0
		var seat_color := PRIORITY_SEAT if section == 0 else SEAT
		# 창문 + 창밖
		var win := Rect2(x + 10, win_top, seat_w - 20, win_h)
		draw_rect(win, WINDOW)
		var sx := fmod(-_scroll + x * 3.0, 60.0)
		while sx < win.size.x:
			if sx >= 0:
				draw_rect(Rect2(win.position.x + sx, win.position.y + win.size.y * 0.55, 6, win.size.y * 0.45), SCENERY)
			sx += 60.0
		# 손잡이
		for k in range(4):
			var hx := x + 20 + k * 32
			draw_rect(Rect2(hx, 27, 1, 6), POLE)
			draw_rect(Rect2(hx - 3, 33, 7, 3), POLE)
		# 롱시트
		draw_rect(Rect2(x + 4, floor_y - 30, seat_w - 8, 12), seat_color)
		draw_rect(Rect2(x + 4, floor_y - 18, seat_w - 8, 18), seat_color.darkened(0.35))
		x += seat_w
		# 출입문
		draw_rect(Rect2(x, win_top - 6, 46, floor_y - win_top + 6), DOOR)
		draw_rect(Rect2(x + 22, win_top - 6, 2, floor_y - win_top + 6), DOOR.darkened(0.3))
		draw_rect(Rect2(x + 6, win_top, 12, win_h * 0.8), WINDOW)
		draw_rect(Rect2(x + 28, win_top, 12, win_h * 0.8), WINDOW)
		draw_rect(Rect2(x - 2, 27, 2, floor_y - 27), POLE)
		x += 46
		section += 1
	draw_rect(Rect2(0, floor_y, w, h - floor_y), FLOOR)

	if session.block_next_alight:
		draw_string(font, Vector2(0, floor_y + 14), "! 출입문 앞이 막혀 있다", HORIZONTAL_ALIGNMENT_CENTER, w, 12, LedStyle.RED)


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
