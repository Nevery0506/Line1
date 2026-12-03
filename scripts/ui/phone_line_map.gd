class_name PhoneLineMap
extends Control
## 휴대전화 노선도 (시안 C-2): 호선 하나를 크게 보여 주는 "노선 띠".
##   맨 위: 호선 탭 (① ② ⑨)  ·  왼쪽: 전체 미니맵, 또는 누른 역의 시간표  ·  오른쪽: 고른 호선의 노선 띠
## - 1·3~9호선: 구간(chain)마다 한 줄씩 펼치고 갈라지는 곳은 비스듬히 이어진다. 끌거나 휠로 좌우 이동.
## - 2호선: 순환선은 둥근 사각형, 지선은 안쪽으로 짧게.
## - 역을 누르면 왼쪽이 그 역 시간표로 바뀐다(방향 고르기, 다음 열차 7편, 환승 호선 눌러 이동). ✕를 누르면 다시 미니맵.
## - 열차: 완행 주황, 급행 보라, 묶인 열차 빨간 깜빡임, 내 열차 노랑. 급행 정차역은 역 아래 빨간 점.
## - "전체" 탭: 모든 호선을 실제 위치대로 한 장에 (일반 지하철 노선도처럼 교차). 끌어서 이동, 휠로 확대·축소.

const SMALL_FONT := preload("res://assets/fonts/Galmuri9.ttf")
const FS := 10
const BG := Color("f3f5f8")
const PANEL := Color("ffffff")
const INK := Color("1b1f27")
const DIM := Color("6b7280")
const RED := Color("d7263d")
const GREEN := Color("16a34a")
const PURPLE := Color("9b3fd1")
const ORANGE := Color("e09400")
const ME := Color("e0a800")
const LEFT_W := 150.0
const TOP_H := 15.0
const STEP := 26.0          ## 노선 띠에서 역 간격
const TT_ROWS := 7
const ALL := "*"            ## 전체 노선도 탭
const EX_OFF := 7.0         ## 급행 선을 노선 아래로 얼마나 내려 긋는지
var _line_has_express := false

var session: GameSession
var line: String = "1"
var selected: String = ""        ## 시간표를 보고 있는 역 ("" 이면 미니맵)
var tt_dir: int = Train.Dir.DOWN
var _layout: Dictionary = {}     ## line -> { "pos": {sid: Vector2(col,row) 또는 화면 좌표}, "loop": bool, "links": [[a,b]], "rows": Vector2i, "cols": int }
var _scroll: float = 0.0
var _dragging := false
var _drag_moved := 0.0
var _blink := 0.0
var _hits: Array = []            ## [Rect2, kind, value] 클릭 영역 (그릴 때 다시 만든다)
var _wv_center := Vector2.ZERO   ## 전체 노선도: 화면 가운데의 지도 좌표
var _wv_scale := 0.0             ## 전체 노선도: 지도 1칸 = 몇 픽셀 (0이면 아직 안 정함)


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_blink += delta
		queue_redraw()


## 휴대전화를 열 때: 지금 있는 역의 호선을 보여 주고 그 역을 가운데로
func focus_current() -> void:
	if session == null:
		return
	var sid := _here()
	selected = ""
	if line == ALL:   # 전체 노선도를 보고 있었으면 그대로, 지금 위치를 가운데로
		_world_focus(sid)
		return
	line = session.network.line_of(sid)
	_center_on(sid)


func cycle_line(delta: int) -> void:
	var ls: Array = [ALL]
	ls.append_array(session.network.lines())
	var k := ls.find(line)
	_set_line(ls[posmod(k + delta, ls.size())])


func _set_line(l: String, center_sid: String = "") -> void:
	line = l
	if l == ALL:
		_world_focus(center_sid if not center_sid.is_empty() else _here())
		return
	if center_sid.is_empty():
		var here := _here()
		center_sid = here if session.network.line_of(here) == l else ""
	if center_sid.is_empty():
		_scroll = 0.0
	else:
		_center_on(center_sid)


func _here() -> String:
	if session.train != null:
		var tr := session.train
		return tr.station_at(tr.status_at(session.clock.time_sec)["index"])
	return session.station_id


# ── 배치 ───────────────────────────────────────────────────

func _strip_rect() -> Rect2:
	return Rect2(LEFT_W + 4.0, TOP_H + 1.0, size.x - LEFT_W - 4.0, size.y - TOP_H - 1.0)


