class_name Phone
extends PanelContainer
## 플레이어의 휴대전화 (Tab으로 열고 닫기, 1~4로 탭 전환, ←/→로 역·노선 고르기).
##  1. 지연 안내: 운행 장애 목록과 내 쪽으로 오는 열차들의 지연
##  2. 시간표: 작은 노선도에서 역을 누르면 바로 그 역의 다음 열차 (예정/예상), 열차마다 (시발역 > 종착역)
##  3. 노선도: 전체 노선과 열차 위치, 고른 급행·완행의 정차역
##  4. 알림: 받은 알림 (묶인 열차 푸시 알림 포함)
##  5. 특급: 특급 승차권 예매 (어려움·하드코어)

enum Tab { DELAY, TIMETABLE, MAP, LOG, TICKET }

const SMALL_FONT := preload("res://assets/fonts/Galmuri9.ttf")
const MAX_LOG := 80
const WIDTH := { Tab.DELAY: 440.0, Tab.TIMETABLE: 440.0, Tab.MAP: 440.0, Tab.LOG: 440.0, Tab.TICKET: 440.0 }   ## 탭마다 폭이 바뀌면 글자가 잘려서 같은 폭으로
const INK := "#1b1f27"
const DIM := "#6b7280"
const RED := "#d7263d"
const BLUE := "#0052a4"
const PURPLE := "#9b3fd1"
const GREEN_TAG := "#1f9d4a"   ## 쾌속
const GREEN := "#16a34a"

var session: GameSession
var tab: int = Tab.DELAY
var unread: int = 0
var _log: PackedStringArray = PackedStringArray()
var _clock_label: Label
var _tab_buttons: Array[Button] = []
var _nav: HBoxContainer
var _nav_label: Label
var _body: RichTextLabel
var _map: PhoneMap               ## 시간표 탭: 역 고르기용 작은 지도
var _line_map: PhoneLineMap      ## 노선도 탭 (시안 C-2)
var _ticket: PhoneTicket         ## 특급 예매 탭
var _refresh_left := 0.0
var _tt_station: String = ""   ## 시간표로 보고 있는 역


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _box(Color("1a1d24"), Color("4a5060"), 3))
	var screen := PanelContainer.new()
	screen.add_theme_stylebox_override("panel", _box(Color("f3f5f8"), Color("1a1d24"), 4))
	add_child(screen)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	screen.add_child(v)

	var status := HBoxContainer.new()
	_clock_label = _small_label("00:00", Color(INK))
	status.add_child(_clock_label)
	var title := Label.new()
	title.text = "  지하철 알림이"
	title.add_theme_font_override("font", SMALL_FONT)
	title.add_theme_font_size_override("font_size", 10)
	title.add_theme_color_override("font_color", Color(BLUE))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.add_child(title)
	status.add_child(_small_label("LTE ▮▮▮ 82%", Color(INK)))
	v.add_child(status)


	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 2)
	for k in 5:
		var b := Button.new()
		b.text = ["1 지연", "2 시간표", "3 노선도", "4 알림", "5 예매"][k]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", SMALL_FONT)
		b.add_theme_font_size_override("font_size", 10)
		b.pressed.connect(set_tab.bind(k))
		tabs.add_child(b)
		_tab_buttons.append(b)
	v.add_child(tabs)

	# ◀ 역/노선 이름 ▶
	_nav = HBoxContainer.new()
	var left := _nav_button("◀", -1)
	_nav_label = _small_label("", Color(INK))
	_nav_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nav_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nav_label.clip_text = true
	var right := _nav_button("▶", 1)
	_nav.add_child(left)
	_nav.add_child(_nav_label)
	_nav.add_child(right)
	v.add_child(_nav)

	_map = PhoneMap.new()
	_map.session = session
	_map.custom_minimum_size = Vector2(0, 118)
	_map.station_clicked.connect(_on_station_clicked)
	v.add_child(_map)

	_line_map = PhoneLineMap.new()
	_line_map.session = session
	_line_map.custom_minimum_size = Vector2(0, 150)
	_line_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_line_map)

	_ticket = PhoneTicket.new()
	_ticket.session = session
	_ticket.custom_minimum_size = Vector2(0, 150)
	_ticket.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_ticket)

	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.scroll_active = true      # 내용이 길면 화면 안에서 스크롤 (휴대전화가 아래로 늘어나 잘리지 않게)
	_body.custom_minimum_size = Vector2(0, 30)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_font_override("normal_font", SMALL_FONT)
	_body.add_theme_font_override("bold_font", SMALL_FONT)
	_body.add_theme_font_size_override("normal_font_size", 10)
	_body.add_theme_font_size_override("bold_font_size", 10)
	_body.add_theme_color_override("default_color", Color(INK))
	v.add_child(_body)

	var foot := _small_label("[Tab] 닫기  [1~5] 탭  역을 누르면 시간표  [←/→] 역·노선  휠: 확대", Color(DIM))
	foot.clip_text = true
	foot.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(foot)
	set_tab(tab)


