extends Control
## 플레이 화면 (시안 A: 안내판형).
##   상태줄(출발→도착 · 시계 · 남은 시간 · 멘탈)
##   열차 위치 정보(진행 방향 구간, 탑승 중에만)
##   장면(승강장/차내) + 하단 LED 안내방송 + 좌상단 알림
##   LED 콘솔: 전광판 또는 다음 정차역 │ 행동 버튼(단축키)
## 조작: E/R 탑승·하차, Q 건너편, Space 배속, Tab 휴대전화(1~4 탭, ←/→ 역·노선), 1~9 이벤트 선택
## 차내: ←/→(A/D)로 이동, 빈자리 앞에 가면 앉는다, 앉아 있을 때 R 일어서기
## 미니게임: 낑겨타기 E 연타, 졸음 이겨내기 W/A/S/D. 잠들면 화면이 검게 가려지고 깰 때로 건너뛴다.

const TITLE_SCENE := "res://scenes/title.tscn"
const PREP_SCENE := "res://scenes/prep.tscn"
const ITEM_KEYS: Array[Key] = [KEY_Z, KEY_X, KEY_C]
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
var _mini: PanelContainer       ## 미니게임 안내 창
var _mini_title: Label
var _mini_bar: ProgressBar
var _mini_bar2: ProgressBar
var _mini_hint: Label
var _drowse_shade: ColorRect    ## 졸음이 오면 화면이 어두워진다
var _drowse_bar: ProgressBar
var _pose_label: Label
var _toast_left := 0.0
var _keys: Dictionary = {}          ## Key -> Callable (현재 행동 버튼의 단축키)
var _alight_button: Button
var _phone_button: Button
var _fast_button: Button
var _career_result := false
var boss_view: BossBattleView
var _pause: Control              ## Esc 일시정지 메뉴
var _pause_box: VBoxContainer
var _pause_help: Label
var _confirm := ""               ## 한 번 더 눌러야 하는 버튼 ("quit", "giveup")
var transfer_view: TransferView
var _prev_state := -1
var _board_hold := 0.0          ## 탑승 직후 승강장 화면에서 문으로 들어가는 모습을 보여 주는 시간(실제 초)
const BOARD_HOLD_SEC := 0.9
var _transfer_choices: Array[Dictionary] = []   ## 환승 고르는 중이면 선택지
var _item_bar: HBoxContainer   ## 챙겨 온 아이템 (Z/X/C)
var _sleep_cover: ColorRect     ## 잠든 동안 화면 전체를 가린다
var _sleep_label: Label
var _sleep_left := 0.0          ## 실제 초
const SLEEP_HOLD_SEC := 2.2
const SLEEP_FADE_SEC := 1.0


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

	transfer_view = TransferView.new()
	transfer_view.session = session
	transfer_view.visible = false
	transfer_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	transfer_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	platform_view.get_parent().add_child(transfer_view)
	platform_view.get_parent().move_child(transfer_view, platform_view.get_index() + 1)
	_build_comfort_ui()
	_build_item_bar()
	boss_view = BossBattleView.new()
	boss_view.visible = false
	boss_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(boss_view)
	move_child(boss_view, result_panel.get_index())
	boss_view.closed.connect(_on_boss_closed)
	session.boss_started.connect(_on_boss_started)
	_build_pause()
	if not Game.pending_boss.is_empty():
		session.start_boss.call_deferred(Game.pending_boss)
		Game.pending_boss = ""
	session.item_used.connect(func(_id: String) -> void: _refresh_item_bar())
	session.announcement.connect(_on_announcement)
	session.notice.connect(_add_log)
	session.phone_alert.connect(_on_phone_alert)
	# 버튼 콜백 도중에 그 버튼을 지우지 않도록 지연 호출
	session.state_changed.connect(_rebuild_actions, CONNECT_DEFERRED)
	session.event_started.connect(_on_event_started)
	session.event_finished.connect(_on_event_finished)
	session.mission_finished.connect(_on_mission_finished)
	session.fell_asleep.connect(_on_fell_asleep)
	retry_button.pressed.connect(_on_retry)
	back_button.pressed.connect(_on_back)

	var net := session.network
	var start_id: String = session.mission.get("start", "")
	route_label.text = "%s %s → %s %s" % [net.line_badge(start_id), net.station_name(start_id), net.line_badge(session.destination_id), net.station_name(session.destination_id)]
	ticker.show_text.call_deferred("[%s] %s" % [session.mission.get("title", ""), session.mission.get("description", "")], LedStyle.GREEN)
	_add_log("[%s] %s까지 %d분 안에 도착하라." % [GameSession.DIFFICULTY_NAMES[session.difficulty], net.station_call(session.destination_id), session.time_limit_min])
	_rebuild_actions()


