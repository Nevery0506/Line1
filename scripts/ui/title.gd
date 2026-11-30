extends Control
## 타이틀 + 미션 선택 화면. 새 버전이 있으면 업데이트 여부를 묻는다.

const MAIN_SCENE := "res://scenes/main.tscn"

@onready var missions_box: VBoxContainer = %Missions
@onready var quit_button: Button = %QuitButton
@onready var version_label: Label = %VersionLabel
@onready var update_panel: PanelContainer = %UpdatePanel
@onready var update_title: Label = %UpdateTitle
@onready var update_body: Label = %UpdateBody
@onready var update_progress: ProgressBar = %UpdateProgress
@onready var update_button: Button = %UpdateButton
@onready var later_button: Button = %LaterButton


func _ready() -> void:
	for i in Game.missions.size():
		var m: Dictionary = Game.missions[i]
		var b := Button.new()
		b.text = "%s   %s → %s  (%d분)" % [
			m.get("title", ""),
			Game.network.station_name(m.get("start", "")),
			Game.network.station_name(m.get("destination", "")),
			int(m.get("time_limit_min", 0)),
		]
		b.tooltip_text = m.get("description", "")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_start.bind(i))
		missions_box.add_child(b)
	quit_button.pressed.connect(func() -> void: get_tree().quit())

	version_label.text = "v" + Updater.current_version
	update_button.pressed.connect(_on_update_pressed)
	later_button.pressed.connect(_on_later_pressed)
	Updater.update_available.connect(_show_update)
	Updater.download_progress.connect(func(r: float) -> void: update_progress.value = r)
	Updater.update_failed.connect(_on_update_failed)
	if not Updater.latest.is_empty() and not Updater.dismissed:
		_show_update(Updater.latest)  # 미션에서 돌아왔을 때 다시 묻기
	else:
		Updater.check_for_updates()


func _start(index: int) -> void:
	Game.start_mission(index)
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
