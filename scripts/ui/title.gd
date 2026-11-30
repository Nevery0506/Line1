extends Control
## 타이틀 + 미션 선택 화면.

const MAIN_SCENE := "res://scenes/main.tscn"

@onready var missions_box: VBoxContainer = %Missions
@onready var quit_button: Button = %QuitButton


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


func _start(index: int) -> void:
	Game.start_mission(index)
	get_tree().change_scene_to_file(MAIN_SCENE)