func _process(delta: float) -> void:
	clock_label.text = GameClock.format_hhmm(session.clock.time_sec)
	var left := session.time_left()
	time_left_label.text = "남은 %s" % GameClock.format_duration(left)
	time_left_label.modulate = Color(1, 1, 1, 0.4 + 0.6 * float(int(left) % 2)) if left < 300.0 else Color.WHITE
	mental_bar.value = session.mental

	var st := session.player_state
	if _prev_state == GameSession.PlayerState.ON_PLATFORM and st == GameSession.PlayerState.ON_TRAIN:
		_board_hold = BOARD_HOLD_SEC
		platform_view.play_board()
	elif _prev_state == GameSession.PlayerState.ON_TRAIN and st == GameSession.PlayerState.ON_PLATFORM:
		platform_view.emerge_player = true
		platform_view.end_board()
	_prev_state = st
	if _board_hold > 0.0:
		_board_hold -= delta
		if _board_hold <= 0.0:
			platform_view.end_board()
	var on_train := st == GameSession.PlayerState.ON_TRAIN and _board_hold <= 0.0
	var transferring := st == GameSession.PlayerState.TRANSFER
	platform_view.visible = not on_train and not transferring
	transfer_view.visible = transferring
	train_view.visible = on_train
	line_map.visible = on_train   # 열차 위치 안내는 탑승한 뒤에만 보인다
	board.visible = not on_train
	next_stops.visible = on_train
	if on_train:
		_update_next_stops()
	if _alight_button != null:
		_alight_button.disabled = not session.can_alight()
	if _fast_button != null:
		var c := session.clock
		_fast_button.set_pressed_no_signal(c.speed > 1)
		if c.speed == 1:
			_fast_button.text = "[Space] 배속"
		elif c.hold:
			_fast_button.text = "[Space] %d배속 (잠시 보통)" % c.speed
		else:
			_fast_button.text = "[Space] %d배속" % c.speed
	if _phone_button != null:
		_phone_button.text = "[Tab] 휴대전화" if phone.unread == 0 else "[Tab] 휴대전화 (%d)" % phone.unread
	_update_comfort_ui()
	_update_sleep_cover(delta)
	if on_train and not phone.visible:
		var dir := 0.0
		if Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A):
			dir -= 1.0
		if Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D):
			dir += 1.0
		if dir != 0.0 and session.drowsy_prompt.is_empty():
			train_view.move_player(dir, delta)

	if _toast_left > 0.0:
		_toast_left -= delta
		toast.modulate.a = clampf(_toast_left / 0.5, 0.0, 1.0)
		if _toast_left <= 0.0:
			toast.hide()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if _feedback != null and _feedback.visible:
		return   # 의견 쓰는 중 (글자 입력은 입력창이 받는다)
	if _pause != null and _pause.visible:
		_pause_key(key)
		get_viewport().set_input_as_handled()
		return
	if key == KEY_ESCAPE:
		if not _transfer_choices.is_empty():
			_close_transfer_choices()
		elif phone.visible:
			_toggle_phone()
		elif boss_view != null and boss_view.visible and boss_view.mode in [BossBattleView.Mode.SKILLS, BossBattleView.Mode.ITEMS]:
			boss_view.handle_key(key)   # 대전 하위 메뉴에서는 뒤로
		elif not session.is_finished():
			_open_pause()
		get_viewport().set_input_as_handled()
		return
	if boss_view != null and boss_view.visible:
		boss_view.handle_key(key)   # 진상 대전 중에는 대전 화면이 키를 받는다
		get_viewport().set_input_as_handled()
		return
	if key == KEY_TAB:
		_toggle_phone()
	elif session.has_active_event():
		if key >= KEY_1 and key <= KEY_9:
			session.choose_option(key - KEY_1)
	elif not _transfer_choices.is_empty():
		if key >= KEY_1 and key < KEY_1 + _transfer_choices.size():
			_do_transfer(_transfer_choices[key - KEY_1])
		elif key == KEY_T or key == KEY_Q or key == KEY_ESCAPE:
			_close_transfer_choices()
	elif not session.squeeze.is_empty() and key == KEY_E:
		session.squeeze_press()
	elif not session.drowsy_prompt.is_empty() and key in [KEY_W, KEY_A, KEY_S, KEY_D]:
		session.drowsy_press(OS.get_keycode_string(key))
	elif key in ITEM_KEYS and session.item_slots.size() > 0:
		session.use_item(ITEM_KEYS.find(key))
		_refresh_item_bar()
	elif phone.visible and key >= KEY_1 and key <= KEY_5:
		phone.set_tab(key - KEY_1)
	elif phone.visible and (key == KEY_LEFT or key == KEY_RIGHT):
		phone.cycle(-1 if key == KEY_LEFT else 1)
	elif phone.visible and phone.tab == Phone.Tab.TICKET and (key == KEY_UP or key == KEY_DOWN):
		phone.move(-1 if key == KEY_UP else 1)
	elif phone.visible and phone.tab == Phone.Tab.TICKET and (key == KEY_ENTER or key == KEY_KP_ENTER):
		phone.confirm()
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
				var lt := session.limited_without_ticket()
				if lt != null:
					_add_action(KEY_E, "%s: 승차권 필요 (휴대전화 5)" % lt.service.kind_label(), _open_ticket_tab)
				else:
					_add_action(KEY_E, "탑승", Callable()).disabled = true
			var popts := session.platform_options()
			if popts.size() == 1:
				var o: Dictionary = popts[0]
				_add_action(KEY_Q, "건너편: " + net.direction_label(session.station_id, o["dir"]).trim_suffix(" 방면"),
						session.move_platform.bind(o["dir"], o["plat"]))
			elif popts.size() > 1:
				_add_action(KEY_Q, "승강장 옮기기", _open_platform_choices)
			var opts := session.transfer_options()
			if not opts.is_empty():
				var lines := PackedStringArray()
				for o in opts:
					var ln := "%s호선" % net.line_of(o["to"])
					if not lines.has(ln):
						lines.append(ln)
				_add_action(KEY_T, "환승: " + "·".join(lines), _open_transfer_choices)
		GameSession.PlayerState.ON_TRAIN:
			_alight_button = _add_action(KEY_E, "하차", session.alight)
			if session.seated:
				_add_action(KEY_R, "일어서기", session.stand_up)

	_fast_button = _add_action(KEY_SPACE, "배속", func() -> void: session.clock.cycle_speed())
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
	# 글자가 버튼보다 길면: 작은 글꼴 → 그래도 길면 방면 이름을 줄인다 ("인천·천안·신창" → "인천 외")
	b.tooltip_text = b.text
	var avail := b.custom_minimum_size.x - 8.0
	if not UiFit.fit_button(b, avail) and text.contains("·"):
		var head := text.substr(0, text.find(":") + 1) if text.contains(":") else ""
		var tail := text.substr(head.length()).strip_edges()
		b.text = "[%s] %s %s" % [OS.get_keycode_string(key), head, UiFit.short_dirs(tail)]
		UiFit.fit_button(b, avail)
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
	# 칸에 들어가는 만큼만 (작은 글꼴까지 써 보고, 그래도 길면 뒤에서부터 뺀다)
	var avail := next_list.size.x if next_list.size.x > 10.0 else 320.0
	next_list.text = " → ".join(parts)
	while not UiFit.fit_label(next_list, avail) and parts.size() > 1:
		parts.remove_at(parts.size() - 1)
		next_list.text = " → ".join(parts) + " →"

	# 목적지에 가는지/서는지는 알려주지 않는다 (플레이어가 행선지와 정차역을 보고 판단)
	next_hint.text = "이 열차의 종착역은 %s입니다" % net.station_name(tr.station_at(tr.last_index()))


