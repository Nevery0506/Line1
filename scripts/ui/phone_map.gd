class_name PhoneMap
extends Control
## 휴대전화 노선도: 전체 노선 모식도 + 선택한 운행계통(급행 등)의 정차역 + 열차 위치.
## - 선택한 계통의 정차역은 빨간 점(급행)·파란 점(완행), 통과역은 속이 빈 작은 점
## - 열차: 완행 주황, 급행 보라, 장애·간격 조정으로 묶인 열차는 빨갛게 깜빡임, 내 열차 노랑
## - 내 위치(노란 표시)와 목적지(초록 깃발)
## - 역을 누르면 station_clicked 신호 (휴대전화가 그 역 시간표를 보여 준다), 마우스를 올리면 역 이름 표시
## - 마우스 휠로 확대/축소, 끌어서 이동. 처음에는 내 위치 주변을 보여 준다. 호선마다 색이 다르고 환승 통로는 점선.

signal station_clicked(station_id: String)

const SMALL_FONT := preload("res://assets/fonts/Galmuri9.ttf")
const SMALL := 10
const BG := Color("f3f5f8")
const LINE := Color("b8c0cc")
const ROUTE := Color("0052a4")
const DOT := Color("5b6472")
const STOP_EXPRESS := Color("d7263d")
const STOP_LOCAL := Color("0052a4")
const LABEL := Color("3a4250")
const LOCAL_TRAIN := Color("e09400")
const EXPRESS_TRAIN := Color("9b3fd1")
const HELD := Color("ff1f1f")
const ME := Color("e0a800")
const GOAL := Color("16a34a")

var session: GameSession
var service_index: int = 0   ## services_list()의 인덱스
var pick_mode: bool = false  ## true: 시간표용 역 고르기 화면 (운행계통 강조 없음)
var selected_station: String = ""
var _hovered: String = ""
var _blink := 0.0
var zoom: float = -1.0        ## 노선도 1칸당 픽셀 (-1이면 아직 안 정함)
var center: Vector2 = Vector2.ZERO
var _drag_from: Vector2 = Vector2.ZERO
var _dragging := false
var _drag_moved := 0.0
const ZOOM_DEFAULT := 22.0
const ZOOM_MAX := 60.0


func _ready() -> void:
	clip_contents = true   # 확대하면 노선도가 휴대전화 밖으로 삐져나가지 않게
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _gui_input(event: InputEvent) -> void:
	if session == null:
		return
	_ensure_view()
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			center -= mm.relative / zoom
			_drag_moved += mm.relative.length()
			_clamp_center()
		_hovered = station_at_point(mm.position)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed:
				var before := to_map(mb.position)
				zoom = clampf(zoom * (1.2 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2), fit_zoom(), ZOOM_MAX)
				center += before - to_map(mb.position)   # 마우스 아래 지점을 기준으로 확대
				_clamp_center()
				accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_moved = 0.0
			else:
				_dragging = false
				if _drag_moved < 4.0:
					var sid := station_at_point(mb.position)
					if not sid.is_empty():
						station_clicked.emit(sid)
				accept_event()


## 전체가 들어가는 배율
func fit_zoom() -> float:
	var r := session.network.map_rect
	return minf((size.x - 16.0) / maxf(1.0, r.size.x), (size.y - 20.0) / maxf(1.0, r.size.y))


func _ensure_view() -> void:
	if zoom > 0.0 or session == null or size.x <= 0.0:
		return
	var fz := fit_zoom()
	if fz >= ZOOM_DEFAULT * 0.7:
		zoom = fz
		center = session.network.map_rect.get_center()
	else:
		focus(session.station_id)


## 그 역을 가운데로 (기본 배율)
func focus(station_id: String) -> void:
	if session == null or not session.network.map_pos.has(station_id):
		return
	zoom = maxf(ZOOM_DEFAULT, fit_zoom())
	center = session.network.map_pos[station_id]
	_clamp_center()


func _clamp_center() -> void:
	var r := session.network.map_rect
	center = Vector2(clampf(center.x, r.position.x, r.end.x), clampf(center.y, r.position.y, r.end.y))


func to_map(p: Vector2) -> Vector2:
	return center + (p - size * 0.5) / zoom


## 화면 좌표에서 가장 가까운 역 (8px 안), 없으면 ""
func station_at_point(p: Vector2) -> String:
	var best := ""
	var best_d := 8.0
	for sid: String in session.network.map_pos:
		var d := point(sid).distance_to(p)
		if d < best_d:
			best_d = d
			best = sid
	return best


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_blink += delta
		queue_redraw()


## 급행 먼저, 그다음 완행·셔틀
func services_list() -> Array[ServicePattern]:
	var out: Array[ServicePattern] = []
	if session == null:
		return out
	for sp in session.network.services:
		if sp.is_express():
			out.append(sp)
	for sp in session.network.services:
		if not sp.is_express():
			out.append(sp)
	return out


func selected_service() -> ServicePattern:
	var list := services_list()
	if list.is_empty():
		return null
	return list[posmod(service_index, list.size())]


func cycle(delta: int) -> void:
	service_index += delta
	queue_redraw()