## 호선 하나의 노선 띠 배치 (열·줄 격자). 첫 구간을 0번 줄에 놓고, 이어지는 구간은 같은 줄로,
## 중간에서 갈라지는 구간은 빈 줄(아래·위 번갈아)에 놓는다.
func _get_layout(l: String) -> Dictionary:
	if _layout.has(l):
		return _layout[l]
	var net := session.network
	var pos: Dictionary = {}
	var links: Array = []
	var loop_ids: Array = []
	var row_spans: Dictionary = {}   # row -> Array[Vector2(from_col, to_col)]
	var row_end: Dictionary = {}     # sid -> true (그 줄의 끝 역: 이어 붙일 수 있다)
	for c: Dictionary in net.chains:
		var ids: Array = c["stations"]
		if ids.is_empty() or str(c.get("line", net.line_of(ids[0]))) != l:
			continue   # 직결 구간은 첫 역이 다른 호선이어도 구간에 적힌 호선으로 그린다
		if c.get("loop", false):
			loop_ids = ids
			continue
		var row := 0
		var col0 := 0
		var first: String = ids[0]
		if pos.has(first):
			var p: Vector2 = pos[first]
			col0 = int(p.x)
			if row_end.has(first):
				row = int(p.y)
			else:
				row = _free_row(row_spans, col0 + 1, col0 + ids.size() - 1)
		elif not loop_ids.is_empty() and loop_ids.has(first):
			row = 99   # 순환선 지선 (따로 그린다)
		for i in ids.size():
			var sid: String = ids[i]
			if not pos.has(sid):
				pos[sid] = Vector2(col0 + i, row)
			if i > 0:
				links.append([ids[i - 1], sid])
		row_end.erase(first)
		row_end[ids[ids.size() - 1]] = true
		if row != 99:
			if not row_spans.has(row):
				row_spans[row] = []
			(row_spans[row] as Array).append(Vector2(col0, col0 + ids.size() - 1))
	var min_row := 0
	var max_row := 0
	var cols := 0
	for sid: String in pos:
		var p: Vector2 = pos[sid]
		if p.y == 99:
			continue
		min_row = mini(min_row, int(p.y))
		max_row = maxi(max_row, int(p.y))
		cols = maxi(cols, int(p.x) + 1)
	var lay := { "pos": pos, "links": links, "loop": loop_ids, "rows": Vector2i(min_row, max_row), "cols": cols }
	_layout[l] = lay
	return lay


static func _free_row(spans: Dictionary, a: int, b: int) -> int:
	for r in [1, -1, 2, -2, 3, -3]:
		var ok := true
		for s: Vector2 in spans.get(r, []):
			if not (b + 1 < s.x or a - 1 > s.y):
				ok = false
				break
		if ok:
			return r
	return 4


## 노선 띠 위의 화면 좌표. 띠에 없는 역이면 Vector2.INF
func strip_point(sid: String) -> Vector2:
	var lay := _get_layout(line)
	var r := _strip_rect()
	var loop: Array = lay["loop"]
	if not loop.is_empty():
		return _loop_point(sid, lay, r)
	var pos: Dictionary = lay["pos"]
	if not pos.has(sid):
		return Vector2.INF
	var p: Vector2 = pos[sid]
	var rows: Vector2i = lay["rows"]
	var n := rows.y - rows.x + 1
	var row_h := minf(44.0, (r.size.y - 14.0) / float(n))
	var y := r.position.y + r.size.y * 0.5 + (p.y - (rows.x + rows.y) * 0.5) * row_h
	var x := r.position.x + 18.0 + p.x * STEP - _scroll
	return Vector2(roundf(x), roundf(y))


## 순환선: 둥근 사각형 둘레에 고르게. 지선은 붙은 역에서 안쪽으로.
func _loop_point(sid: String, lay: Dictionary, r: Rect2) -> Vector2:
	var loop: Array = lay["loop"]
	var box := Rect2(r.position + Vector2(14, 16), r.size - Vector2(28, 30))
	var k := loop.find(sid)
	if k >= 0:
		return _perimeter(box, float(k) / float(loop.size()))
	var pos: Dictionary = lay["pos"]
	if not pos.has(sid):
		return Vector2.INF
	# 지선: 같은 구간의 첫 역(순환선 위)에서 상자 중심 쪽으로
	for c: Dictionary in session.network.chains:
		var ids: Array = c["stations"]
		var i := ids.find(sid)
		if i > 0 and loop.has(ids[0]):
			var base := _perimeter(box, float(loop.find(ids[0])) / float(loop.size()))
			var dirv := (box.get_center() - base).normalized()
			return (base + dirv * 13.0 * i).round()
	return Vector2.INF


static func _perimeter(box: Rect2, f: float) -> Vector2:
	var w := box.size.x
	var h := box.size.y
	var t := fposmod(f, 1.0) * 2.0 * (w + h)
	if t < w:
		return (box.position + Vector2(t, 0)).round()
	t -= w
	if t < h:
		return (box.position + Vector2(w, t)).round()
	t -= h
	if t < w:
		return (box.position + Vector2(w - t, h)).round()
	t -= w
	return (box.position + Vector2(0, h - t)).round()


var _pending_center := ""


func _center_on(sid: String) -> void:
	if size.x < 200.0:
		_pending_center = sid   # 아직 크기가 정해지지 않았다: 그릴 때 맞춘다
		_scroll = 0.0
		return
	_pending_center = ""
	var lay := _get_layout(line)
	var pos: Dictionary = lay["pos"]
	if not (lay["loop"] as Array).is_empty() or not pos.has(sid):
		_scroll = 0.0
		return
	var r := _strip_rect()
	_scroll = (pos[sid] as Vector2).x * STEP - r.size.x * 0.5 + 18.0
	_clamp_scroll()


func _clamp_scroll() -> void:
	var lay := _get_layout(line)
	var r := _strip_rect()
	var max_s := maxf(0.0, int(lay["cols"]) * STEP + 36.0 - r.size.x)
	_scroll = clampf(_scroll, 0.0, max_s)


# ── 입력 ───────────────────────────────────────────────────

func _gui_input(event: InputEvent) -> void:
	if session == null:
		return
	if event is InputEventMouseMotion and _dragging and line == ALL:
		var mw := event as InputEventMouseMotion
		_wv_center -= mw.relative / maxf(1.0, _wv_scale)
		_drag_moved += mw.relative.length()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_scroll -= mm.relative.x
		_drag_moved += absf(mm.relative.x)
		_clamp_scroll()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN) and line == ALL:
			if mb.pressed:
				world_zoom(1.25 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8, mb.position)
				accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed:
				_scroll += STEP * 2.0 * (1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1.0)
				_clamp_scroll()
				accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = _strip_rect().has_point(mb.position)
				_drag_moved = 0.0
			else:
				_dragging = false
				if _drag_moved < 4.0:
					click(mb.position)
				accept_event()


