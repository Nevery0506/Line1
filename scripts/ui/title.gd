extends Control
## 타이틀: 게임 시작 / 실험 모드 / 설정 / 의견 보내기 / 게임 종료. 새 버전이 있으면 업데이트 여부를 묻는다.
## 게임 시작 → 출근 준비 화면, 설정 → 화면 크기·출근 기록 초기화

const PREP_SCENE := "res://scenes/prep.tscn"

@onready var quit_button: Button = %QuitButton
@onready var menu: VBoxContainer = %Menu
@onready var settings_page: VBoxContainer = %SettingsPage
@onready var version_label: Label = %VersionLabel
@onready var update_panel: PanelContainer = %UpdatePanel
@onready var update_title: Label = %UpdateTitle
@onready var update_body: Label = %UpdateBody
@onready var update_progress: ProgressBar = %UpdateProgress
@onready var update_button: Button = %UpdateButton
@onready var later_button: Button = %LaterButton


var _display_buttons: Dictionary = {}


func _process(_delta: float) -> void:
	# F11로 바꿨을 때도 버튼 표시를 맞춘다
	if _display_buttons.has(Game.display_mode) and not _display_buttons[Game.display_mode].button_pressed:
		_display_buttons[Game.display_mode].set_pressed_no_signal(true)


func _ready() -> void:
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
	# 진행 초기화 (두 번 눌러야 지워진다)
	var reset := Button.new()
	reset.text = "출근 기록 초기화"
	reset.pressed.connect(func() -> void:
		if reset.text == "정말 지울까요? 한 번 더 누르세요":
			Game.profile.reset()
			Game.profile.save()
			reset.text = "초기화했습니다 (출근 1일차부터)"
			reset.disabled = true
		else:
			reset.text = "정말 지울까요? 한 번 더 누르세요")
	settings_page.add_child(reset)
	settings_page.move_child(reset, 2)

	# 문의함 (베타 의견 보내기)
	var fb_panel := FeedbackPanel.new()
	add_child(fb_panel)
	var fb := Button.new()
	fb.text = "의견 보내기 (BETA)"
	fb.pressed.connect(func() -> void: fb_panel.open("화면: 타이틀"))
	menu.add_child(fb)
	menu.move_child(fb, quit_button.get_index())
	quit_button.pressed.connect(func() -> void: get_tree().quit())

	%StartButton.pressed.connect(func() -> void: get_tree().change_scene_to_file(PREP_SCENE))
	%SettingsButton.pressed.connect(_show_page.bind(settings_page))
	%LabButton.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/lab.tscn"))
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
	for p: Control in [menu, settings_page]:
		p.visible = p == page


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not menu.visible:
		_show_page(menu)
		get_viewport().set_input_as_handled()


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