func _process(delta: float) -> void:
	if not visible or session == null:
		return
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = 0.5
		refresh()


## 휴대전화를 열 때: 시간표는 지금 있는 역(열차 안이면 다음 정차역)부터 보여 준다
func on_open() -> void:
	_tt_station = _default_station()
	_line_map.session = session
	_line_map.focus_current()
	if tab == Tab.LOG:
		unread = 0
	refresh()


func add_log(line: String, is_alert: bool = false) -> void:
	_log.append(line)
	while _log.size() > MAX_LOG:
		_log.remove_at(0)
	if is_alert and not (visible and tab == Tab.LOG):
		unread += 1


func set_tab(k: int) -> void:
	var prev := tab
	tab = clampi(k, 0, 4)
	if tab == Tab.TICKET and prev != Tab.TICKET and _ticket != null and session != null:
		_ticket.session = session
		_ticket.reset_defaults()
	for i in _tab_buttons.size():
		_tab_buttons[i].set_pressed_no_signal(i == tab)
	offset_left = -float(WIDTH[tab]) - 6.0
	if tab == Tab.LOG:
		unread = 0
	if _tt_station.is_empty() and session != null:
		_tt_station = _default_station()
	refresh()


## ←/→: 시간표에서는 역, 노선도에서는 운행계통을 바꾼다
func cycle(delta: int) -> void:
	if tab == Tab.TIMETABLE:
		var order := _station_order()
		var k := order.find(_tt_station)
		_tt_station = order[posmod(k + delta, order.size())]
	elif tab == Tab.MAP:
		_line_map.cycle_line(delta)
	elif tab == Tab.TICKET:
		_ticket.change(delta)
	refresh()


## ↑/↓ (특급 예매 탭)
func move(delta: int) -> void:
	if tab == Tab.TICKET:
		_ticket.move(delta)


## Enter (특급 예매 탭)
func confirm() -> void:
	if tab == Tab.TICKET:
		_ticket.confirm()


## 노선도에서 역을 누르면 그 역 시간표로
func _on_station_clicked(sid: String) -> void:
	_tt_station = sid
	if tab != Tab.TIMETABLE:
		set_tab(Tab.TIMETABLE)
	else:
		refresh()


func refresh() -> void:
	if session == null or _body == null:
		return
	_map.session = session
	_clock_label.text = GameClock.format_hhmm(session.clock.time_sec)
	_tab_buttons[Tab.LOG].text = "4 알림" if unread == 0 else "4 알림(%d)" % unread
	_line_map.session = session
	_line_map.visible = tab == Tab.MAP
	_ticket.session = session
	_ticket.visible = tab == Tab.TICKET
	_tab_buttons[Tab.TICKET].disabled = session.ticket_services().is_empty()
	_body.visible = tab != Tab.MAP and tab != Tab.TICKET
	_map.visible = tab == Tab.TIMETABLE
	_map.pick_mode = tab == Tab.TIMETABLE
	_map.selected_station = _tt_station if tab == Tab.TIMETABLE else ""
	_map.custom_minimum_size = Vector2(0, 72 if tab == Tab.TIMETABLE else 150)
	_nav.visible = tab == Tab.TIMETABLE
	_body.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if tab == Tab.MAP else Control.SIZE_EXPAND_FILL
	_body.fit_content = tab == Tab.MAP
	match tab:
		Tab.DELAY:
			_body.text = _delay_text()
		Tab.TIMETABLE:
			_nav_label.text = "%s역 시간표" % session.network.station_name(_tt_station).trim_suffix("역")
			_body.text = _timetable_text(_tt_station)
		Tab.MAP, Tab.TICKET:
			pass   # 직접 그린다
		_:
			_body.text = _log_text()