## 클릭 처리 (테스트에서도 부른다)
func click(p: Vector2) -> void:
	for h: Array in _hits:
		if (h[0] as Rect2).has_point(p):
			_on_hit(h[1], h[2])
			return
	# 노선 띠(또는 전체 노선도)의 역
	var best := ""
	var best_d := 9.0
	for sid in (session.network.stations.keys() if line == ALL else _line_stations()):
		var q := world_point(sid) if line == ALL else strip_point(sid)
		if q != Vector2.INF and q.distance_to(p) < best_d:
			best_d = q.distance_to(p)
			best = sid
	if not best.is_empty():
		select_station(best)


func select_station(sid: String) -> void:
	selected = sid
	var net := session.network
	if net.next_stations(sid, tt_dir).is_empty():
		tt_dir = Train.Dir.UP if tt_dir == Train.Dir.DOWN else Train.Dir.DOWN
	queue_redraw()


func _on_hit(kind: String, value: Variant) -> void:
	match kind:
		"line":
			_set_line(str(value))
		"close":
			selected = ""
		"dir":
			tt_dir = int(value)
		"transfer":
			var sid := str(value)
			_set_line(session.network.line_of(sid), sid)
			select_station(sid)
		"mini":
			var sid := str(value)
			_set_line(session.network.line_of(sid), sid)
		"zoom":
			world_zoom(float(value), _strip_rect().get_center())


func _line_stations() -> Array:
	var out: Array = []
	for sid: String in session.network.stations:
		if session.network.line_of(sid) == line:
			out.append(sid)
	return out


## 이 호선 급행: { "has": bool, "stops": {역: true}, "links": {"a|b": true} } (오늘 급행이 서는 역 — 판마다 바뀐다)
func _express_info(l: String) -> Dictionary:
	var net := session.network
	var stops := {}
	var links := {}
	var has := false
	for sp in net.services:
		if sp.kind != ServicePattern.Kind.EXPRESS:
			continue   # 급행 띠: 급행만 (쾌속·특급·직통은 따로 안내)
		if l != ALL:
			var on_line := false
			for sid in sp.route:
				if net.line_of(sid) == l:
					on_line = true
					break
			if not on_line:
				continue
		has = true
		for k in sp.route.size():
			var sid: String = sp.route[k]
			if sp.stops_at(sid) or k == 0 or k == sp.route.size() - 1:
				stops[sid] = true
			if k > 0:
				links[sp.route[k - 1] + "|" + sid] = true
				links[sid + "|" + sp.route[k - 1]] = true
	return { "has": has, "stops": stops, "links": links }


# ── 그리기 ─────────────────────────────────────────────────

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	_hits.clear()
	if session == null:
		return
	# 노선 띠를 먼저 그리고, 왼쪽 패널과 위 탭으로 넘친 부분을 덮는다
	if line == ALL:
		_draw_world(_strip_rect())
	else:
		_draw_strip()
	draw_rect(Rect2(0, TOP_H + 1, LEFT_W + 3, size.y - TOP_H - 1), BG)
	draw_rect(Rect2(0, TOP_H + 1, LEFT_W, size.y - TOP_H - 1), PANEL)
	if (selected.is_empty() or not session.network.has_station(selected)) and line == ALL:
		_draw_legend(Rect2(0, TOP_H + 1, LEFT_W, size.y - TOP_H - 1))
	elif selected.is_empty() or not session.network.has_station(selected):
		_draw_minimap(Rect2(0, TOP_H + 1, LEFT_W, size.y - TOP_H - 1))
	else:
		_draw_timetable(Rect2(0, TOP_H + 1, LEFT_W, size.y - TOP_H - 1))
	draw_rect(Rect2(0, 0, size.x, TOP_H + 1), BG)
	_draw_tabs()


