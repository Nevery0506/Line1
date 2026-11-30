class_name LineMap
extends Control
## 화면 위쪽 실시간 노선도 (열차 위치 정보).
## - 노선 모식도: stations.json의 chain마다 map_row 줄에 그린다 (경인선 위, 경부선 아래 등)
## - 모든 열차 위치: 하행은 선 아래, 상행은 선 위. 급행 빨강, 완행 주황.
## - 내가 탄 열차는 크게 깜빡이고, 승강장에 있으면 내 위치(노란 표시), 목적지는 깃발.

const SMALL_FONT := preload("res://assets/fonts/Galmuri9.ttf")
const SMALL := 10                      ## 갈무리9 크기
const BG := Color("10141c")
const LINE := Color("0052a4")
const LINE_LIGHT := Color("3b78c4")
const DOT := Color("dfe6f0")
const LABEL := Color("9aa7b8")
const LOCAL_TRAIN := Color("ffb000")
const EXPRESS_TRAIN := Color("ff3b30")
const ME := Color("f2c230")
const GOAL := Color("3dff6e")

const PAD_X := 12.0
const ROW_Y := [13.0, 26.0, 38.0, 47.0]  ## map_row별 y

var session: GameSession
var _blink := 0.0


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_blink += delta
		queue_redraw()


func station_point(station_id: String) -> Vector2:
	var net := session.network
	if not net.map_pos.has(station_id):
		return Vector2(-100, -100)
	var mp: Vector2i = net.map_pos[station_id]
	var dx := (size.x - PAD_X * 2.0) / float(maxi(1, net.map_cols - 1))
	var row_y: float = ROW_Y[clampi(mp.y, 0, ROW_Y.size() - 1)]
	return Vector2(roundf(PAD_X + mp.x * dx), row_y)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	if session == null:
		return
	var net := session.network
	var t := session.clock.time_sec

	# 노선
	for link in net.map_links:
		var a := station_point(link[0])
		var b := station_point(link[1])
		draw_line(a, b, LINE, 3.0)
		draw_line(a, b, LINE_LIGHT, 1.0)

	# 역 점
	for sid: String in net.map_pos:
		var p := station_point(sid)
		var major := not net.transfers(sid).is_empty()
		draw_rect(Rect2(p.x - 1, p.y - 1, 3 if major else 2, 3 if major else 2), DOT)

	# 이름 표시: 현재 역 > 목적지 > 종착·분기역 순으로, 겹치면 낮은 순위는 생략
	var order: Array = [[session.station_id, ME], [session.destination_id, GOAL]]
	for sid: String in net.map_pos:
		var deg := net.next_stations(sid, Train.Dir.DOWN).size() + net.next_stations(sid, Train.Dir.UP).size()
		if deg != 2:
			order.append([sid, LABEL])
	var used: Array[Rect2] = []
	var done := {}
	for entry: Array in order:
		var sid: String = entry[0]
		if done.has(sid):
			continue
		done[sid] = true
		var r := _label_rect(sid)
		var free := true
		for u in used:
			if u.grow(2.0).intersects(r):
				free = false
				break
		if free:
			used.append(r)
			draw_string(SMALL_FONT, Vector2(r.position.x, r.end.y - 2), net.station_name(sid),
					HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, entry[1])

	# 다른 열차들
	var mine: Train = session.train
	for tr in session.scheduler.trains:
		if tr == mine:
			continue
		var pos := _train_point(tr, t)
		if pos.x < 0.0:
			continue
		var c := EXPRESS_TRAIN if tr.is_express() else LOCAL_TRAIN
		var y := pos.y + (2.0 if tr.direction == Train.Dir.DOWN else -4.0)
		draw_rect(Rect2(roundf(pos.x) - 1, roundf(y), 3, 2), c)

	# 목적지 깃발
	var g := station_point(session.destination_id)
	draw_rect(Rect2(g.x, g.y - 9, 1, 8), GOAL)
	draw_rect(Rect2(g.x + 1, g.y - 9, 4, 3), GOAL)

	# 나
	var on := fmod(_blink, 0.6) < 0.4
	if mine != null:
		var mp := _train_point(mine, t)
		if mp.x >= 0.0:
			var y := mp.y + (2.0 if mine.direction == Train.Dir.DOWN else -5.0)
			draw_rect(Rect2(roundf(mp.x) - 3, roundf(y) - 1, 7, 4), Color.BLACK)
			draw_rect(Rect2(roundf(mp.x) - 2, roundf(y), 5, 2), ME if on else Color.WHITE)
	elif session.player_state == GameSession.PlayerState.ON_PLATFORM and on:
		var p := station_point(session.station_id)
		var y := p.y + (4.0 if session.direction == Train.Dir.DOWN else -7.0)
		draw_rect(Rect2(p.x - 2, y, 5, 3), ME)


func _train_point(tr: Train, t: float) -> Vector2:
	var pos := tr.position_at(t)
	if pos.is_empty():
		return Vector2(-1, -1)
	var a := station_point(tr.station_at(pos["a"]))
	var b := station_point(tr.station_at(pos["b"]))
	return a.lerp(b, smoothstep(0.0, 1.0, pos["f"]))


## 역 이름이 그려질 사각형 (줄에 따라 위/아래/오른쪽)
func _label_rect(sid: String) -> Rect2:
	var net := session.network
	var p := station_point(sid)
	var mp: Vector2i = net.map_pos[sid]
	var w := SMALL_FONT.get_string_size(net.station_name(sid), HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x
	var h := 10.0
	var pos: Vector2
	match mp.y:
		0, 1:
			pos = Vector2(p.x - w * 0.5, p.y - 3 - h)      # 위
		2:
			pos = Vector2(p.x - w * 0.5, p.y + 5)          # 아래
		_:
			pos = Vector2(p.x + 5, p.y - h * 0.5 + 1)      # 오른쪽
	pos.x = clampf(pos.x, 1.0, size.x - w - 1.0)
	return Rect2(pos.round(), Vector2(w, h))
