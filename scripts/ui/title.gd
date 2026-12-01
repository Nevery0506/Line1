extends Control
## 타이틀: 게임 시작 / 설정 / 게임 종료. 새 버전이 있으면 업데이트 여부를 묻는다.
## 게임 시작 → 난이도·미션 선택, 설정 → 화면 크기

const MAIN_SCENE := "res://scenes/main.tscn"

@onready var missions_box: VBoxContainer = %Missions
@onready var quit_button: Button = %QuitButton
@onready var menu: VBoxContainer = %Menu
@onready var start_page: VBoxContainer = %StartPage
@onready var settings_page: VBoxContainer = %SettingsPage
@onready var version_label: Label = %VersionLabel
@onready var update_panel: PanelContainer = %UpdatePanel
@onready var update_title: Label = %UpdateTitle
@onready var update_body: Label = %UpdateBody
@onready var update_progress: ProgressBar = %UpdateProgress
@onready var update_button: Button = %UpdateButton
@onready var later_button: Button = %LaterButton


var _difficulty_buttons: Dictionary = {}
var _display_buttons: Dictionary = {}


func _process(_delta: float) -> void:
	# F11로 바꿨을 때도 버튼 표시를 맞춘다
	if _display_buttons.has(Game.display_mode) and not _display_buttons[Game.display_mode].button_pressed:
		_display_buttons[Game.display_mode].set_pressed_no_signal(true)


func _ready() -> void:
	# 난이도: 제한시간 여유(쉬움 +10분 / 보통 +5분 / 어려움 +2분), 운행 장애·빌런 빈도
	var diff_row := HBoxContainer.new()
	diff_row.alignment = BoxContainer.ALIGNMENT_CENTER
	diff_row.add_theme_constant_override("separation", 4)
	var group := ButtonGroup.new()
	for id: String in ["easy", "normal", "hard"]:
		var db := Button.new()
		db.text = GameSession.DIFFICULTY_NAMES[id]
		db.toggle_mode = true
		db.button_group = group
		db.custom_minimum_size = Vector2(70, 0)
		db.button_pressed = id == Game.difficulty
		db.pressed.connect(func() -> void:
			Game.difficulty = id
			Game._save_settings()
			_rebuild_missions())
		diff_row.add_child(db)
		_difficulty_buttons[id] = db
	missions_box.get_parent().add_child(diff_row)
	missions_box.get_parent().move_child(diff_row, missions_box.get_index())

	_rebuild_missions()

	# 화면 크기 (F11로도 전체화면 전환)
	var disp_row := HBoxContainer.new()
	disp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	disp_row.add_theme_constant_override("separation", 4)
	var cap := Label.new()
	cap.text = "화면"
	cap.add_theme_color_override("font_color", Color(0.65, 0.72, 0.8))
	disp_row.add_child(cap)
	var dgroup := ButtonGroup.new()
	for mode: String in Game.DISPLAY_MODES:
		var mb := Button.new()
		mb.text = Game.DISPLAY_MODES[mode]["name"]
		mb.toggle_mode = true
		mb.button_group = dgroup
		mb.button_pressed = mode == Game.display_mode
		mb.pressed.connect(Game.apply_display_mode.bind(mode))
		disp_row.add_child(mb)
		_display_buttons[mode] = mb
	settings_page.add_child(disp_row)
	settings_page.move_child(disp_row, 0)
	var keys_hint := Label.new()
	keys_hint.text = "F11 / Alt+Enter: 전체화면 전환"
	keys_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	keys_hint.add_theme_color_override("font_color", Color(0.65, 0.72, 0.8))
	settings_page.add_child(keys_hint)
	settings_page.move_child(keys_hint, 1)

	quit_button.pressed.connect(func() -> void: get_tree().quit())
	%StartButton.pressed.connect(_show_page.bind(start_page))
	%SettingsButton.pressed.connect(_show_page.bind(settings_page))
	%StartBack.pressed.connect(_show_page.bind(menu))
	%SettingsBack.pressed.connect(_show_page.bind(menu))
	_show_page(menu)

	version_label.text = "v%s  BETA" % Updater.current_version
	update_button.pressed.connect(_on_update_pressed)
	later_button.pressed.connect(_on_later_pressed)
	Updater.update_available.connect(_show_update)
	Updater.download_progress.connect(func(r: float) -> void: update_progress.value = r)
	Updater.update_failed.connect(_on_update_failed)
	if not Updater.latest.is_empty() and not Updater.dismissed:
		_show_update(Updater.latest)  # 미션에서 돌아왔을 때 다시 묻기
	else:
		Updater.check_for_updates()


func _show_page(page: Control) -> void:
	for p: Control in [menu, start_page, settings_page]:
		p.visible = p == page


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not menu.visible:
		_show_page(menu)
		get_viewport().set_input_as_handled()


## 쉬움·보통: 실제 1호선 미션 (급행 정차역은 매번 무작위)
## 어려움: 지어낸 역 이름의 가상 노선, 출발역·목적지 무작위
func _rebuild_missions() -> void:
	for c in missions_box.get_children():
		missions_box.remove_child(c)
		c.queue_free()
	if Game.difficulty == "hard":
		var b := Button.new()
		b.text = "가상 노선 도전   (처음 보는 노선 · 무작위 출발/도착)"
		b.tooltip_text = "역 이름도, 노선 모양도 매번 새로 만들어진다. 휴대전화 노선도로 길을 찾자."
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_start_random)
		missions_box.add_child(b)
		var hint := Label.new()
		hint.text = "급행 정차역은 매번 바뀝니다. 휴대전화(Tab) 노선도에서 확인하세요."
		hint.add_theme_color_override("font_color", Color(0.65, 0.72, 0.8))
		missions_box.add_child(hint)
		return
	for i in Game.missions.size():
		var m: Dictionary = Game.missions[i]
		var b := Button.new()
		b.text = "%s   %s → %s" % [
			m.get("title", ""),
			Game.network.station_name(m.get("start", "")),
			Game.network.station_name(m.get("destination", "")),
		]
		b.tooltip_text = m.get("description", "")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_start.bind(i))
		missions_box.add_child(b)


func _start(index: int) -> void:
	Game.start_mission(index)
	get_tree().change_scene_to_file(MAIN_SCENE)


func _start_random() -> void:
	Game.start_random_mission()
	get_tree().change_scene_to_file(MAIN_SCENE)


func _show_update(info: Dictionary) -> void:
	if Updater.dismissed:
		return
	update_title.text = "새 버전 v%s이(가) 있습니다 (현재 v%s)" % [info["version"], Updater.current_version]
	var notes: String = info.get("notes", "").strip_edges()
	update_body.text = (notes if not notes.is_empty() else "업데이트할까요?")
	if not Updater.is_installed_build():
		update_body.text += "\n\n(압축판은 다운로드 페이지가 열립니다)"
	update_progress.hide()
	update_button.disabled = false
	later_button.disabled = false
	update_panel.show()


func _on_update_pressed() -> void:
	if Updater.is_installed_build():
		update_button.disabled = true
		later_button.disabled = true
		update_progress.value = 0.0
		update_progress.show()
		update_body.text = "새 버전을 내려받는 중입니다… 설치가 끝나면 게임이 다시 실행됩니다."
	else:
		update_panel.hide()
	Updater.download_and_install()


func _on_later_pressed() -> void:
	Updater.dismiss()
	update_panel.hide()


func _on_update_failed(message: String) -> void:
	update_body.text = message
	update_progress.hide()
	update_button.disabled = false
	update_button.text = "다시 시도"
	later_button.disabled = false