func _text(p: Vector2, s: String, c: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string(SMALL_FONT, Vector2(roundf(p.x), roundf(p.y + 8)), s, align, w, FS, c)


func _tw(s: String) -> float:
	return SMALL_FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x


func _chip(x: float, y: float, label: String, color: Color, on: bool, kind: String, value: Variant) -> float:
	var w := _tw(label) + 8.0
	var r := Rect2(x, y, w, 12)
	draw_rect(r, color if on else Color("dde1e7"))
	_text(Vector2(x + 4, y + 1), label, Color.WHITE if on else DIM)
	_hits.append([r, kind, value])
	return x + w + 3.0


func _draw_tabs() -> void:
	var net := session.network
	var x := 2.0
	x = _chip(x, 1, "전체", INK, line == ALL, "line", ALL)
	var ls := net.lines()
	for l in ls:
		# 호선이 많으면 동그라미 번호만 (고른 호선은 "④ 4호선"으로)
		var label := "%s %s호선" % [RailNetwork.LINE_BADGE.get(l, l), l]
		if ls.size() > 4 and l != line:
			label = str(RailNetwork.LINE_BADGE.get(l, l))
		x = _chip(x, 1, label, RailNetwork.LINE_COLORS.get(l, INK), l == line, "line", l)
	var hint := "역 누르기: 시간표 · 끌기: 이동 · 휠: 확대" if line == ALL else "역 누르기: 시간표 · 끌기/휠: 이동 · ←/→ 호선"
	if _tw(hint) + 8 > size.x - x:
		hint = "끌기: 이동 · 휠: 확대" if line == ALL else "←/→ 호선"
	if _tw(hint) + 8 > size.x - x:
		return
	draw_rect(Rect2(size.x - _tw(hint) - 4, 1, _tw(hint) + 4, 12), BG)
	_text(Vector2(size.x - _tw(hint) - 2, 2), hint, DIM)


## 전체 미니맵: 호선별 색, 고른 호선은 굵게. 누르면 그 근처 역의 호선으로.
func _draw_minimap(r: Rect2) -> void:
	var net := session.network
	# 노선 띠 가운데쯤 보이는 역의 실제 위치 주변을 확대 (다른 호선은 흐리게)
	var center_sid := ""
	var best_d := INF
	var sc := _strip_rect().get_center()
	for sid in _line_stations():
		var q1 := strip_point(sid)
		if q1 != Vector2.INF and q1.distance_to(sc) < best_d:
			best_d = q1.distance_to(sc)
			center_sid = sid
	var cpos: Vector2 = net.map_pos.get(center_sid, net.map_rect.get_center())
	var span := Vector2(14.0, 14.0 * (r.size.y - 18.0) / r.size.x)
	var mr := Rect2(cpos - span * 0.5, span)
	var inner := r.grow(-6)
	inner.size.y -= 12
	var z := minf(inner.size.x / maxf(1.0, mr.size.x), inner.size.y / maxf(1.0, mr.size.y))
	var off := inner.position + (inner.size - mr.size * z) * 0.5
	var P := func(sid: String) -> Vector2:
		return (off + ((net.map_pos[sid] as Vector2) - mr.position) * z).round()
	var clip := r.grow(-2)
	for link in net.map_links:
		var pa: Vector2 = P.call(link[0])
		var pb: Vector2 = P.call(link[1])
		if not clip.has_point(pa) and not clip.has_point(pb):
			continue
		var l := net.line_of(link[0])
		var c := net.line_color(link[0])
		if l != line:
			c = c.lerp(PANEL, 0.55)
		draw_line(pa, pb, c, 2.0 if l == line else 1.0)
	# 통제 구간 (깜빡임)
	if fmod(_blink, 0.6) < 0.35:
		for c: Dictionary in session.scheduler.active_closures(session.clock.time_sec):
			var cs: PackedStringArray = c["stations"]
			for k in cs.size() - 1:
				draw_line(P.call(cs[k]), P.call(cs[k + 1]), RED, 3.0)
	# 환승역 이름 (겹치면 건너뛴다)
	var placed: Array = []
	for sid: String in net.map_pos:
		if net.line_of(sid) != line or (net.transfer_targets(sid).is_empty() and not net.is_branch(sid)):
			continue
		var q: Vector2 = P.call(sid)
		if not clip.has_point(q):
			continue
		draw_circle(q, 2.5, INK)
		var nm := net.station_name(sid)
		var w := _tw(nm)
		for lo: Vector2 in [Vector2(3, -10), Vector2(3, 1), Vector2(-3 - w, -10), Vector2(-3 - w, 1)]:
			var rect := Rect2(q + lo, Vector2(w, 10))
			if not clip.encloses(rect):
				continue
			var free := true
			for pr: Rect2 in placed:
				if pr.intersects(rect):
					free = false
					break
			if free:
				placed.append(rect)
				draw_rect(rect.grow(1), Color(PANEL, 0.85))
				_text(rect.position, nm, Color("4b5563"))
				break
	var on := fmod(_blink, 0.6) < 0.35
	var me: Vector2 = P.call(_here())
	if on and clip.has_point(me):
		draw_rect(Rect2(me.x - 2, me.y - 2, 5, 5), ME)
	var g: Vector2 = P.call(session.destination_id)
	if clip.has_point(g):
		draw_rect(Rect2(g.x, g.y - 6, 1, 6), GREEN)
		draw_rect(Rect2(g.x + 1, g.y - 6, 3, 2), GREEN)
	draw_rect(Rect2(r.position.x, r.end.y - 12, r.size.x, 12), PANEL)
	_text(Vector2(r.position.x + 4, r.end.y - 11), "실제 위치 · 누르면 그 호선", DIM)
	# 클릭: 다른 호선 역을 누르면 그 호선으로
	for sid: String in net.map_pos:
		var q: Vector2 = P.call(sid)
		if clip.has_point(q):
			_hits.append([Rect2(q - Vector2(3, 3), Vector2(7, 7)), "mini", sid])


## 누른 역의 시간표
func _draw_timetable(r: Rect2) -> void:
	var net := session.network
	var t := session.clock.time_sec
	var lc := net.line_color(selected)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 12)), lc)
	_text(r.position + Vector2(3, 1), "%s %s 시간표" % [net.line_badge(selected), net.station_name(selected)], Color.WHITE)
	var close := Rect2(r.end.x - 14, r.position.y, 14, 12)
	_text(close.position + Vector2(3, 1), "✕", Color.WHITE)
	_hits.append([close, "close", ""])
	var y := r.position.y + 14.0
	var x := r.position.x + 2.0
	var exi := _express_info(net.line_of(selected))
	if exi["has"]:
		var stop_here: bool = (exi["stops"] as Dictionary).has(selected)
		var tag := "● 오늘 급행 정차역" if stop_here else "○ 급행 통과역 (완행만 정차)"
		draw_rect(Rect2(x, y, _tw(tag) + 6, 11), PURPLE if stop_here else Color("dde1e7"))
		_text(Vector2(x + 3, y), tag, Color.WHITE if stop_here else DIM)
		y += 13.0
	for d: int in [Train.Dir.DOWN, Train.Dir.UP]:
		if net.next_stations(selected, d).is_empty():
			continue
		var lab := net.direction_label(selected, d).trim_suffix(" 방면")
		if _tw(lab) > 58.0:
			lab = lab.split("·")[0]
		lab = ("%s ▶" if d == Train.Dir.DOWN else "◀ %s") % lab
		x = _chip(x, y, lab, lc, d == tt_dir, "dir", d)
	y += 15.0
	var n := TT_ROWS + (3 if session.passives.has("battery") else 0)
	var list := session.scheduler.upcoming(selected, tt_dir, t, n)
	if list.is_empty():
		_text(Vector2(r.position.x + 3, y), "예정된 열차가 없습니다", DIM)
	for k in list.size():
		var tr: Train = list[k]["train"]
		var i := tr.index_of(selected)
		var yy := y + k * 12.0
		if yy > r.end.y - 24.0:
			break
		if k % 2 == 0:
			draw_rect(Rect2(r.position.x + 1, yy - 1, r.size.x - 2, 12), Color("eef1f5"))
		_text(Vector2(r.position.x + 2, yy), GameClock.format_hhmm(tr.arr0(i)), INK)
		var name := tr.display_name()
		if net.platform_count(selected) > 1:
			name = "%d번 %s" % [tr.platform_at(i), name]
		_text(Vector2(r.position.x + 32, yy), name, RED if tr.is_limited() else (PURPLE if tr.is_express() else (ME.darkened(0.2) if tr == session.train else lc.darkened(0.1))))
		var d := tr.arr(i) - tr.arr0(i)
		var st := "정시"
		var sc := GREEN
		if not tr.held_text(t).is_empty():
			st = "정차중"
			sc = RED
		elif d >= 60.0:
			st = "+%d분" % int(round(d / 60.0))
			sc = RED
		_text(Vector2(r.end.x - 3 - _tw(st), yy), st, sc)
	# 환승: 눌러서 그 호선으로
	var tf := net.transfer_targets(selected)
	if not tf.is_empty():
		var tx := r.position.x + 2.0
		_text(Vector2(tx, r.end.y - 12), "환승", DIM)
		tx += 22.0
		for sid: String in tf:
			tx = _chip(tx, r.end.y - 13, "%s %s호선" % [net.line_badge(sid), net.line_of(sid)], net.line_color(sid), true, "transfer", sid)
	else:
		_text(Vector2(r.position.x + 3, r.end.y - 12), "(시발 > 종착)은 시간표 탭에서", DIM)


