extends Control
## 실험 모드 (테스트용): 출발역·방향·목적지·출발 시각·난이도를 직접 골라서 바로 출발.
## 하드코어: 처음 보는 가상 노선 + 무작위 출발/도착 + 어려움 (별도 버튼).
## 결과는 출근 경력(코인·승진)에 반영되지 않는다.

const MAIN_SCENE := "res://scenes/main.tscn"
const TITLE_SCENE := "res://scenes/title.tscn"
const DIM := Color(0.6, 0.66, 0.74)
var LINES: Array[String] = ["1", "2", "3", "4", "5", "6", "7", "8", "9"]   ## 실제 노선망의 호선 (화면을 만들 때 노선망에서 다시 읽는다)
const TIMES := ["06:30", "07:00", "07:30", "08:00", "08:30", "09:00", "09:30", "17:30", "18:00", "18:30", "19:00", "19:30", "20:00"]

static var _last: Dictionary = {}   ## 마지막으로 고른 값 (실험 모드로 돌아오면 그대로)

var net: RailNetwork
var _start_line: OptionButton
var _start: OptionButton
var _dir: OptionButton
var _dest_line: OptionButton
var _dest: OptionButton
var _time: OptionButton
var _diff: Dictionary = {}
var _difficulty := "normal"
var _info: Label
var _boss_pick: OptionButton
var _rank_pick: OptionButton
const AMBER_C := Color("ffb000")


func _ready() -> void:
	net = Game.network
	LINES = net.lines()
	var bg := ColorRect.new()
	bg.color = Color("101318")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var box := VBoxContainer.new()
	box.position = Vector2(150, 14)
	box.size = Vector2(340, 330)
	box.add_theme_constant_override("separation", 3)
	add_child(box)
	var title := Label.new()
	title.text = "실험 모드"
	title.add_theme_color_override("font_color", LedStyle.AMBER)
	title.add_theme_font_size_override("font_size", 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := Label.new()
	sub.text = "출발·도착·난이도를 직접 골라 시험해 본다 (코인·승진에는 반영되지 않음)"
	sub.add_theme_color_override("font_color", DIM)
	sub.add_theme_font_size_override("font_size", 10)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	# 출발
	_start_line = _line_picker()
	_start = OptionButton.new()
	_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start.fit_to_longest_item = false
	_row(box, "출발역", [_start_line, _start])
	_dir = OptionButton.new()
	_dir.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row(box, "방향", [_dir])
	# 도착
	_dest_line = _line_picker()
	_dest = OptionButton.new()
	_dest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dest.fit_to_longest_item = false
	_row(box, "목적지", [_dest_line, _dest])
	# 시각
	_time = OptionButton.new()
	for t in TIMES:
		_time.add_item(t)
	_time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row(box, "출발 시각", [_time])
	# 난이도
	var drow: Array[Control] = []
	var group := ButtonGroup.new()
	for id: String in ["easy", "normal", "hard"]:
		var b := Button.new()
		b.text = GameSession.DIFFICULTY_NAMES[id]
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			_difficulty = id
			_update_info())
		_diff[id] = b
		drow.append(b)
	_row(box, "난이도", drow)

	_info = Label.new()
	_info.add_theme_color_override("font_color", Color("9fd3ff"))
	_info.add_theme_font_size_override("font_size", 10)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(340, 26)
	box.add_child(_info)

	var go := Button.new()
	go.text = "이 조건으로 출발"
	go.custom_minimum_size = Vector2(0, 26)
	go.add_theme_color_override("font_color", LedStyle.GREEN)
	go.pressed.connect(_go)
	box.add_child(go)
	var hard := Button.new()
	hard.text = "하드코어 — 처음 보는 가상 노선 · 무작위 출발/도착 · 어려움"
	hard.custom_minimum_size = Vector2(0, 22)
	hard.add_theme_color_override("font_color", Color("ff6b6b"))
	hard.pressed.connect(_go_hardcore)
	box.add_child(hard)
	# 진상 대전: 보스·직급을 골라 바로 붙기
	_boss_pick = OptionButton.new()
	for b: Dictionary in Game.boss_data.get("bosses", []):
		_boss_pick.add_item("%d. %s" % [int(b["no"]), b["name"]])
		_boss_pick.set_item_metadata(_boss_pick.item_count - 1, b["id"])
	_boss_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boss_pick.fit_to_longest_item = false
	_rank_pick = OptionButton.new()
	for k in Profile.RANKS.size():
		_rank_pick.add_item(Profile.RANKS[k])
	_rank_pick.select(clampi(Game.lab_rank, 0, Profile.RANKS.size() - 1))
	var fight := Button.new()
	fight.text = "대전!"
	fight.add_theme_color_override("font_color", AMBER_C)
	fight.pressed.connect(_go_boss)
	_row(box, "진상 대전", [_boss_pick, _rank_pick, fight])
	var back := Button.new()
	back.text = "뒤로"
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(TITLE_SCENE))
	box.add_child(back)

	_start_line.item_selected.connect(func(_i: int) -> void:
		_fill_stations(_start, _start_line)
		_fill_dirs())
	_start.item_selected.connect(func(_i: int) -> void: _fill_dirs())
	_dest_line.item_selected.connect(func(_i: int) -> void:
		_fill_stations(_dest, _dest_line)
		_update_info())
	_dest.item_selected.connect(func(_i: int) -> void: _update_info())
	_dir.item_selected.connect(func(_i: int) -> void: _update_info())
	_time.item_selected.connect(func(_i: int) -> void: _update_info())
	_restore()


