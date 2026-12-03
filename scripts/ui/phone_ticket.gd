class_name PhoneTicket
extends Control
## 휴대전화 5번 탭: 승차권 예매 (특급·직통).
## 종류(특급/직통, 둘 다 다니는 노선만)·출발역·도착역을 고르면 지금부터 떠나는 열차가 나오고, 골라서 예매하면 지정석 승차권이 생긴다.
## 조작: 마우스로 ◀ ▶·[예매], 또는 ↑/↓ 항목 · ←/→ 역 바꾸기 · Enter 예매

const SMALL_FONT := preload("res://assets/fonts/Galmuri9.ttf")
const FS := 10
const INK := Color("1b1f27")
const DIM := Color("6b7280")
const RED := Color("c8102e")
const NAVY := Color("1f2a44")
const GREEN := Color("16a34a")

var session: GameSession
var from_id := ""
var to_id := ""
var sel := 0                 ## 줄 번호: [종류,] 출발, 도착, 그다음 열차 줄 (_rows()로 정해진다)
var grade_k := 0             ## 고른 종류 (session.ticket_services()의 몇 번째)
var message := ""
var message_ok := true
var _hits: Array = []        ## [Rect2, 종류, 값]
var _options: Array[Dictionary] = []


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP


## 지금 고른 종류의 계통 (없으면 null)
func _sp() -> ServicePattern:
	var list := session.ticket_services()
	if list.is_empty():
		return null
	grade_k = clampi(grade_k, 0, list.size() - 1)
	return list[grade_k]


## 위쪽 선택 줄: 종류가 둘 이상이면 "grade" 줄이 먼저
func _rows() -> Array[String]:
	var out: Array[String] = []
	if session.ticket_services().size() > 1:
		out.append("grade")
	out.append("from")
	out.append("to")
	return out


func _row_of(kind: String) -> int:
	return _rows().find(kind)


## 탭을 열 때: 종류는 갈 길에 맞는 것, 출발은 지금 역(그 열차가 서면), 도착은 목적지(서면)
func reset_defaults() -> void:
	message = ""
	var list := session.ticket_services()
	for k in list.size():
		var st := session.limited_stops(list[k])
		if st.has(session.station_id) and st.has(session.destination_id):
			grade_k = k
			break
	_fit_stations()
	sel = _rows().size()


func _fit_stations() -> void:
	var stops := session.limited_stops(_sp())
	if stops.is_empty():
		return
	var here := session.station_id
	from_id = here if stops.has(here) else (from_id if stops.has(from_id) else stops[0])
	var dest := session.destination_id
	if stops.has(dest) and dest != from_id:
		to_id = dest
	elif not stops.has(to_id) or to_id == from_id:
		to_id = stops[stops.size() - 1] if stops[stops.size() - 1] != from_id else stops[0]


func move(delta: int) -> void:
	sel = clampi(sel + delta, 0, _rows().size() - 1 + maxi(1, _options.size()))
	queue_redraw()


## ←/→: 종류 줄이면 특급↔직통, 출발·도착 줄이면 역을 바꾼다
func change(delta: int) -> void:
	var rows := _rows()
	if sel < rows.size() and rows[sel] == "grade":
		var n := session.ticket_services().size()
		grade_k = posmod(grade_k + delta, maxi(1, n))
		_fit_stations()
		message = ""
		queue_redraw()
		return
	var stops := session.limited_stops(_sp())
	if stops.is_empty():
		return
	if sel < rows.size() and rows[sel] == "from":
		from_id = _step(stops, from_id, delta, to_id)
	elif sel < rows.size() and rows[sel] == "to":
		to_id = _step(stops, to_id, delta, from_id)
	message = ""
	queue_redraw()


func _step(stops: PackedStringArray, cur: String, delta: int, avoid: String) -> String:
	var k := stops.find(cur)
	for _i in stops.size():
		k = posmod(k + delta, stops.size())
		if stops[k] != avoid:
			return stops[k]
	return cur


func confirm() -> void:
	var r0 := _rows().size()
	if sel >= r0 and sel - r0 < _options.size():
		_buy(sel - r0)


func _buy(k: int) -> void:
	var o: Dictionary = _options[k]
	var err := session.buy_ticket(o["train"], from_id, to_id)
	message_ok = err.is_empty()
	message = "예매 완료! %s 열차를 %s역 승강장에서 타세요." % [(o["train"] as Train).display_name(), session.network.station_name(from_id)] if err.is_empty() else err
	queue_redraw()