func _draw_strip() -> void:
	if not _pending_center.is_empty() and size.x >= 200.0:
		_center_on(_pending_center)
	_clamp_scroll()
	var net := session.network
	var r := _strip_rect()
	var lay := _get_layout(line)
	var lc := net.line_color(_line_stations()[0])
	var t := session.clock.time_sec
	var on := fmod(_blink, 0.6) < 0.35
	draw_rect(r, BG)
	# 노선
	var loop: Array = lay["loop"]
	if not loop.is_empty():
		var box := Rect2(r.position + Vector2(14, 16), r.size - Vector2(28, 30))
		for k in loop.size():
			draw_line(strip_point(loop[k]), strip_point(loop[(k + 1) % loop.size()]), lc, 4.0)
		var c := box.get_center()
		_text(Vector2(c.x - 60, c.y - 16), "%s호선 순환선" % line, lc, HORIZONTAL_ALIGNMENT_CENTER, 120)
		_text(Vector2(c.x - 70, c.y - 4), "외선(시계 방향) ▶ · ◀ 내선", DIM, HORIZONTAL_ALIGNMENT_CENTER, 140)
	for link: Array in lay["links"]:
		var a := strip_point(link[0])
		var b := strip_point(link[1])
		if a == Vector2.INF or b == Vector2.INF:
			continue
		if a.y != b.y and loop.is_empty():
			# 갈라지는 곳: 짧게 비스듬히 갔다가 수평으로
			var mid := Vector2(a.x + STEP * 0.5, b.y)
			draw_line(a, mid, lc, 4.0)
			draw_line(mid, b, lc, 4.0)
		else:
			draw_line(a, b, lc, 4.0)
	# 급행 선: 노선 아래에 보라색 선을 하나 더 긋고, 급행이 서는 역에만 점을 찍는다
	var ex := _express_info(line)
	var has_express: bool = ex["has"]
	_line_has_express = has_express and loop.is_empty()
	var express_stop: Dictionary = ex["stops"]
	if has_express and loop.is_empty():
		var ex_links: Dictionary = ex["links"]
		var off := Vector2(0, EX_OFF)
		for link: Array in lay["links"]:
			if not ex_links.has(str(link[0]) + "|" + str(link[1])):
				continue
			var ea := strip_point(link[0])
			var eb := strip_point(link[1])
			if ea == Vector2.INF or eb == Vector2.INF:
				continue
			if ea.y != eb.y:
				var em := Vector2(ea.x + STEP * 0.5, eb.y)
				draw_line(ea + off, em + off, PURPLE, 2.0)
				draw_line(em + off, eb + off, PURPLE, 2.0)
			else:
				draw_line(ea + off, eb + off, PURPLE, 2.0)
	# 열차 사고 통제 구간: 빨간 선으로 깜빡깜빡
	for c: Dictionary in session.scheduler.active_closures(t):
		var cs: PackedStringArray = c["stations"]
		if net.line_of(cs[0]) != line:
			continue
		for k in cs.size() - 1:
			var a := strip_point(cs[k])
			var b := strip_point(cs[k + 1])
			if a == Vector2.INF or b == Vector2.INF:
				continue
			if on:
				if a.y != b.y and loop.is_empty():
					var mid := Vector2(a.x + STEP * 0.5, b.y)
					draw_line(a, mid, RED, 6.0)
					draw_line(mid, b, RED, 6.0)
				else:
					draw_line(a, b, RED, 6.0)
			var m := (a + b) * 0.5
			draw_line(m + Vector2(-3, -3), m + Vector2(3, 3), Color.WHITE if on else RED, 2.0)
			draw_line(m + Vector2(-3, 3), m + Vector2(3, -3), Color.WHITE if on else RED, 2.0)
		var mid_sid := cs[cs.size() / 2]
		var mp := strip_point(mid_sid)
		if mp != Vector2.INF:
			var lab := "통제 ~%s" % GameClock.format_hhmm(float(c["until"]))
			draw_rect(Rect2(mp.x - _tw(lab) * 0.5 - 2, mp.y - 27, _tw(lab) + 4, 11), RED)
			_text(Vector2(mp.x - _tw(lab) * 0.5, mp.y - 27), lab, Color.WHITE)
	# 역과 이름
	var used: Array[Rect2] = []
	var here := _here()
	var stations := _line_stations()
	# 이름 우선순위: 고른 역·나·목적지·환승역을 먼저
	stations.sort_custom(func(a: String, b: String) -> bool: return _label_rank(a) < _label_rank(b))
	for sid: String in stations:
		var p := strip_point(sid)
		if p == Vector2.INF or p.x < r.position.x - 30 or p.x > r.end.x + 30:
			continue
		var tf := not net.transfer_targets(sid).is_empty() or net.is_branch(sid)
		if tf:
			draw_circle(p, 4.5, INK)
			draw_circle(p, 3.0, Color.WHITE)
		else:
			draw_rect(Rect2(p.x - 2, p.y - 2, 5, 5), Color.WHITE)
			draw_rect(Rect2(p.x - 2, p.y - 2, 5, 1), lc)
			draw_rect(Rect2(p.x - 2, p.y + 2, 5, 1), lc)
			draw_rect(Rect2(p.x - 2, p.y - 2, 1, 5), lc)
			draw_rect(Rect2(p.x + 2, p.y - 2, 1, 5), lc)
		var ex_stop: bool = has_express and express_stop.has(sid)
		if ex_stop and loop.is_empty():
			draw_circle(p + Vector2(0, EX_OFF), 3.5, PURPLE)
			draw_circle(p + Vector2(0, EX_OFF), 1.5, Color.WHITE)
		var name := net.station_name(sid)
		var w := _tw(name)
		var color := INK if tf else Color("4b5563")
		if ex_stop:
			color = PURPLE   # 급행이 서는 역은 이름도 보라색
		if sid == session.destination_id:
			color = GREEN
		if sid == selected:
			color = RED
		var rr := _label_rect(sid, p, w, lay)
		var free := true
		for u in used:
			if u.grow(1.0).intersects(rr):
				free = false
				break
		if free or _label_rank(sid) < 3:
			used.append(rr)
			_text(rr.position, name, color)
	# 열차
	for tr in session.scheduler.trains:
		if net.line_of(tr.station_at(0)) != line:
			continue
		var pos := tr.position_at(t)
		if pos.is_empty():
			continue
		var a := strip_point(tr.station_at(pos["a"]))
		var b := strip_point(tr.station_at(pos["b"]))
		if a == Vector2.INF or b == Vector2.INF:
			continue
		var p := a.lerp(b, smoothstep(0.0, 1.0, pos["f"]))
		if p.x < r.position.x or p.x > r.end.x:
			continue
		var c := PURPLE if tr.is_express() else ORANGE
		if not tr.held_at(t).is_empty():
			c = RED if on else Color("7a0000")
		if tr == session.train:
			c = ME if on else INK
		var dy := -9.0 if tr.direction == Train.Dir.DOWN else (10.0 if has_express else 6.0)
		if not loop.is_empty() and loop.has(tr.station_at(pos["a"])):
			dy = -2.0
		draw_colored_polygon(PackedVector2Array([p + Vector2(-3, dy), p + Vector2(3, dy), p + Vector2(0, dy + 4)]), c)
	# 고른 역, 나, 목적지
	if not selected.is_empty():
		var s := strip_point(selected)
		if s != Vector2.INF:
			draw_arc(s, 7, 0, TAU, 16, RED, 2.0)
	var me := strip_point(here)
	if me != Vector2.INF and session.train == null:
		draw_arc(me, 6, 0, TAU, 16, ME, 2.0)
	var g := strip_point(session.destination_id)
	if g != Vector2.INF:
		draw_rect(Rect2(g.x, g.y - 16, 1, 9), GREEN)
		draw_rect(Rect2(g.x + 1, g.y - 16, 5, 3), GREEN)
	# 범례
	var legend := "▼완행 ▼급행 ◎환승" + ("  ━●보라 = 급행 정차역" if has_express else "")
	var ly := r.position.y + 1.0 if not loop.is_empty() else r.end.y - 11.0   # 순환선은 아래 변 역 이름을 가리지 않게 위에
	if not loop.is_empty():
		ly = r.position.y + r.size.y * 0.5 + 10.0
		_text(Vector2(r.get_center().x - _tw(legend) * 0.5, ly), legend, DIM)
	else:
		draw_rect(Rect2(r.position.x, ly, _tw(legend) + 6, 11), BG)
		_text(Vector2(r.position.x + 2, ly), legend, DIM)
	# 띠가 더 있으면 끝에 화살표
	if loop.is_empty():
		var max_s := maxf(0.0, int(lay["cols"]) * STEP + 36.0 - r.size.x)
		if _scroll > 1.0:
			_text(Vector2(r.position.x + 1, r.position.y + r.size.y * 0.5 - 4), "◀", DIM)
		if _scroll < max_s - 1.0:
			_text(Vector2(r.end.x - 9, r.position.y + r.size.y * 0.5 - 4), "▶", DIM)