# ── 탭 내용 ────────────────────────────────────────────────

func _delay_text() -> String:
	var t := session.clock.time_sec
	var out := PackedStringArray()
	var active := 0
	for k in range(session.incident_log.size() - 1, -1, -1):
		var info: Dictionary = session.incident_log[k]
		var ongoing: bool = info["until"] > t
		if ongoing:
			active += 1
		out.append("[color=%s]%s[/color] [b]%s[/b]%s" % [RED if ongoing else DIM, GameClock.format_hhmm(info["time"]), info["name"], "" if ongoing else " (해소)"])
		out.append("  %s역 · %s · 약 %d분" % [info["station_name"], info["dir_text"], info["delay_min"]])
		if ongoing:
			out.append("  [color=%s]%s 운행 재개 예정[/color]" % [DIM, GameClock.format_hhmm(info["until"])])
		if int(info.get("cancelled", 0)) > 0:
			out.append("  [color=%s]열차 %d편 운행 중지[/color]" % [RED, info["cancelled"]])
		if out.size() > 12:
			break
	if session.incident_log.is_empty():
		out.append("[color=%s]● 현재 정상 운행 중입니다.[/color]" % GREEN)
	elif active == 0:
		out.insert(0, "[color=%s]● 지연이 해소되었습니다.[/color]" % GREEN)
	var delayed := PackedStringArray()
	var sid := session.station_id
	var dir := session.train.direction if session.train != null else session.direction
	for info in session.scheduler.upcoming(sid, dir, t, 6):
		var tr: Train = info["train"]
		var d := tr.delay_at(tr.index_of(sid))
		var held := tr.held_text(t)
		if d >= 60.0 or not held.is_empty():
			var tail := "+%d분" % int(round(d / 60.0)) if d >= 60.0 else ""
			if not held.is_empty():
				tail += " (%s역 정차 중)" % session.network.station_name(tr.station_at(tr.status_at(t)["index"]))
			delayed.append("  %s [color=%s]%s[/color]" % [tr.display_name(), RED, tail])
	if not delayed.is_empty():
		out.append("")
		out.append("[b]%s역 도착 예정 열차 지연[/b]" % session.network.station_name(sid).trim_suffix("역"))
		out.append_array(delayed.slice(0, 4))
	return "\n".join(out)


## 역 시간표: 방향별 다음 열차. 열차마다 (시발역 > 종착역)
func _timetable_text(sid: String) -> String:
	var t := session.clock.time_sec
	var net := session.network
	var out := PackedStringArray()
	for dir: int in [Train.Dir.DOWN, Train.Dir.UP]:
		if net.next_stations(sid, dir).is_empty():
			continue
		out.append("[b]%s[/b]" % net.direction_label(sid, dir))
		var list := session.scheduler.upcoming(sid, dir, t, 6 if session.passives.has("battery") else 3)   # 보조배터리
		if list.is_empty():
			out.append("  [color=%s]예정된 열차가 없습니다[/color]" % DIM)
		for info in list:
			var tr: Train = info["train"]
			var i := tr.index_of(sid)
			var kind := tr.service.kind_label()
			var kind_tag := "" if kind.is_empty() else "[color=%s]%s[/color] " % [RED if kind in ["특급", "직통"] else (GREEN_TAG if kind == "쾌속" else PURPLE), kind]
			var mine := " [color=%s]◀ 탑승 중[/color]" % RED if tr == session.train else ""
			if net.platform_count(sid) > 1:
				kind_tag = "[color=%s][%d번][/color] " % [BLUE, tr.platform_at(i)] + kind_tag
			out.append("%s %s(%s > %s) %s%s" % [GameClock.format_hhmm(tr.arr0(i)), kind_tag,
					net.station_name(tr.station_at(0)), tr.dest_label, _status(tr, i), mine])
	return "\n".join(out)