# ── 서서/앉아 가기, 미니게임 화면 ─────────────────────────

func _build_comfort_ui() -> void:
	var stage := toast.get_parent() as Control
	# 졸음 어둠: 장면 위, 알림·안내방송 띠 아래
	_drowse_shade = ColorRect.new()
	_drowse_shade.color = Color(0, 0, 0, 0)
	_drowse_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drowse_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage.add_child(_drowse_shade)
	stage.move_child(_drowse_shade, train_view.get_index() + 1)

	# 미니게임 창 (장면 가운데 위쪽)
	_mini = PanelContainer.new()
	_mini.visible = false
	_mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mini.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_mini.offset_left = -130
	_mini.offset_right = 130
	_mini.offset_top = 58
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	_mini.add_child(v)
	_mini_title = Label.new()
	_mini_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mini_title.add_theme_color_override("font_color", LedStyle.AMBER)
	v.add_child(_mini_title)
	_mini_bar = ProgressBar.new()
	_mini_bar.custom_minimum_size = Vector2(240, 8)
	_mini_bar.show_percentage = false
	v.add_child(_mini_bar)
	_mini_bar2 = ProgressBar.new()
	_mini_bar2.custom_minimum_size = Vector2(240, 8)
	_mini_bar2.show_percentage = false
	var red := StyleBoxFlat.new()
	red.bg_color = Color("d7263d")
	_mini_bar2.add_theme_stylebox_override("fill", red)
	v.add_child(_mini_bar2)
	_mini_hint = Label.new()
	_mini_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_mini_hint)
	stage.add_child(_mini)

	# 상태줄: 서서/앉아 + 졸음 게이지
	var row := mental_bar.get_parent()
	_pose_label = Label.new()
	_pose_label.add_theme_color_override("font_color", Color(0.54, 0.58, 0.64))
	row.add_child(_pose_label)
	row.move_child(_pose_label, mental_bar.get_index() + 1)
	_drowse_bar = ProgressBar.new()
	_drowse_bar.custom_minimum_size = Vector2(32, 6)
	_drowse_bar.tooltip_text = "졸음"
	_drowse_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_drowse_bar.show_percentage = false
	var purple := StyleBoxFlat.new()
	purple.bg_color = Color("9b6dff")
	_drowse_bar.add_theme_stylebox_override("fill", purple)
	row.add_child(_drowse_bar)
	row.move_child(_drowse_bar, _pose_label.get_index() + 1)

	# 잠: 화면 전체를 검게 가린다 (결과 창보다는 아래)
	_sleep_cover = ColorRect.new()
	_sleep_cover.color = Color.BLACK
	_sleep_cover.visible = false
	_sleep_cover.mouse_filter = Control.MOUSE_FILTER_STOP
	_sleep_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_sleep_cover)
	move_child(_sleep_cover, result_panel.get_index())
	_sleep_label = Label.new()
	_sleep_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sleep_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sleep_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sleep_label.add_theme_color_override("font_color", Color(0.6, 0.55, 0.85))
	_sleep_cover.add_child(_sleep_label)


