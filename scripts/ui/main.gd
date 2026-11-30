extends Control
## 플레이 화면. GameSession 상태를 그려 주고 플레이어 입력을 전달한다.

const TITLE_SCENE := "res://scenes/title.tscn"
const MAX_LOG_LINES := 3

@onready var clock_label: Label = %ClockLabel
@onready var time_left_label: Label = %TimeLeftLabel
@onready var dest_label: Label = %DestLabel
@onready var mental_bar: ProgressBar = %MentalBar
@onready var platform_view: PlatformView = %PlatformView
@onready var train_view: TrainView = %TrainView
@onready var ticker: LedTicker = %Ticker
@onready var board: LedBoard = %Board
@onready var line_map: LineMap = %LineMap
@onready var stop_list: Label = %StopList
@onready var log_label: Label = %LogLabel
@onready var actions: VBoxContainer = %Actions
@onready var event_panel: PanelContainer = %EventPanel
@onready var event_title: Label = %EventTitle
@onready var event_body: Label = %EventBody
@onready var event_choices: VBoxContainer = %EventChoices
@onready var result_panel: PanelContainer = %ResultPanel
@onready var result_title: Label = %ResultTitle
@onready var result_body: Label = %ResultBody
@onready var retry_button: Button = %RetryButton
@onready var back_button: Button = %BackButton

var session: GameSession
var _log: PackedStringArray = PackedStringArray()
var _alight_button: Button
var _fast_button: Button


func _ready() -> void:
	if Game.session == null:
		Game.start_mission(0)  # main.tscn을 단독 실행(F6)했을 때
	session = Game.session

	platform_view.session = session
	train_view.session = session
	board.session = session
	line_map.session = session

	session.announcement.connect(_on_announcement)
	session.notice.connect(_add_log)
	# 버튼 콜백 도중에 그 버튼을 지우지 않도록 지연 호출
	session.state_changed.connect(_rebuild_actions, CONNECT_DEFERRED)
	session.event_started.connect(_on_event_started)
	session.event_finished.connect(_on_event_finished)
	session.mission_finished.connect(_on_mission_finished)
	retry_button.pressed.connect(_on_retry)
	back_button.pressed.connect(_on_back)

	var net := session.network
	dest_label.text = "%s → %s" % [net.station_name(session.mission.get("start", "")), net.station_name(session.destination_id)]
	ticker.show_text("[%s] %s" % [session.mission.get("title", ""), session.mission.get("description", "")], LedStyle.GREEN)
	_add_log("%s까지 %d분 안에 도착하라." % [net.station_call(session.destination_id), int(session.mission.get("time_limit_min", 0))])
	event_panel.hide()
	result_panel.hide()
	_rebuild_actions()


func _process(_delta: float) -> void:
	clock_label.text = GameClock.format_hhmm(session.clock.time_sec)
	var left := session.time_left()
	time_left_label.text = "남은시간 %s" % GameClock.format_duration(left)
	time_left_label.modulate = Color(1, 0.35, 0.3) if left < 300.0 else Color.WHITE
	mental_bar.value = session.mental

	var on_train := session.player_state == GameSession.PlayerState.ON_TRAIN
	platform_view.visible = not on_train
	train_view.visible = on_train
	board.visible = not on_train
	stop_list.visible = on_train
	if on_train:
		stop_list.text = _stop_list_text()
	if _alight_button != null:
		_alight_button.disabled = not session.can_alight()
	if _fast_button != null:
		_fast_button.set_pressed_no_signal(session.clock.fast)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if session.has_active_event() and key >= KEY_1 and key <= KEY_9:
			session.choose_option(key - KEY_1)
			get_viewport().set_input_as_handled()
		elif key == KEY_SPACE and not session.is_finished():
			session.clock.fast = not session.clock.fast
			get_viewport().set_input_as_handled()


# ── 행동 버튼 ──────────────────────────────────────────────

func _rebuild_actions() -> void:
	for c in actions.get_children():
		actions.remove_child(c)
		c.queue_free()
	_alight_button = null
	_fast_button = null
	if session.is_finished():
		return

	var net := session.network
	match session.player_state:
		GameSession.PlayerState.ON_PLATFORM:
			var trains := session.boardable_trains()
			for tr in trains:
				_add_button("탑승 ▶ %s" % tr.display_name(), session.board.bind(tr))
			if trains.is_empty():
				_add_button("열차를 기다리는 중…", Callable()).disabled = true
			var other := Train.Dir.UP if session.direction == Train.Dir.DOWN else Train.Dir.DOWN
			_add_button("↔ 건너편: %s" % net.direction_label(session.station_id, other), session.switch_platform)
		GameSession.PlayerState.ON_TRAIN:
			_alight_button = _add_button("하차", session.alight)

	_fast_button = _add_button("▶▶ 빨리 감기 [Space]", Callable())
	_fast_button.toggle_mode = true
	_fast_button.toggled.connect(func(on: bool) -> void: session.clock.fast = on)


func _add_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if action.is_valid():
		b.pressed.connect(action)
	actions.add_child(b)
	return b


func _stop_list_text() -> String:
	var tr := session.train
	var net := session.network
	var t := session.clock.time_sec
	var st := tr.status_at(t)
	var idx: int = st["index"]
	var head := "%s | " % tr.display_name()
	if st["phase"] == Train.Phase.DWELLING:
		head += "%s 정차 중" % net.station_name(tr.station_at(idx))
		idx += 1
	else:
		head += "운행 중"
	var parts := PackedStringArray()
	var i := tr.next_stop_index(idx)
	while i >= 0 and parts.size() < 5:
		parts.append("%s %d분" % [net.station_name(tr.station_at(i)), int(ceil(maxf(0.0, tr.arr(i) - t) / 60.0))])
		i = tr.next_stop_index(i + 1)
	return head + "\n다음 정차: " + " → ".join(parts)


# ── 신호 처리 ──────────────────────────────────────────────

func _on_announcement(text: String) -> void:
	ticker.show_text(text)


func _add_log(text: String) -> void:
	_log.append(text)
	while _log.size() > MAX_LOG_LINES:
		_log.remove_at(0)
	log_label.text = "\n".join(_log)


func _on_event_started(ev: Dictionary) -> void:
	event_title.text = ev.get("name", "")
	event_body.text = ev.get("text", "")
	for c in event_choices.get_children():
		event_choices.remove_child(c)
		c.queue_free()
	var choices: Array = ev.get("choices", [])
	for i in choices.size():
		var b := Button.new()
		b.text = "%d. %s" % [i + 1, choices[i].get("label", "")]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(session.choose_option.bind(i))
		event_choices.add_child(b)
	event_panel.show()


func _on_event_finished(result_text: String) -> void:
	event_panel.hide()
	if not result_text.is_empty():
		_add_log(result_text)


func _on_mission_finished(success: bool, reason: String) -> void:
	event_panel.hide()
	_rebuild_actions.call_deferred()
	result_title.text = "미션 성공!" if success else "미션 실패"
	result_title.modulate = LedStyle.GREEN if success else LedStyle.RED
	result_body.text = reason
	result_panel.show()


func _on_retry() -> void:
	Game.restart_mission()
	get_tree().reload_current_scene()


func _on_back() -> void:
	Game.end_session()
	get_tree().change_scene_to_file(TITLE_SCENE)
