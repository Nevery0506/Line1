extends Control
## 플레이 화면 (시안 A: 안내판형).
##   상태줄(출발→도착 · 시계 · 남은 시간 · 멘탈)
##   열차 위치 정보(진행 방향 구간, 탑승 중에만)
##   장면(승강장/차내) + 하단 LED 안내방송 + 좌상단 알림
##   LED 콘솔: 전광판 또는 다음 정차역 │ 행동 버튼(단축키)
## 조작: E/R 탑승·하차, Q 건너편, Space 배속, Tab 휴대전화(1~4 탭, ←/→ 역·노선), 1~9 이벤트 선택

const TITLE_SCENE := "res://scenes/title.tscn"
const TOAST_SEC := 3.0

@onready var route_label: Label = %RouteLabel
@onready var clock_label: Label = %ClockLabel
@onready var time_left_label: Label = %TimeLeftLabel
@onready var mental_bar: ProgressBar = %MentalBar
@onready var line_map: LineMap = %LineMap
@onready var platform_view: PlatformView = %PlatformView
@onready var train_view: TrainView = %TrainView
@onready var ticker: LedTicker = %Ticker
@onready var toast: PanelContainer = %Toast
@onready var toast_label: Label = %ToastLabel
@onready var board: LedBoard = %Board
@onready var next_stops: PanelContainer = %NextStops
@onready var next_head: Label = %NextHead
@onready var next_list: Label = %NextList
@onready var next_hint: Label = %NextHint
@onready var actions: GridContainer = %Actions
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
var phone: Phone
var _toast_left := 0.0
var _keys: Dictionary = {}          ## Key -> Callable (현재 행동 버튼의 단축키)
var _alight_button: Button
var _phone_button: Button
var _fast_button: Button


func _ready() -> void:
	if Game.session == null:
		Game.start_mission(0)  # main.tscn을 단독 실행(F6)했을 때
	session = Game.session

	platform_view.session = session
	train_view.session = session
	board.session = session
	line_map.session = session

	phone = Phone.new()
	phone.session = session
	phone.visible = false
	phone.anchor_left = 1.0
	phone.anchor_right = 1.0
	phone.anchor_bottom = 1.0
	phone.offset_left = -182.0
	phone.offset_right = -6.0
	phone.offset_top = 22.0
	phone.offset_bottom = -70.0   # 아래 LED 콘솔(행동 버튼)은 가리지 않는다
	add_child(phone)
	move_child(phone, event_panel.get_index())   # 이벤트·결과 창보다 아래

	session.announcement.connect(_on_announcement)
	session.notice.connect(_add_log)
	session.phone_alert.connect(_on_phone_alert)
	# 버튼 콜백 도중에 그 버튼을 지우지 않도록 지연 호출
	session.state_changed.connect(_rebuild_actions, CONNECT_DEFERRED)
	session.event_started.connect(_on_event_started)
	session.event_finished.connect(_on_event_finished)
	session.mission_finished.connect(_on_mission_finished)
	retry_button.pressed.connect(_on_retry)
	back_button.pressed.connect(_on_back)

	var net := session.network
	route_label.text = "① %s → %s" % [net.station_name(session.mission.get("start", "")), net.station_name(session.destination_id)]
	ticker.show_text.call_deferred("[%s] %s" % [session.mission.get("title", ""), session.mission.get("description", "")], LedStyle.GREEN)
	_add_log("[%s] %s까지 %d분 안에 도착하라." % [GameSession.DIFFICULTY_NAMES[session.difficulty], net.station_call(session.destination_id), session.time_limit_min])
	_rebuild_actions()


func _process(delta: float) -> void:
	clock_label.text = GameClock.format_hhmm(session.clock.time_sec)
	var left := session.time_left()
	time_left_label.text = "남은 %s" % GameClock.format_duration(left)
	time_left_label.modulate = Color(1, 1, 1, 0.4 + 0.6 * float(int(left) % 2)) if left < 300.0 else Color.WHITE
	mental_bar.value = session.mental

	var on_train := session.player_state == GameSession.PlayerState.ON_TRAIN
	platform_view.visible = not on_train
	train_view.visible = on_train
	line_map.visible = on_train   # 열차 위치 안내는 탑승한 뒤에만 보인다
	board.visible = not on_train
	next_stops.visible = on_train
	if on_train:
		_update_next_stops()
	if _alight_button != null:
		_alight_button.disabled = not session.can_alight()
	if _fast_button != null:
		_fast_button.set_pressed_no_signal(session.clock.fast)
	if _phone_button != null:
		_phone_button.text = "[Tab] 휴대전화" if phone.unread == 0 else "[Tab] 휴대전화 (%d)" % phone.unread

	if _toast_left > 0.0:
		_toast_left -= delta
		toast.modulate.a = clampf(_toast_left / 0.5, 0.0, 1.0)
		if _toast_left <= 0.0:
			toast.hide()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_TAB:
		_toggle_phone()
	elif session.has_active_event():
		if key >= KEY_1 and key <= KEY_9:
			session.choose_option(key - KEY_1)
	elif phone.visible and key >= KEY_1 and key <= KEY_4:
		phone.set_tab(key - KEY_1)
	elif phone.visible and (key == KEY_LEFT or key == KEY_RIGHT):
		phone.cycle(-1 if key == KEY_LEFT else 1)
	elif _keys.has(key) and not session.is_finished():
		(_keys[key] as Callable).call()
	else:
		return
	get_viewport().set_input_as_handled()


