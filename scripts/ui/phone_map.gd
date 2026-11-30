class_name PhoneMap
extends Control
## 휴대전화 노선도: 전체 노선 모식도 + 선택한 운행계통(급행 등)의 정차역 + 열차 위치.
## - 선택한 계통의 정차역은 빨간 점(급행)·파란 점(완행), 통과역은 속이 빈 작은 점
## - 열차: 완행 주황, 급행 보라, 장애·간격 조정으로 묶인 열차는 빨갛게 깜빡임, 내 열차 노랑
## - 내 위치(노란 표시)와 목적지(초록 깃발)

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
var _blink := 0.0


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
	var net := session.network
	var mp: Vector2i = net.map_pos.get(station_id, Vector2i(-100, -100))
	var dx := (size.x - 16.0) / float(maxi(1, net.map_cols - 1))
	var dy := (size.y - 28.0) / float(maxi(1, net.map_rows - 1))
	return Vector2(roundf(8.0 + mp.x * dx), roundf(14.0 + mp.y * dy))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	if session == null:
		return
	var net := session.network
	var t := session.clock.time_sec
	var sp := selected_service()
	var on := fmod(_blink, 0.6) < 0.35

	# 노선
	for link in net.map_links:
		draw_line(point(link[0]), point(link[1]), LINE, 2.0)
	if sp != null:
		for k in range(sp.route.size() - 1):
			draw_line(point(sp.route[k]), point(sp.route[k + 1]), ROUTE, 3.0)

	# 역
	for sid: String in net.map_pos:
		var p := point(sid)
		var on_route := sp != null and sp.route.has(sid)
		if on_route and sp.stops_at(sid):
			draw_rect(Rect2(p.x - 2, p.y - 2, 5, 5), STOP_EXPRESS if sp.is_express() else STOP_LOCAL)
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
		if deg != 2:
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

	# 목적지, 나
	var g := point(session.destination_id)
	draw_rect(Rect2(g.x, g.y - 8, 1, 7), GOAL)
	draw_rect(Rect2(g.x + 1, g.y - 8, 4, 3), GOAL)
	if session.train == null and on:
		var me := point(session.station_id)
		draw_rect(Rect2(me.x - 2, me.y + 3, 5, 3), ME)