func _label_rank(sid: String) -> int:
	if sid == selected:
		return 0
	if sid == _here() or sid == session.destination_id:
		return 1
	if not session.network.transfer_targets(sid).is_empty() or session.network.is_branch(sid):
		return 2
	return 5


## 역 이름 자리: 일반 노선은 위·아래 번갈아, 순환선은 상자 바깥쪽(위 변은 위, 아래 변은 아래, 양옆은 안쪽)
func _label_rect(sid: String, p: Vector2, w: float, lay: Dictionary) -> Rect2:
	var loop: Array = lay["loop"]
	if not loop.is_empty():
		var r := _strip_rect()
		var box := Rect2(r.position + Vector2(14, 16), r.size - Vector2(28, 30))
		if not loop.has(sid):
			return Rect2(p.x + 5, p.y - 4, w, 9)          # 지선: 오른쪽
		if absf(p.y - box.position.y) < 1.0:
			return Rect2(p.x - w * 0.5, p.y - 14, w, 9)
		if absf(p.y - box.end.y) < 1.0:
			return Rect2(p.x - w * 0.5, p.y + 6, w, 9)
		if absf(p.x - box.position.x) < 1.0:
			return Rect2(p.x + 6, p.y - 4, w, 9)
		return Rect2(p.x - 6 - w, p.y - 4, w, 9)
	var pos: Dictionary = lay["pos"]
	var q: Vector2 = pos.get(sid, Vector2.ZERO)
	var below := p.y + (15.0 if _line_has_express else 7.0)   # 급행 선(과 상행 열차 표시)이 있으면 그 아래로
	return Rect2(p.x - w * 0.5, p.y - 15 if int(q.x) % 2 == 0 else below, w, 9)