func _build_item_bar() -> void:
	var stage := toast.get_parent() as Control
	_item_bar = HBoxContainer.new()
	_item_bar.add_theme_constant_override("separation", 2)
	_item_bar.anchor_left = 1.0
	_item_bar.anchor_right = 1.0
	_item_bar.anchor_top = 1.0
	_item_bar.anchor_bottom = 1.0
	_item_bar.offset_top = -36.0
	_item_bar.offset_bottom = -18.0
	_item_bar.offset_left = -6.0
	_item_bar.offset_right = -6.0
	_item_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	stage.add_child(_item_bar)
	_refresh_item_bar()


func _refresh_item_bar() -> void:
	for c in _item_bar.get_children():
		_item_bar.remove_child(c)
		c.queue_free()
	var any := false
	for k in session.item_slots.size():
		var id := session.item_slots[k]
		if id.is_empty():
			continue
		any = true
		var b := Button.new()
		var short := str(session.item_defs.get(id, {}).get("short", session.item_name(id)))
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "%s\n%s" % [session.item_name(id), session.item_defs.get(id, {}).get("desc", "")]
		if session.is_passive(id):
			b.text = "%s(착용)" % short
			b.disabled = true
		else:
			b.text = "[%s] %s" % [Profile.SLOT_KEYS[k], short]
			b.pressed.connect(func() -> void:
				session.use_item(k)
				_refresh_item_bar())
		_item_bar.add_child(b)
	_item_bar.visible = any
	_place_item_bar.call_deferred()