func point(station_id: String) -> Vector2:
	_ensure_view()
	var mp: Vector2 = session.network.map_pos.get(station_id, Vector2(-9999, -9999))
	var p := size * 0.5 + (mp - center) * zoom
	return Vector2(roundf(p.x), roundf(p.y))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	if session == null:
		return
	_ensure_view()
	var net := session.network
	var t := session.clock.time_sec
	var sp: ServicePattern = null if pick_mode else selected_service()
	var on := fmod(_blink, 0.6) < 0.35

	# 노선
	for link in net.map_links:
		var lc := net.line_color(link[0]).lerp(BG, 0.55)
		draw_line(point(link[0]), point(link[1]), lc if net.line_of(link[0]) == net.line_of(link[1]) else LINE, 2.0)
	# 환승 통로 (점선)
	for a: String in net.line_links:
		for b: String in net.line_links[a]:
			if a < b:
				draw_dashed_line(point(a), point(b), Color("7a828f"), 1.0, 2.0)
	if sp != null:
		for k in range(sp.route.size() - 1):
			draw_line(point(sp.route[k]), point(sp.route[k + 1]), net.line_color(sp.route[k]), 3.0)

	# 열차 사고 통제 구간 (빨간 선 깜빡임)
	for c: Dictionary in session.scheduler.active_closures(t):
		var cs: PackedStringArray = c["stations"]
		for k in cs.size() - 1:
			draw_line(point(cs[k]), point(cs[k + 1]), HELD if on else Color("7a0000"), 4.0)
	# 역
	for sid: String in net.map_pos:
		var p := point(sid)
		var on_route := sp != null and sp.route.has(sid)
		if on_route and sp.stops_at(sid):
			draw_rect(Rect2(p.x - 2, p.y - 2, 5, 5), STOP_EXPRESS if sp.is_express() else net.line_color(sid))
		elif on_route:
			draw_rect(Rect2(p.x - 1, p.y - 1, 3, 3), BG)
			draw_rect(Rect2(p.x - 1, p.y - 1, 3, 1), DOT)
			draw_rect(Rect2(p.x - 1, p.y + 1, 3, 1), DOT)
		else:
			draw_rect(Rect2(p.x - 1, p.y - 1, 2, 2), DOT)

	# 이름: 내 위치 > 목적지 > 종착·분기역 (겹치면 생략)
	var order: Array = [[session.station_id, ME], [session.destination_id, GOAL]]
	for sid: String in net.map_pos:
		var deg := net.next_stations(sid, Train.Dir.DOWN).size() + net.next_stations(sid, Train.Dir.UP).size()
		if deg != 2 or not net.transfer_targets(sid).is_empty():
			order.append([sid, LABEL])
	if zoom >= 26.0:   # 많이 확대하면 모든 역 이름
		for sid: String in net.map_pos:
			order.append([sid, LABEL])
	var used: Array[Rect2] = []
	var done := {}
	for entry: Array in order:
		var sid: String = entry[0]
		if done.has(sid) or not net.map_pos.has(sid):
			continue
		done[sid] = true
		var p := point(sid)
		var text := net.station_name(sid)
		var w := SMALL_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x
		var r := Rect2(clampf(p.x - w * 0.5, 1.0, size.x - w - 1.0), p.y - 14.0, w, 10)
		if r.position.y < 0.0:
			r.position.y = p.y + 4.0
		var free := true
		for u in used:
			if u.grow(1.0).intersects(r):
				free = false
				break
		if free:
			used.append(r)
			draw_string(SMALL_FONT, Vector2(r.position.x, r.end.y - 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, entry[1])

	# 열차
	for tr in session.scheduler.trains:
		var pos := tr.position_at(t)
		if pos.is_empty():
			continue
		var a := point(tr.station_at(pos["a"]))
		var b := point(tr.station_at(pos["b"]))
		var p := a.lerp(b, smoothstep(0.0, 1.0, pos["f"]))
		var c := EXPRESS_TRAIN if tr.is_express() else LOCAL_TRAIN
		if not tr.held_at(t).is_empty():
			c = HELD if on else Color("7a0000")
		if tr == session.train:
			c = ME if on else Color.BLACK
		var y := p.y + (3.0 if tr.direction == Train.Dir.DOWN else -5.0)
		draw_rect(Rect2(roundf(p.x) - 1, roundf(y), 3, 2), c)

	# 고른 역 / 마우스를 올린 역
	for sid: String in [selected_station, _hovered]:
		if sid.is_empty() or not net.map_pos.has(sid):
			continue
		var p := point(sid)
		draw_rect(Rect2(p.x - 4, p.y - 4, 9, 1), STOP_LOCAL)
		draw_rect(Rect2(p.x - 4, p.y + 4, 9, 1), STOP_LOCAL)
		draw_rect(Rect2(p.x - 4, p.y - 4, 1, 9), STOP_LOCAL)
		draw_rect(Rect2(p.x + 4, p.y - 4, 1, 9), STOP_LOCAL)
		var text := net.station_name(sid)
		var tw := SMALL_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x
		var tr_ := Rect2(clampf(p.x - tw * 0.5 - 2, 0.0, size.x - tw - 4), maxf(0.0, p.y - 18), tw + 4, 11)
		draw_rect(tr_, Color("1b1f27"))
		draw_string(SMALL_FONT, Vector2(tr_.position.x + 2, tr_.end.y - 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, Color.WHITE)

	# 목적지, 나
	var g := point(session.destination_id)
	draw_rect(Rect2(g.x, g.y - 8, 1, 7), GOAL)
	draw_rect(Rect2(g.x + 1, g.y - 8, 4, 3), GOAL)
	if session.train == null and on:
		var me := point(session.station_id)
		draw_rect(Rect2(me.x - 2, me.y + 3, 5, 3), ME)