# ── 전체 노선도 ─────────────────────────────────────────────

## 지도 1칸이 몇 픽셀일 때 역 사이가 보기 좋은지 (역 간격의 중앙값 기준)
func _world_base_scale() -> float:
	var net := session.network
	var ds: Array = []
	for link in net.map_links:
		var d := (net.map_pos[link[0]] as Vector2).distance_to(net.map_pos[link[1]])
		if d > 0.0001:
			ds.append(d)
	if ds.is_empty():
		return 30.0
	ds.sort()
	return 30.0 / float(ds[ds.size() / 2])


func _world_focus(sid: String) -> void:
	var net := session.network
	if _wv_scale <= 0.0:
		_wv_scale = _world_base_scale()
	_wv_center = net.map_pos.get(sid, net.map_rect.get_center())


func world_zoom(f: float, at: Vector2) -> void:
	if _wv_scale <= 0.0:
		_wv_scale = _world_base_scale()
	var base := _world_base_scale()
	var c := _strip_rect().get_center()
	var before := _wv_center + (at - c) / _wv_scale
	_wv_scale = clampf(_wv_scale * f, base * 0.3, base * 2.5)
	_wv_center = before - (at - c) / _wv_scale


## 전체 노선도 위의 화면 좌표
func world_point(sid: String) -> Vector2:
	var net := session.network
	if not net.map_pos.has(sid):
		return Vector2.INF
	if _wv_scale <= 0.0:
		_world_focus(_here())
	return (_strip_rect().get_center() + ((net.map_pos[sid] as Vector2) - _wv_center) * _wv_scale).round()