## 오른쪽 아래(안내방송 띠 바로 위)에 붙인다
func _place_item_bar() -> void:
	var ms := _item_bar.get_combined_minimum_size()
	_item_bar.offset_right = -6.0
	_item_bar.offset_left = -6.0 - ms.x
	_item_bar.offset_bottom = -16.0
	_item_bar.offset_top = -16.0 - ms.y


# ── 일시정지 메뉴 (Esc) ────────────────────────────────────

func _notification(what: int) -> void:
	# 창을 벗어나면 자동으로 일시정지
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and session != null and not session.is_finished() and _pause != null and not _pause.visible:
		_open_pause()


func _build_pause() -> void:
	_pause = ColorRect.new()
	(_pause as ColorRect).color = Color(0, 0, 0, 0.7)
	_pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause.visible = false
	add_child(_pause)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -150
	panel.offset_right = 150
	panel.offset_top = -120
	panel.offset_bottom = 120
	_pause.add_child(panel)
	_pause_box = VBoxContainer.new()
	_pause_box.add_theme_constant_override("separation", 3)
	panel.add_child(_pause_box)
	_pause_help = Label.new()
	_pause_help.visible = false
	_pause_help.add_theme_font_override("font", UiFit.SMALL_FONT)
	_pause_help.add_theme_font_size_override("font_size", UiFit.SMALL_SIZE)
	_pause_help.text = "\n".join(PackedStringArray([
		"E / R  탑승 · 하차 (낑겨타기: E 연타)", "Q  건너편 / 다른 승강장", "T  다른 호선으로 환승",
		"←/→ (A/D)  열차 안 이동 · 빈자리에 앉기", "R  일어서기 (앉아 있을 때)", "W/A/S/D  졸음 이겨내기",
		"Z/X/C  아이템", "Space  배속", "Tab  휴대전화 (1~4 탭)", "1~9  진상 선택지", "Esc  일시정지 · 뒤로", "F11  전체화면"]))


var _feedback: FeedbackPanel = null


## 문의함: 지금 게임 상황(모드·역·시각·열차)을 붙여서 연다
func _open_feedback() -> void:
	if _feedback == null:
		_feedback = FeedbackPanel.new()
		add_child(_feedback)
	move_child(_feedback, get_child_count() - 1)
	var net := session.network
	var mode := "출근 모드 (%d일차)" % Game.profile.day if Game.career else ("실험 모드" if Game.from_lab else "미션")
	var lines := PackedStringArray([
		"모드: %s · 난이도 %s · %s" % [mode, GameSession.DIFFICULTY_NAMES.get(session.difficulty, session.difficulty), session.mission.get("title", "")],
		"출발 %s → 목적지 %s" % [net.station_name(session.mission.get("start", "")), net.station_name(session.destination_id)],
		"지금: %s %s (%s)" % [GameClock.format_hhmm(session.clock.time_sec), net.station_name(session.station_id), net.line_badge(session.station_id)],
	])
	if session.train != null:
		lines.append("탄 열차: %s (%s)" % [session.train.display_name(), session.train.service.id])
	_feedback.open("\n".join(lines))


func _open_pause() -> void:
	session.paused = true
	_confirm = ""
	_pause_help.visible = false
	_fill_pause()
	_pause.visible = true
	move_child(_pause, get_child_count() - 1)


func _close_pause() -> void:
	_pause.visible = false
	session.paused = false


func _pause_items() -> Array[Array]:
	var items: Array[Array] = [["계속하기", "resume"], ["조작법", "help"], ["화면: %s" % Game.DISPLAY_MODES[Game.display_mode]["name"], "display"],
			["의견 보내기 (BETA)", "feedback"]]
	if Game.career:
		items.append(["출근 포기 (지각 처리)" if _confirm != "giveup" else "정말 포기할까요? 한 번 더", "giveup"])
		items.append(["출근 준비로 (지각 처리)" if _confirm != "prep" else "정말 나갈까요? 한 번 더", "prep"])
	else:
		items.append(["타이틀로" if _confirm != "title" else "정말 나갈까요? 한 번 더", "title"])
	items.append(["게임 종료" if _confirm != "quit" else "정말 종료할까요? 한 번 더", "quit"])
	return items