# ── 행동 버튼 ──────────────────────────────────────────────

func _rebuild_actions() -> void:
	for c in actions.get_children():
		actions.remove_child(c)
		c.queue_free()
	_keys.clear()
	_alight_button = null
	_fast_button = null
	_phone_button = null
	if session.is_finished():
		return

	var net := session.network
	match session.player_state:
		GameSession.PlayerState.ON_PLATFORM:
			var trains := session.boardable_trains()
			var board_keys: Array[Key] = [KEY_E, KEY_R]
			for k in mini(trains.size(), board_keys.size()):
				var tr := trains[k]
				_add_action(board_keys[k], "탑승 " + tr.display_name(), session.board.bind(tr))
			if trains.is_empty():
				_add_action(KEY_E, "탑승", Callable()).disabled = true
			var other := Train.Dir.UP if session.direction == Train.Dir.DOWN else Train.Dir.DOWN
			_add_action(KEY_Q, "건너편: " + net.direction_label(session.station_id, other).trim_suffix(" 방면"), session.switch_platform)
		GameSession.PlayerState.ON_TRAIN:
			_alight_button = _add_action(KEY_E, "하차", session.alight)

	_fast_button = _add_action(KEY_SPACE, "배속", func() -> void: session.clock.fast = not session.clock.fast)
	_fast_button.toggle_mode = true
	_phone_button = _add_action(KEY_TAB, "휴대전화", _toggle_phone)


func _add_action(key: Key, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = "[%s] %s" % [OS.get_keycode_string(key), text]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.custom_minimum_size = Vector2(148, 18)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	if action.is_valid():
		b.pressed.connect(action)
		if key != KEY_TAB:
			_keys[key] = action
	actions.add_child(b)
	return b


## 차내 LED: 이번 역 / 다음 정차역들 / 종착역
func _update_next_stops() -> void:
	var tr := session.train
	var net := session.network
	var t := session.clock.time_sec
	var st := tr.status_at(t)
	var idx: int = st["index"]
	if st["phase"] == Train.Phase.DWELLING:
		next_head.text = "%s · %s 정차 중" % [tr.display_name(), net.station_name(tr.station_at(idx))]
		idx += 1
	else:
		var j := tr.next_stop_index(idx)
		next_head.text = "%s · 이번 역은 %s" % [tr.display_name(), net.station_name(tr.station_at(j)) if j >= 0 else "-"]
	var parts := PackedStringArray()
	var i := tr.next_stop_index(idx)
	while i >= 0 and parts.size() < 4:
		parts.append("%s %d분" % [net.station_name(tr.station_at(i)), int(ceil(maxf(0.0, tr.arr(i) - t) / 60.0))])
		i = tr.next_stop_index(i + 1)
	next_list.text = " → ".join(parts)

	# 목적지에 가는지/서는지는 알려주지 않는다 (플레이어가 행선지와 정차역을 보고 판단)
	next_hint.text = "이 열차의 종착역은 %s입니다" % net.station_name(tr.station_at(tr.last_index()))


# ── 신호 처리 ──────────────────────────────────────────────

func _on_announcement(text: String) -> void:
	ticker.show_text(text)


func _toggle_phone() -> void:
	phone.visible = not phone.visible
	if phone.visible:
		phone.on_open()


## 휴대전화 푸시 알림: 알림 탭에 쌓이고, 잠깐 토스트로도 보여 준다
func _on_phone_alert(text: String) -> void:
	phone.add_log("%s  %s" % [GameClock.format_hhmm(session.clock.time_sec), text], true)
	_show_toast("[휴대전화] " + text)


func _add_log(text: String) -> void:
	phone.add_log("%s  %s" % [GameClock.format_hhmm(session.clock.time_sec), text])
	_show_toast(text)


## 알림은 장면 아래쪽(안내방송 띠 바로 위)에 띄워 역명판을 가리지 않는다
func _show_toast(text: String) -> void:
	toast_label.text = text
	var stage := toast.get_parent() as Control
	var font := toast_label.get_theme_font("font")
	var fsize := toast_label.get_theme_font_size("font_size")
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x + 16.0
	toast.size = Vector2(minf(w, stage.size.x - 12.0), 18.0)
	toast.position = Vector2(6.0, stage.size.y - 14.0 - 22.0)
	toast.modulate.a = 1.0
	toast.show()
	_toast_left = TOAST_SEC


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
		b.focus_mode = Control.FOCUS_NONE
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
