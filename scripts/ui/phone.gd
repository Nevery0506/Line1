class_name Phone
extends PanelContainer
## 플레이어의 휴대전화 (Tab으로 열고 닫기, 1~3으로 탭 전환).
##  1. 지연 안내: 운행 장애 목록과 내 방향 열차들의 지연
##  2. 시간표: 승강장이면 이 역의 다음 열차(예정 → 예상), 열차 안이면 이 열차의 남은 정차역 시각
##  3. 알림: 지금까지 받은 알림

enum Tab { DELAY, TIMETABLE, LOG }

const SMALL_FONT := preload("res://assets/fonts/Galmuri9.ttf")
const MAX_LOG := 80
const INK := "#1b1f27"
const DIM := "#6b7280"
const RED := "#d7263d"
const BLUE := "#0052a4"
const GREEN := "#16a34a"

var session: GameSession
var tab: int = Tab.DELAY
var _log: PackedStringArray = PackedStringArray()
var _clock_label: Label
var _tab_buttons: Array[Button] = []
var _body: RichTextLabel
var _refresh_left := 0.0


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
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.add_child(sp)
	status.add_child(_small_label("LTE ▮▮▮ 82%", Color(INK)))
	v.add_child(status)

	var title := Label.new()
	title.text = "① 지하철 알림이"
	title.add_theme_color_override("font_color", Color(BLUE))
	v.add_child(title)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 2)
	for k in 3:
		var b := Button.new()
		b.text = ["1 지연", "2 시간표", "3 알림"][k]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", SMALL_FONT)
		b.add_theme_font_size_override("font_size", 10)
		b.pressed.connect(set_tab.bind(k))
		tabs.add_child(b)
		_tab_buttons.append(b)
	v.add_child(tabs)

	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.scroll_active = false
	_body.fit_content = false
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_font_override("normal_font", SMALL_FONT)
	_body.add_theme_font_override("bold_font", SMALL_FONT)
	_body.add_theme_font_size_override("normal_font_size", 10)
	_body.add_theme_font_size_override("bold_font_size", 10)
	_body.add_theme_color_override("default_color", Color(INK))
	v.add_child(_body)

	v.add_child(_small_label("[Tab] 닫기  [1~3] 탭", Color(DIM)))
	set_tab(tab)


func _process(delta: float) -> void:
	if not visible or session == null:
		return
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = 0.5
		refresh()


func add_log(line: String) -> void:
	_log.append(line)
	while _log.size() > MAX_LOG:
		_log.remove_at(0)


func set_tab(k: int) -> void:
	tab = clampi(k, 0, 2)
	for i in _tab_buttons.size():
		_tab_buttons[i].set_pressed_no_signal(i == tab)
	refresh()


func refresh() -> void:
	if session == null or _body == null:
		return
	_clock_label.text = GameClock.format_hhmm(session.clock.time_sec)
	match tab:
		Tab.DELAY:
			_body.text = _delay_text()
		Tab.TIMETABLE:
			_body.text = _timetable_text()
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
	# 내 방향 열차들의 지연
	var delayed := PackedStringArray()
	var sid := session.station_id
	var dir := session.train.direction if session.train != null else session.direction
	for info in session.scheduler.upcoming(sid, dir, t, 6):
		var tr: Train = info["train"]
		var d := tr.delay_at(tr.index_of(sid))
		if d >= 60.0:
			delayed.append("  %s [color=%s]+%d분[/color]" % [tr.display_name(), RED, int(round(d / 60.0))])
	if not delayed.is_empty():
		out.append("")
		out.append("[b]%s역 도착 예정 열차 지연[/b]" % session.network.station_name(sid))
		out.append_array(delayed.slice(0, 4))
	return "\n".join(out)


func _timetable_text() -> String:
	var t := session.clock.time_sec
	var net := session.network
	var out := PackedStringArray()
	if session.train != null:
		var tr := session.train
		out.append("[b]%s[/b] 시간표" % tr.display_name())
		out.append("[color=%s]역       예정   예상[/color]" % DIM)
		var st := tr.status_at(t)
		var i := tr.next_stop_index(st["index"])
		var n := 0
		while i >= 0 and n < 9:
			out.append(_row(net.station_name(tr.station_at(i)), tr.arr0(i), tr.arr(i)))
			i = tr.next_stop_index(i + 1)
			n += 1
		return "\n".join(out)
	var sid := session.station_id
	for dir: int in [session.direction, Train.Dir.UP if session.direction == Train.Dir.DOWN else Train.Dir.DOWN]:
		out.append("[b]%s · %s[/b]" % [net.station_name(sid), net.direction_label(sid, dir)])
		var list := session.scheduler.upcoming(sid, dir, t, 5 if dir == session.direction else 3)
		if list.is_empty():
			out.append("  [color=%s]예정된 열차가 없습니다[/color]" % DIM)
		for info in list:
			var tr: Train = info["train"]
			var i := tr.index_of(sid)
			out.append(_row(tr.display_name(), tr.arr0(i), tr.arr(i)))
		out.append("")
	return "\n".join(out)


func _row(name: String, planned: float, expected: float) -> String:
	var d := expected - planned
	var tail := "[color=%s]정시[/color]" % GREEN
	if d >= 60.0:
		tail = "[color=%s]%s +%d[/color]" % [RED, GameClock.format_hhmm(expected), int(round(d / 60.0))]
	return "%s  %s %s" % [name, GameClock.format_hhmm(planned), tail]


func _log_text() -> String:
	if _log.is_empty():
		return "[color=%s]알림이 없습니다.[/color]" % DIM
	var out := PackedStringArray()
	for k in range(_log.size() - 1, maxi(-1, _log.size() - 14), -1):
		out.append(_log[k])
	return "\n".join(out)


# ── 도우미 ─────────────────────────────────────────────────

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