func _fill_pause() -> void:
	for c in _pause_box.get_children():
		if c != _pause_help:
			_pause_box.remove_child(c)
			c.queue_free()
	var title := Label.new()
	title.text = "일시정지"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", LedStyle.AMBER)
	_pause_box.add_child(title)
	var items := _pause_items()
	for i in items.size():
		var b := Button.new()
		b.text = "%d. %s" % [i + 1, items[i][0]]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_pause_action.bind(str(items[i][1])))
		_pause_box.add_child(b)
	if _pause_help.get_parent() == null:
		_pause_box.add_child(_pause_help)
	else:
		_pause_box.move_child(_pause_help, _pause_box.get_child_count() - 1)
	if _pause_help.visible:
		return   # 조작법 목록에 Esc 안내가 있다 (창이 넘치지 않게)
	var hint := Label.new()
	hint.text = "Esc: 계속하기"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", Color(0.6, 0.65, 0.72))
	_pause_box.add_child(hint)


func _pause_key(key: Key) -> void:
	if key == KEY_ESCAPE:
		_close_pause()
		return
	var items := _pause_items()
	if key >= KEY_1 and key < KEY_1 + items.size():
		_pause_action(str(items[key - KEY_1][1]))


func _pause_action(what: String) -> void:
	match what:
		"resume":
			_close_pause()
			return
		"help":
			_pause_help.visible = not _pause_help.visible
			var panel := _pause_box.get_parent() as Control
			panel.offset_top = -170 if _pause_help.visible else -120   # 조작법이 잘리지 않게 창을 키운다
			panel.offset_bottom = 170 if _pause_help.visible else 120
		"feedback":
			_open_feedback()
			return
		"display":
			var modes: Array = Game.DISPLAY_MODES.keys()
			Game.apply_display_mode(modes[(modes.find(Game.display_mode) + 1) % modes.size()])
		"giveup", "prep", "title", "quit":
			if _confirm != what:
				_confirm = what   # 실수로 누르지 않게 한 번 더 눌러야 한다
				_fill_pause()
				return
			_close_pause()
			match what:
				"giveup":
					session._finish(false, "출근을 포기했다… 오늘은 지각 처리.")
				"prep":
					session._finish(false, "출근을 포기했다… 오늘은 지각 처리.")
					Game.finish_career(session)
					Game.end_session()
					get_tree().change_scene_to_file(PREP_SCENE)
				"title":
					Game.end_session()
					get_tree().change_scene_to_file(TITLE_SCENE)
				"quit":
					if Game.career and not session.is_finished():
						session._finish(false, "출근을 포기했다… 오늘은 지각 처리.")
						Game.finish_career(session)
					get_tree().quit()
			return
	_confirm = ""
	_fill_pause()


func _on_boss_started(b: BossBattle) -> void:
	phone.visible = false
	event_panel.hide()
	_transfer_choices = []
	boss_view.start(session, b)


func _on_boss_closed(r: Dictionary) -> void:
	session.end_boss()
	if Game.career:
		Game.profile.record_battle(r)
		Game.profile.save()
	elif Game.from_lab:
		var rec := r.duplicate()
		rec["coins"] = 0
		rec["spent"] = 0
		Game.profile.record_battle(rec)   # 실험 모드: 도감·아군·일기만 (코인 없음)
		Game.profile.save()
	_rebuild_actions()


func _on_fell_asleep() -> void:
	_sleep_left = SLEEP_HOLD_SEC + SLEEP_FADE_SEC
	_sleep_cover.modulate.a = 1.0
	_sleep_cover.show()
	phone.visible = false


func _update_sleep_cover(delta: float) -> void:
	if not _sleep_cover.visible:
		return
	_sleep_left -= delta
	var dots := int((SLEEP_HOLD_SEC + SLEEP_FADE_SEC - _sleep_left) * 2.0) % 4
	_sleep_label.text = "Z" + "z".repeat(dots) + "…"
	_sleep_cover.modulate.a = clampf(_sleep_left / SLEEP_FADE_SEC, 0.0, 1.0)
	if _sleep_left <= 0.0:
		_sleep_cover.hide()