func _status(tr: Train, i: int) -> String:
	var t := session.clock.time_sec
	var held := tr.held_text(t)
	var d := tr.arr(i) - tr.arr0(i)
	if not held.is_empty():
		return "[color=%s]%s +%d[/color]" % [RED, held, maxi(1, int(round(d / 60.0)))]
	if d >= 60.0:
		return "[color=%s]%s +%d[/color]" % [RED, GameClock.format_hhmm(tr.arr(i)), int(round(d / 60.0))]
	return "[color=%s]정시[/color]" % GREEN


func _map_text(sp: ServicePattern) -> String:
	if sp == null:
		return ""
	var net := session.network
	var stops := net.service_stops(sp)
	var names := PackedStringArray()
	for sid in stops:
		var n := net.station_name(sid)
		if sid == session.destination_id:
			n = "[color=%s]%s[/color]" % [GREEN, n]
		elif sid == session.station_id:
			n = "[color=%s]%s[/color]" % ["#b07800", n]
		names.append(n)
	var passed := sp.route.size() - stops.size()
	var head := "[b]정차역 %d곳[/b]" % stops.size()
	if passed > 0:
		head += " [color=%s](통과 %d곳)[/color]" % [DIM, passed]
	var legend := "[color=%s]■[/color]완행 [color=%s]■[/color]급행 [color=%s]■[/color]지연 [color=%s]■[/color]나 [color=%s]▲[/color]목적지" % ["#e09400", PURPLE, RED, "#e0a800", GREEN]
	return "%s\n%s\n%s" % [head, " · ".join(names), legend]


func _service_name(sp: ServicePattern) -> String:
	if sp == null:
		return ""
	var net := session.network
	var a := net.station_name(sp.route[0])
	var b := net.station_name(sp.route[sp.route.size() - 1])
	var kind := sp.kind_label()
	if kind.is_empty():
		kind = "셔틀" if sp.kind == ServicePattern.Kind.SHUTTLE else "완행"
	return "%s  %s ↔ %s" % [kind, a, b]


func _log_text() -> String:
	if _log.is_empty():
		return "[color=%s]알림이 없습니다.[/color]" % DIM
	var out := PackedStringArray()
	for k in range(_log.size() - 1, maxi(-1, _log.size() - 14), -1):
		out.append(_log[k])
	return "\n".join(out)


# ── 도우미 ─────────────────────────────────────────────────

func _default_station() -> String:
	if session.train != null:
		var tr := session.train
		var j := tr.next_stop_index(tr.status_at(session.clock.time_sec)["index"])
		if j >= 0:
			return tr.station_at(j)
	return session.station_id


## 노선도 순서(왼쪽 위부터)로 역 정렬
func _station_order() -> Array:
	var net := session.network
	var ids: Array = net.stations.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var pa: Vector2 = net.map_pos.get(a, Vector2.ZERO)
		var pb: Vector2 = net.map_pos.get(b, Vector2.ZERO)
		return pa.y < pb.y or (pa.y == pb.y and pa.x < pb.x))
	return ids


func _nav_button(text: String, delta: int) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", SMALL_FONT)
	b.add_theme_font_size_override("font_size", 10)
	b.pressed.connect(cycle.bind(delta))
	return b


func _small_label(text: String, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", SMALL_FONT)
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", color)
	return l


static func _box(bg: Color, edge: Color, margin: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(1)
	sb.set_content_margin_all(margin)
	sb.anti_aliasing = false
	return sb