func _process(_d: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var p := (event as InputEventMouseButton).position
		for h: Array in _hits:
			if (h[0] as Rect2).has_point(p):
				match str(h[1]):
					"grade", "from", "to":
						sel = _row_of(str(h[1]))
						change(int(h[2]))
					"buy":
						sel = _rows().size() + int(h[2])
						_buy(int(h[2]))
				accept_event()
				return


func _text(p: Vector2, s: String, c: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string(SMALL_FONT, Vector2(roundf(p.x), roundf(p.y + 8)), s, align, w, FS, c)


func _tw(s: String) -> float:
	return SMALL_FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x


func _draw() -> void:
	_hits.clear()
	draw_rect(Rect2(Vector2.ZERO, size), Color("f3f5f8"))
	if session == null:
		return
	var net := session.network
	# 머리: 빨강·남색 띠 (특급 열차 도색)
	draw_rect(Rect2(0, 0, size.x, 14), NAVY)
	draw_rect(Rect2(0, 12, size.x, 2), RED)
	_text(Vector2(4, 2), "승차권 예매 (특급·직통)" if session.ticket_services().size() > 1 else "특급 승차권 예매", Color.WHITE)
	var wallet := "실험 모드: 무료" if session.wallet < 0 else "보유 %d코인" % session.wallet
	_text(Vector2(size.x - _tw(wallet) - 4, 2), wallet, Color("f2c230"))
	var sp := _sp()
	if sp == null:
		_text(Vector2(6, 24), "승차권이 필요한 열차(특급·직통)가 다니지 않는 노선입니다.", DIM)
		return
	var stops := session.limited_stops(sp)
	if from_id.is_empty() or not stops.has(from_id) or not stops.has(to_id):
		_fit_stations()
	var grade := sp.kind_label()
	var y := 18.0
	var rows := _rows()
	for row in rows.size():
		var kind: String = rows[row]
		var label := "종류" if kind == "grade" else ("출발" if kind == "from" else "도착")
		var value := grade if kind == "grade" else net.station_name(from_id if kind == "from" else to_id)
		var rr := Rect2(2, y, size.x - 4, 14)
		if sel == row:
			draw_rect(rr, Color("dfe6f2"))
		_text(Vector2(6, y + 2), label, DIM)
		var lb := Rect2(40, y + 1, 14, 12)
		var rb := Rect2(170, y + 1, 14, 12)
		draw_rect(lb, Color("dde1e7"))
		draw_rect(rb, Color("dde1e7"))
		_text(lb.position + Vector2(3, 1), "◀", INK)
		_text(rb.position + Vector2(3, 1), "▶", INK)
		_text(Vector2(56, y + 2), value, RED if kind == "grade" else INK, HORIZONTAL_ALIGNMENT_CENTER, 112)
		_hits.append([lb, kind, -1])
		_hits.append([rb, kind, 1])
		y += 16
	var route_txt := grade + " 정차역: " + " · ".join(PackedStringArray(Array(stops).map(func(s: String) -> String: return net.station_name(s))))
	if _tw(route_txt) > size.x - 196:
		route_txt = "%s 정차역 %d곳 (%s ~ %s)" % [grade, stops.size(), net.station_name(stops[0]), net.station_name(stops[stops.size() - 1])]
	draw_string(SMALL_FONT, Vector2(192, 28), route_txt, HORIZONTAL_ALIGNMENT_LEFT, size.x - 196, FS, DIM)
	# 열차 목록
	_options = session.ticket_options(from_id, to_id, 4, sp)
	var r0 := rows.size()
	y += 2
	if _options.is_empty():
		_text(Vector2(6, y + 2), "예매할 수 있는 %s 열차가 없습니다 (방향·시간을 확인하세요)." % grade, DIM)
		y += 14
	for k in _options.size():
		var o: Dictionary = _options[k]
		var tr: Train = o["train"]
		var rr := Rect2(2, y, size.x - 4, 14)
		draw_rect(rr, Color("dfe6f2") if sel == r0 + k else (Color("eef1f5") if k % 2 == 0 else Color("f3f5f8")))
		var ride := int(round((float(o["arr"]) - float(o["dep"])) / 60.0))
		_text(Vector2(6, y + 2), "%s → %s" % [GameClock.format_hhmm(o["dep"]), GameClock.format_hhmm(o["arr"])], INK)
		_text(Vector2(92, y + 2), "%d분" % ride, DIM)
		_text(Vector2(120, y + 2), tr.display_name(), RED)
		var owned := false
		for tk in session.tickets:
			if int(tk["train_id"]) == tr.id:
				owned = true
		var price := "무료" if session.wallet < 0 else "%d코인" % int(o["price"])
		_text(Vector2(size.x - 92, y + 2), price, INK)
		var bb := Rect2(size.x - 44, y + 1, 40, 12)
		draw_rect(bb, GREEN if owned else RED)
		_text(bb.position + Vector2(0, 1), "보유" if owned else "예매", Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, bb.size.x)
		if not owned:
			_hits.append([bb, "buy", k])
		y += 15
	# 안내 / 내 승차권
	if not message.is_empty():
		_text(Vector2(6, y + 2), message, GREEN if message_ok else RED)
		y += 14
	y += 2
	draw_rect(Rect2(2, y, size.x - 4, 1), Color("cfd5dd"))
	y += 3
	if session.tickets.is_empty():
		_text(Vector2(6, y), "보유 승차권 없음 · 특급·직통은 승차권이 있어야 탈 수 있습니다", DIM)
	else:
		for tk in session.tickets.slice(maxi(0, session.tickets.size() - 3)):
			var line := "▣ %s %s  %s → %s  %s" % [GameClock.format_hhmm(tk["dep"]), tk["name"], net.station_name(tk["from"]), net.station_name(tk["to"]), tk["seat"]]
			_text(Vector2(6, y), line, NAVY)
			y += 12
	_text(Vector2(4, size.y - 11), "↑/↓ 고르기 · ←/→ 역 바꾸기 · Enter 예매 · 마우스로도 누를 수 있어요", DIM)