func _update_comfort_ui() -> void:
	var on_train := session.player_state == GameSession.PlayerState.ON_TRAIN
	_pose_label.text = ("앉음" if session.seated else "서서") if on_train else ""
	_drowse_bar.visible = on_train and (session.seated or session.drowsiness > 1.0)
	_drowse_bar.value = session.drowsiness
	var shade := clampf((session.drowsiness - 40.0) / 60.0, 0.0, 1.0) * 0.55 if on_train else 0.0
	if session.asleep:
		shade = 0.85
	_drowse_shade.color.a = shade

	var scale := session.clock.scale()
	# 승강장에서는 역명판 아래, 차내에서는 맨 위(창문 쪽)에 띄워 좌석·승객을 가리지 않는다
	_mini.offset_top = 4.0 if on_train else (76.0 if session.network.platform_count(session.station_id) > 1 else 58.0)   # 승강장 안내 줄을 가리지 않게
	_mini.visible = true
	_mini_bar2.visible = false
	if not session.squeeze.is_empty():
		_mini_title.text = "출근길 지옥철! E를 연타해서 밀고 타자"
		_mini_bar.value = session.squeeze["progress"]
		_mini_hint.text = "문 닫히기까지 %.1f초" % (session.squeeze_time_left() / scale)
	elif not session.drowsy_prompt.is_empty():
		var left: float = float(session.drowsy_prompt["until"]) - session.clock.time_sec
		_mini_title.text = "졸음이 쏟아진다…  [ %s ] 를 눌러라!" % session.drowsy_prompt["key"]
		_mini_bar.value = 100.0 * clampf(left / float(session.drowsy_prompt["window"]), 0.0, 1.0)
		_mini_hint.text = "틀리거나 놓치면 더 졸린다"
	elif not session.seat_annoy.is_empty():
		var an := session.seat_annoy
		_mini_title.text = "%s — 멘탈이 줄어든다" % an["name"]
		_mini_bar.value = 100.0 * clampf((float(an["until"]) - session.clock.time_sec) / 240.0, 0.0, 1.0)
		var y := float(an.get("yield", 0.0))
		_mini_hint.text = ("R: 자리 양보 (멘탈 +%d)  /  버티기" % int(y)) if y > 0.0 else "R: 일어나서 피하기  /  버티기"
	else:
		_mini.visible = false


# ── 신호 처리 ──────────────────────────────────────────────

func _on_announcement(text: String) -> void:
	if session.asleep:
		return   # 자는 동안 들린 안내방송은 모른다
	ticker.show_text(text)


## 특급 승차권 예매 화면 바로 열기
func _open_ticket_tab() -> void:
	if not phone.visible:
		_toggle_phone()
	phone.set_tab(Phone.Tab.TICKET)


func _toggle_phone() -> void:
	phone.visible = not phone.visible
	if phone.visible:
		phone.on_open()


## 휴대전화 푸시 알림: 알림 탭에 쌓이고, 잠깐 토스트로도 보여 준다
func _on_phone_alert(text: String) -> void:
	if session.asleep:
		return
	phone.add_log("%s  %s" % [GameClock.format_hhmm(session.clock.time_sec), text], true)
	_show_toast("[휴대전화] " + text)


func _add_log(text: String) -> void:
	if session.asleep and not text.begins_with("스르르"):
		return
	phone.add_log("%s  %s" % [GameClock.format_hhmm(session.clock.time_sec), text])
	_show_toast(text)


## 알림은 장면 아래쪽(안내방송 띠 바로 위)에 띄워 역명판을 가리지 않는다
func _show_toast(text: String) -> void:
	var stage := toast.get_parent() as Control
	if stage.size.x < 100.0:
		_show_toast.call_deferred(text)   # 화면 배치 전 (첫 프레임): 배치가 끝난 뒤 다시
		return
	toast_label.text = text
	var font := toast_label.get_theme_font("font")
	var fsize := toast_label.get_theme_font_size("font_size")
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x + 16.0
	var bar_w := _item_bar.size.x + 8.0 if _item_bar != null and _item_bar.visible else 0.0
	toast.size = Vector2(minf(w, stage.size.x - 12.0 - bar_w), 18.0)
	toast.position = Vector2(6.0, stage.size.y - 14.0 - 22.0)
	toast.modulate.a = 1.0
	toast.show()
	_toast_left = TOAST_SEC