func _row(box: VBoxContainer, label: String, controls: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(62, 0)
	l.add_theme_color_override("font_color", DIM)
	row.add_child(l)
	for c: Control in controls:
		row.add_child(c)
	box.add_child(row)


func _line_picker() -> OptionButton:
	var o := OptionButton.new()
	for ln: String in LINES:
		o.add_item("%s %s호선" % [RailNetwork.LINE_BADGE[ln], ln])
	o.custom_minimum_size = Vector2(80, 0)
	return o


## 그 호선의 역을 노선 순서대로
func _stations_of(line: String) -> Array[String]:
	var out: Array[String] = []
	for sid: String in net.stations:
		if net.line_of(sid) == line:
			out.append(sid)
	return out


func _fill_stations(target: OptionButton, line_pick: OptionButton) -> void:
	target.clear()
	for sid in _stations_of(LINES[line_pick.selected]):
		target.add_item(net.station_name(sid))
		target.set_item_metadata(target.item_count - 1, sid)


func _fill_dirs() -> void:
	_dir.clear()
	var sid := _picked(_start)
	for d: int in [Train.Dir.DOWN, Train.Dir.UP]:
		if net.next_stations(sid, d).is_empty():
			continue
		_dir.add_item(net.direction_label(sid, d))
		_dir.set_item_metadata(_dir.item_count - 1, d)
	_update_info()


func _picked(o: OptionButton) -> String:
	if o.selected < 0:
		return ""
	return str(o.get_item_metadata(o.selected))


func _update_info() -> void:
	var a := _picked(_start)
	var b := _picked(_dest)
	if a.is_empty() or b.is_empty():
		_info.text = ""
		return
	if a == b or net.station_name(a) == net.station_name(b):
		_info.text = "출발역과 목적지가 같다. 다른 역을 골라 주세요."
		return
	var path := net.find_path(a, b, true)
	var lines := {}
	for sid in path:
		lines[net.line_of(sid)] = true
	_info.text = "%s %s → %s %s · 약 %d개 역 · 거치는 호선 %s\n제한시간은 출발할 때 그날 시간표의 가장 빠른 길 + 난이도별 여유로 정해진다." % [
		net.line_badge(a), net.station_name(a), net.line_badge(b), net.station_name(b), maxi(0, path.size() - 1),
		" ".join(PackedStringArray(lines.keys().map(func(l: String) -> String: return RailNetwork.LINE_BADGE[l])))]


func _select_meta(o: OptionButton, value: Variant) -> void:
	for k in o.item_count:
		if o.get_item_metadata(k) == value:
			o.select(k)
			return


func _restore() -> void:
	var start: String = _last.get("start", "yeongdeungpo")
	var dest: String = _last.get("dest", "l2_gangnam")
	_start_line.select(maxi(0, LINES.find(net.line_of(start))))
	_fill_stations(_start, _start_line)
	_select_meta(_start, start)
	_fill_dirs()
	_select_meta(_dir, int(_last.get("dir", Train.Dir.DOWN)))
	_dest_line.select(maxi(0, LINES.find(net.line_of(dest))))
	_fill_stations(_dest, _dest_line)
	_select_meta(_dest, dest)
	_time.select(maxi(0, TIMES.find(str(_last.get("time", "08:00")))))
	_difficulty = str(_last.get("difficulty", "normal"))
	(_diff[_difficulty] as Button).button_pressed = true
	_update_info()


func _go() -> void:
	var a := _picked(_start)
	var b := _picked(_dest)
	if a.is_empty() or b.is_empty() or a == b or net.station_name(a) == net.station_name(b) or _dir.selected < 0:
		return
	var dir: int = _dir.get_item_metadata(_dir.selected)
	var t: String = TIMES[_time.selected]
	_last = { "start": a, "dest": b, "dir": dir, "time": t, "difficulty": _difficulty }
	await _loading()
	Game.start_custom(a, dir, b, t, _difficulty)
	get_tree().change_scene_to_file(MAIN_SCENE)


func _go_boss() -> void:
	if _boss_pick.selected < 0:
		return
	await _loading()
	Game.start_lab_boss(str(_boss_pick.get_item_metadata(_boss_pick.selected)), _rank_pick.selected)
	get_tree().change_scene_to_file(MAIN_SCENE)


func _go_hardcore() -> void:
	await _loading()
	Game.start_hardcore()
	get_tree().change_scene_to_file(MAIN_SCENE)


## 시간표를 만드는 1~3초 동안 안내를 띄운다
func _loading() -> void:
	var cover := ColorRect.new()
	cover.color = Color(0, 0, 0, 0.85)
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	var l := Label.new()
	l.text = "시간표 만드는 중…"
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cover.add_child(l)
	add_child(cover)
	await get_tree().process_frame
	await get_tree().process_frame
