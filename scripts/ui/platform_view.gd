class_name PlatformView
extends Control
## 승강장 화면 (임시 도형 그래픽).
## 도트 그림이 준비되면 _draw() 대신 Sprite2D/TextureRect 노드로 교체하면 된다.
## 역명판 배치: 가운데 현재역(크게) + 영문, 아래 노선색 띠에 ◀이전역 / 다음역▶

const WALL := Color("2b2f3a")
const CEILING_LIGHT := Color("f4f1d0")
const FLOOR := Color("55575d")
const SAFETY_LINE := Color("f2c230")
const TRACK := Color("121419")
const PSD_FRAME := Color("8f98a3")
const CAR_BODY := Color("c9ced6")
const CAR_WINDOW := Color("1d2a44")
const CAR_DOOR := Color("aeb4bd")
const EXPRESS_RED := Color("d7263d")

var session: GameSession


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	if session == null:
		return
	var w := size.x
	var h := size.y
	var font := get_theme_default_font()
	var track_top := roundf(h * 0.38)
	var floor_y := roundf(h * 0.80)

	# 벽, 조명
	draw_rect(Rect2(0, 0, w, h), WALL)
	for x in range(0, int(w), 16):
		draw_rect(Rect2(x, 0, 1, track_top), Color(1, 1, 1, 0.04))
	for x in range(10, int(w), 72):
		draw_rect(Rect2(x, 2, 44, 2), CEILING_LIGHT)

	# 선로 또는 정차 중인 열차
	var track_rect := Rect2(0, track_top, w, floor_y - track_top)
	var dwelling := session.boardable_trains()
	if dwelling.is_empty():
		draw_rect(track_rect, TRACK)
	else:
		_draw_train_side(dwelling[0], track_rect, font)

	# 스크린도어 기둥
	for x in range(0, int(w) + 1, 80):
		draw_rect(Rect2(x - 2, track_top, 4, floor_y - track_top), PSD_FRAME)
	draw_rect(Rect2(0, track_top - 4, w, 4), PSD_FRAME)

	# 승강장 바닥 + 안전선
	draw_rect(Rect2(0, floor_y, w, h - floor_y), FLOOR)
	draw_rect(Rect2(0, floor_y, w, 3), SAFETY_LINE)

	_draw_station_sign(Rect2(roundf(w * 0.5 - 140), 8, 280, 50), font)


func _draw_station_sign(r: Rect2, font: Font) -> void:
	var net := session.network
	var sid := session.station_id
	draw_rect(r, Color.WHITE)
	var band := Rect2(r.position.x, r.end.y - 14, r.size.x, 14)
	draw_rect(band, LedStyle.LINE1_BLUE)
	# 노선 번호 표시
	var badge := Vector2(r.position.x + 14, r.position.y + 14)
	draw_circle(badge, 8, LedStyle.LINE1_BLUE)
	draw_string(font, Vector2(badge.x - 4, badge.y + 4), "1", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	# 역 이름
	draw_string(font, Vector2(r.position.x, r.position.y + 22), net.station_name(sid),
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 24, Color("111111"))
	draw_string(font, Vector2(r.position.x, r.position.y + 34), net.station_name_en(sid),
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, Color("555555"))
	# 이전역 / 다음역 (현재 승강장 방향 기준)
	var other := Train.Dir.UP if session.direction == Train.Dir.DOWN else Train.Dir.DOWN
	var prev_names := _names(net.next_stations(sid, other))
	var next_names := _names(net.next_stations(sid, session.direction))
	var by := band.position.y + 11
	if not prev_names.is_empty():
		draw_string(font, Vector2(band.position.x + 4, by), "◀ " + prev_names, HORIZONTAL_ALIGNMENT_LEFT, band.size.x * 0.48, 12, Color.WHITE)
	if not next_names.is_empty():
		draw_string(font, Vector2(band.position.x, by), next_names + " ▶", HORIZONTAL_ALIGNMENT_RIGHT, band.size.x - 4, 12, Color.WHITE)


func _names(ids: Array) -> String:
	var out := PackedStringArray()
	for sid: String in ids:
		out.append(session.network.station_name(sid))
	return "·".join(out)


func _draw_train_side(tr: Train, r: Rect2, font: Font) -> void:
	draw_rect(r, TRACK)
	var body := Rect2(r.position.x, r.position.y + 4, r.size.x, r.size.y - 8)
	draw_rect(body, CAR_BODY)
	var stripe_color := EXPRESS_RED if tr.is_express() else LedStyle.LINE1_BLUE
	draw_rect(Rect2(body.position.x, body.position.y + body.size.y * 0.62, body.size.x, 5), stripe_color)
	# 창문과 출입문 (한 칸 = 160px, 문 2개 + 창 2개 반복)
	var x := body.position.x - 20.0
	while x < body.end.x:
		draw_rect(Rect2(x + 8, body.position.y + 8, 40, body.size.y * 0.38), CAR_WINDOW)
		draw_rect(Rect2(x + 56, body.position.y + 4, 28, body.size.y - 4), CAR_DOOR)
		draw_rect(Rect2(x + 60, body.position.y + 10, 9, body.size.y * 0.32), CAR_WINDOW)
		draw_rect(Rect2(x + 71, body.position.y + 10, 9, body.size.y * 0.32), CAR_WINDOW)
		draw_rect(Rect2(x + 92, body.position.y + 8, 40, body.size.y * 0.38), CAR_WINDOW)
		x += 160.0
	# 측면 행선 표시기
	var led := Rect2(body.position.x + 150, body.position.y + 6, 110, 14)
	draw_rect(led, LedStyle.BG)
	var c := LedStyle.RED if tr.is_express() else LedStyle.AMBER
	draw_string(font, Vector2(led.position.x, LedStyle.baseline_y(font, 12, led.position.y, led.size.y)),
			tr.display_name(), HORIZONTAL_ALIGNMENT_CENTER, led.size.x, 12, c)
	LedStyle.draw_dot_mask(self, led)