# ── 다른 호선 환승 고르기 (이벤트 창을 빌려 쓴다) ───────────

func _open_transfer_choices() -> void:
	if session.has_active_event() or not session.squeeze.is_empty():
		return
	_transfer_choices = session.transfer_options()
	if _transfer_choices.is_empty():
		return
	event_title.text = "환승 — %s" % session.network.station_name(session.station_id)
	event_body.text = "어느 승강장으로 갈까? 통로가 붐벼 2~5분 걸린다. (T: 취소)"
	for c in event_choices.get_children():
		event_choices.remove_child(c)
		c.queue_free()
	for i in _transfer_choices.size():
		var o: Dictionary = _transfer_choices[i]
		var b := Button.new()
		b.text = "%d. %s %s  (약 %d분)" % [i + 1, session.network.line_badge(o["to"]), o["label"], int(round(float(o["sec"]) / 60.0))]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_do_transfer.bind(o))
		event_choices.add_child(b)
	event_panel.show()


## 승강장이 나뉜 역: 어느 승강장으로 옮길지 (이벤트 창을 빌려 쓴다, 환승 고르기와 같은 키)
func _open_platform_choices() -> void:
	if session.has_active_event() or not session.squeeze.is_empty():
		return
	var opts := session.platform_options()
	_transfer_choices = []
	for o in opts:
		var c := o.duplicate()
		c["platform_move"] = true
		_transfer_choices.append(c)
	event_title.text = "승강장 옮기기 — %s (지금 %d번)" % [session.network.station_name(session.station_id), session.platform]
	event_body.text = "승강장마다 서는 열차가 다르다. 같은 방향 30초, 반대 방향 1분. (T: 취소)"
	for c in event_choices.get_children():
		event_choices.remove_child(c)
		c.queue_free()
	for i in _transfer_choices.size():
		var o: Dictionary = _transfer_choices[i]
		var b := Button.new()
		b.text = "%d. %s (%d초) %s" % [i + 1, o["label"], int(o["sec"]), o["summary"]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_do_transfer.bind(o))
		event_choices.add_child(b)
		UiFit.fit_button(b, 320.0, true)   # 길면 작은 글꼴, 그래도 길면 두 줄
	event_panel.show()


func _close_transfer_choices() -> void:
	_transfer_choices = []
	event_panel.hide()


func _do_transfer(o: Dictionary) -> void:
	_close_transfer_choices()
	if o.get("platform_move", false):
		session.move_platform(o["dir"], o["plat"])
	else:
		session.start_transfer(o["to"], o["dir"])


func _on_event_started(ev: Dictionary) -> void:
	_transfer_choices = []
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
		UiFit.fit_button(b, 320.0, true)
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
	if Game.career:
		var r := Game.finish_career(session)
		if success:
			result_body.text += "\n\n월급(코인) +%d  ·  보유 %d코인" % [r["coins"], Game.profile.coins]
			if int(r.get("event_coins", 0)) != 0:
				result_body.text += "\n출근길에서 생긴 일 %+d코인" % int(r["event_coins"])
			if r["promoted"]:
				result_body.text += "\n축하합니다! %s(으)로 승진했다! 새 집: %s" % [r["new_rank"], HomeArt.home_name(Game.profile.rank)]
				Game.moved_in_rank = Game.profile.rank
			retry_button.text = "다음 날 출근 준비"
		else:
			result_body.text += "\n\n지각… 이번 출근은 감봉이다. (코인 0)"
			retry_button.text = "다시 출근"
		back_button.text = "출근 준비로"
		_career_result = true
	elif Game.from_lab:
		back_button.text = "실험 모드로"
	result_panel.show()


func _on_retry() -> void:
	if _career_result:
		if session.success:
			Game.end_session()
			get_tree().change_scene_to_file(PREP_SCENE)
			return
		Game.start_today()
		get_tree().reload_current_scene()
		return
	Game.restart_mission()
	get_tree().reload_current_scene()


func _on_back() -> void:
	Game.end_session()
	if _career_result:
		get_tree().change_scene_to_file(PREP_SCENE)
	elif Game.from_lab:
		get_tree().change_scene_to_file("res://scenes/lab.tscn")
	else:
		get_tree().change_scene_to_file(TITLE_SCENE)