func _draw_world(r: Rect2) -> void:
	var net := session.network
	if _wv_scale <= 0.0:
		_world_focus(_here())
	# 지도가 화면 밖으로 다 나가지 않게
	var mr := net.map_rect.grow(1.0)
	_wv_center = _wv_center.clamp(mr.position, mr.end)
	draw_rect(r, BG)
	var clip := r.grow(-1)
	var on := fmod(_blink, 0.6) < 0.35
	# 노선
	for link in net.map_links:
		var a := world_point(link[0])
		var b := world_point(link[1])
		if not Rect2(a, Vector2.ZERO).expand(b).grow(4).intersects(clip):
			continue
		draw_line(a, b, net.line_color(link[0]), 3.0 if _wv_scale >= _world_base_scale() * 0.75 else 2.0)
	# 열차 사고 통제 구간
	if on:
		for c: Dictionary in session.scheduler.active_closures(session.clock.time_sec):
			var cs: PackedStringArray = c["stations"]
			for k in cs.size() - 1:
				draw_line(world_point(cs[k]), world_point(cs[k + 1]), RED, 4.0)
	# 역: 같은 자리(환승역)는 한 번만, 환승역은 흰 동그라미에 검은 테
	var groups := {}
	for sid: String in net.map_pos:
		var q := world_point(sid)
		var key := "%d,%d" % [int(q.x), int(q.y)]
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(sid)
	var here := _here()
	var wex := _express_info(ALL)
	var labels: Array = []   # [rank, sid, pos]
	for key: String in groups:
		var g: Array = groups[key]
		var sid: String = g[0]
		var q := world_point(sid)
		if not clip.grow(-2).has_point(q):
			continue
		var xfer := g.size() > 1 or not net.transfer_targets(sid).is_empty() or net.is_branch(sid)
		var exs := false
		for s2: String in g:
			if (wex["stops"] as Dictionary).has(s2):
				exs = true
		if xfer:
			draw_circle(q, 4.5, INK)
			draw_circle(q, 3.0, PURPLE if exs else Color.WHITE)
		else:
			draw_circle(q, 2.5, PURPLE if exs else net.line_color(sid))
			draw_circle(q, 1.4, Color.WHITE)
		var rank := 1 if xfer else 2
		for s2: String in g:
			if s2 == here or s2 == session.destination_id or s2 == selected:
				rank = 0
		labels.append([rank, sid, q])
	# 이름: 중요한 역부터, 겹치면 건너뛴다 (작게 보면 환승역만)
	labels.sort_custom(func(x: Array, y: Array) -> bool: return int(x[0]) < int(y[0]))
	var placed: Array = []
	var named: Dictionary = {}   # 이름 -> 이미 이름을 붙인 자리 (환승역은 호선마다 역이 따로 있어도 이름은 한 번만)
	var small := _wv_scale < _world_base_scale() * 0.75
	for lb: Array in labels:
		if small and int(lb[0]) == 2:
			continue
		var nm := net.station_name(lb[1])
		var w := _tw(nm)
		var q: Vector2 = lb[2]
		if named.has(nm) and (named[nm] as Vector2).distance_to(q) < 40.0:
			continue
		named[nm] = q
		var rect := Rect2()
		var ok := false
		for off: Vector2 in [Vector2(5, -11), Vector2(5, 2), Vector2(-5 - w, -11), Vector2(-5 - w, 2),
				Vector2(-w * 0.5, -15), Vector2(-w * 0.5, 6), Vector2(6, -5), Vector2(-6 - w, -5)]:
			rect = Rect2(q + off, Vector2(w, 10))
			if not clip.encloses(rect):
				continue
			ok = true
			for pr: Rect2 in placed:
				if pr.intersects(rect):
					ok = false
					break
			if ok:
				break
		if not ok:
			continue
		placed.append(rect)
		var col := INK if int(lb[0]) <= 1 else DIM
		if lb[1] == selected:
			col = RED
		draw_rect(rect.grow(1), Color(BG, 0.9))
		_text(rect.position, nm, col)
		if int(lb[0]) <= 1:
			_text(rect.position + Vector2(1, 0), nm, col)   # 환승역·내 역은 굵게
			placed[placed.size() - 1] = rect.grow_individual(0, 0, 1, 0)
	# 나 · 목적지
	var me := world_point(here)
	if on and clip.has_point(me):
		draw_rect(Rect2(me.x - 3, me.y - 3, 7, 7), ME)
		draw_rect(Rect2(me.x - 3, me.y - 3, 7, 7), INK, false, 1.0)
	var gp := world_point(session.destination_id)
	if clip.has_point(gp):
		draw_rect(Rect2(gp.x, gp.y - 9, 1, 9), GREEN)
		draw_rect(Rect2(gp.x + 1, gp.y - 9, 5, 3), GREEN)
	# 확대·축소 단추
	var bx := r.end.x - 16
	var by := r.end.y - 30
	for k in 2:
		var br := Rect2(bx, by + k * 14, 13, 13)
		draw_rect(br, PANEL)
		draw_rect(br, DIM, false, 1.0)
		_text(br.position + Vector2(3, 1), "+" if k == 0 else "-", INK)
		_hits.append([br, "zoom", 1.25 if k == 0 else 0.8])


## 전체 노선도일 때 왼쪽: 범례
func _draw_legend(r: Rect2) -> void:
	var net := session.network
	var x0 := r.position.x
	var y := r.position.y + 6
	_text(Vector2(x0 + 6, y), "전체 노선도", INK)
	y += 16
	for l in net.lines():
		var c: Color = RailNetwork.LINE_COLORS.get(l, INK)
		draw_rect(Rect2(x0 + 6, y + 4, 16, 3), c)
		_hits.append([Rect2(x0 + 4, y, r.size.x - 8, 12), "line", l])
		_text(Vector2(x0 + 26, y), "%s호선 (누르면 노선 띠)" % l, DIM)
		y += 14
	y += 4
	draw_circle(Vector2(x0 + 14, y + 5), 4.5, INK)
	draw_circle(Vector2(x0 + 14, y + 5), 3.0, Color.WHITE)
	_text(Vector2(x0 + 26, y), "환승역", DIM)
	y += 14
	draw_circle(Vector2(x0 + 14, y + 5), 3.0, PURPLE)
	draw_circle(Vector2(x0 + 14, y + 5), 1.3, Color.WHITE)
	_text(Vector2(x0 + 26, y), "급행 정차역 (오늘)", PURPLE)
	y += 14
	draw_rect(Rect2(x0 + 11, y + 2, 7, 7), ME)
	_text(Vector2(x0 + 26, y), "지금 위치", DIM)
	y += 14
	draw_rect(Rect2(x0 + 14, y, 1, 9), GREEN)
	draw_rect(Rect2(x0 + 15, y, 5, 3), GREEN)
	_text(Vector2(x0 + 26, y), "목적지 " + net.station_name(session.destination_id), DIM)
	y += 14
	if not session.scheduler.active_closures(session.clock.time_sec).is_empty():
		draw_rect(Rect2(x0 + 6, y + 4, 16, 3), RED)
		_text(Vector2(x0 + 26, y), "운행 통제 구간", RED)
