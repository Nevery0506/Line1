extends Control
## UI 개편 시안 (A: 안내판형 / B: 스마트폰형). 실제 게임 부품(노선도·승강장·차내·전광판)을 그대로 배치해 본 것이다.
## 실행: 에디터에서 mockups/mockup_a.tscn 또는 mockup_b.tscn을 열고 F6.
##       명령줄 끝에 "-- train"을 붙이면 차내 상태로 시작한다.
## 시안이 확정되면 이 배치를 scenes/main.tscn으로 옮긴다.

@export_enum("A", "B") var variant: String = "A"
@export var start_on_train: bool = false

const AMBER := Color("ffb000")
const DIM := Color("8a93a3")
const PANEL := Color("0d1017")
const PANEL_EDGE := Color("2a3342")

var session: GameSession
var font: Font
var small: Font = preload("res://assets/fonts/Galmuri9.ttf")


func _ready() -> void:
	font = get_theme_default_font()
	if "train" in OS.get_cmdline_user_args():
		start_on_train = true
	_setup_session()
	if variant == "A":
		_build_a()
	else:
		_build_b()


func _setup_session() -> void:
	Game.start_mission(0, 11)
	session = Game.session
	session.villains = VillainDirector.new()
	while session.boardable_trains().is_empty():
		session.advance_game_time(1.0)
	session.advance_game_time(6.0)
	if start_on_train:
		session.board(session.boardable_trains()[0])
		session.advance_game_time(70.0)


# ── 공통 부품 ──────────────────────────────────────────────

func _stage() -> Control:
	var stage := Control.new()
	stage.clip_contents = true
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pv := PlatformView.new()
	pv.session = session
	pv.set_anchors_preset(Control.PRESET_FULL_RECT)
	var tv := TrainView.new()
	tv.session = session
	tv.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage.add_child(pv)
	stage.add_child(tv)
	var on_train := session.player_state == GameSession.PlayerState.ON_TRAIN
	pv.visible = not on_train
	tv.visible = on_train
	return stage


func _line_map(h: float) -> LineMap:
	var lm := LineMap.new()
	lm.session = session
	lm.custom_minimum_size = Vector2(0, h)
	return lm


func _label(text: String, color: Color = Color.WHITE, size: int = 12, use_small: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	if use_small:
		l.add_theme_font_override("font", small)
		l.add_theme_font_size_override("font_size", 10)
	else:
		l.add_theme_font_size_override("font_size", size)
	return l


func _box(bg: Color, edge: Color, margin: int = 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(1)
	sb.set_content_margin_all(margin)
	sb.anti_aliasing = false
	return sb


func _key_button(key: String, text: String, wide: bool = false) -> Button:
	var b := Button.new()
	b.text = "%s %s" % [key, text]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.custom_minimum_size = Vector2(0 if wide else 122, 18)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func _mental_bar(w: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(w, 6)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.show_percentage = false
	bar.value = session.mental * 0.82
	return bar


func _boarding_text() -> String:
	var b := session.boardable_trains()
	return b[0].display_name() if not b.is_empty() else "열차 대기 중"


func _ticker_text() -> String:
	if session.player_state == GameSession.PlayerState.ON_TRAIN:
		var tr := session.train
		var j := tr.next_stop_index(tr.status_at(session.clock.time_sec)["index"])
		return "이번 역은 %s입니다. 이 열차는 %s 열차입니다." % [session.network.station_call(tr.station_at(j)), tr.display_name()]
	return "이번 열차는 %s 열차입니다. 안전선 밖으로 한 걸음 물러서 주시기 바랍니다." % _boarding_text()


# ── 시안 A: 안내판형 ───────────────────────────────────────
# ┌ 상태줄: 출발→도착 · 시계 · 남은 시간 · 멘탈 ────────────┐
# ├ 실시간 노선도 (모든 열차 위치) ──────────────────────────┤
# │ 장면 (크게)                                              │
# │   └ 하단에 LED 안내방송 띠, 좌상단에 알림 토스트         │
# ├ LED 콘솔: 전광판 / 다음 정차역 │ 행동 버튼 2×2 (단축키) ┤
# └──────────────────────────────────────────────────────────┘

func _build_a() -> void:
	var bg := ColorRect.new()
	bg.color = Color("07090d")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 0)
	add_child(col)

	# 상태줄
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", _box(Color("0b1a33"), Color("0052a4"), 2))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	bar.add_child(hb)
	hb.add_child(_label("① 영등포 → 부평", Color.WHITE))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sp)
	hb.add_child(_label(GameClock.format_hhmm(session.clock.time_sec), AMBER))
	hb.add_child(_label("남은 " + GameClock.format_duration(session.time_left()), Color("ff6b5e")))
	hb.add_child(_label("멘탈", DIM))
	hb.add_child(_mental_bar(64))
	col.add_child(bar)

	col.add_child(_line_map(52))

	# 장면 + 오버레이
	var stage := _stage()
	col.add_child(stage)
	var tick := LedTicker.new()
	tick.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	tick.offset_top = -14
	stage.add_child(tick)
	tick.show_text.call_deferred(_ticker_text())
	var toast := PanelContainer.new()
	toast.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.7), AMBER, 3))
	toast.position = Vector2(6, 6)
	toast.add_child(_label("서동탄행 열차가 도착했다.", AMBER))
	stage.add_child(toast)

	# LED 콘솔
	var console := PanelContainer.new()
	console.add_theme_stylebox_override("panel", _box(PANEL, PANEL_EDGE, 3))
	console.custom_minimum_size = Vector2(0, 64)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	console.add_child(row)
	if session.player_state == GameSession.PlayerState.ON_PLATFORM:
		var board := LedBoard.new()
		board.session = session
		board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(board)
	else:
		row.add_child(_next_stops_led())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	grid.custom_minimum_size = Vector2(250, 0)
	if session.player_state == GameSession.PlayerState.ON_PLATFORM:
		grid.add_child(_key_button("[E]", "탑승"))
		grid.add_child(_key_button("[Q]", "건너편"))
	else:
		var b := _key_button("[E]", "하차")
		b.disabled = true
		grid.add_child(b)
		grid.add_child(_key_button("[R]", "자리 찾기"))
	grid.add_child(_key_button("[Space]", "▶▶"))
	grid.add_child(_key_button("[Tab]", "알림"))
	row.add_child(grid)
	col.add_child(console)


## 차내 LED: 다음 정차역 목록
func _next_stops_led() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(LedStyle.BG, Color.BLACK, 4))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	panel.add_child(v)
	var tr := session.train
	var t := session.clock.time_sec
	v.add_child(_label("%s  ·  이번 역은 %s" % [tr.display_name(), session.network.station_name(tr.station_at(tr.next_stop_index(tr.status_at(t)["index"])))], LedStyle.GREEN))
	var i := tr.next_stop_index(tr.status_at(t)["index"])
	var parts := PackedStringArray()
	while i >= 0 and parts.size() < 4:
		parts.append("%s %d분" % [session.network.station_name(tr.station_at(i)), int(ceil((tr.arr(i) - t) / 60.0))])
		i = tr.next_stop_index(i + 1)
	v.add_child(_label(" → ".join(parts), AMBER))
	v.add_child(_label("부평까지 정차 13역 · 환승 없음", DIM))
	return panel


# ── 시안 B: 스마트폰형 ─────────────────────────────────────
# ┌ 실시간 노선도 ───────────────────────────────────────────┐
# │ 장면 (화면 전체)                          ┌ 스마트폰 ┐   │
# │   [E] 탑승 말풍선 (문 위)                 │ 시계/남은│   │
# │                                           │ 도착정보 │   │
# │ [Q] 건너편 [Space] 빨리감기 [Tab] 폰      │ 알림     │   │
# └───────────────────────────────────────────└──────────┘───┘

func _build_b() -> void:
	var bg := ColorRect.new()
	bg.color = Color("07090d")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 0)
	add_child(col)
	col.add_child(_line_map(52))
	var tick := LedTicker.new()
	tick.custom_minimum_size = Vector2(0, 14)
	col.add_child(tick)
	tick.show_text.call_deferred(_ticker_text())
	var stage := _stage()
	col.add_child(stage)

	# 장면 위 행동 안내
	if session.player_state == GameSession.PlayerState.ON_PLATFORM:
		var bubble := _prompt("[E] " + _boarding_text() + " 탑승")
		bubble.position = Vector2(196, 120)
		stage.add_child(bubble)
	else:
		var bubble := _prompt("[E] 하차 (정차 중에만)")
		bubble.position = Vector2(150, 100)
		stage.add_child(bubble)
	var hints := HBoxContainer.new()
	hints.add_theme_constant_override("separation", 10)
	hints.position = Vector2(6, 250)
	for h in ["[Q] 건너편", "[Space] 빨리 감기", "[Tab] 폰 접기"]:
		var l := _label(h, Color.WHITE)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 3)
		hints.add_child(l)
	stage.add_child(hints)

	# 스마트폰
	var phone := PanelContainer.new()
	phone.add_theme_stylebox_override("panel", _box(Color("1a1d24"), Color("4a5060"), 3))
	phone.position = Vector2(470, 74)
	phone.custom_minimum_size = Vector2(162, 270)
	var screen := PanelContainer.new()
	screen.add_theme_stylebox_override("panel", _box(Color("f3f5f8"), Color("1a1d24"), 4))
	phone.add_child(screen)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	screen.add_child(v)
	var status := HBoxContainer.new()
	status.add_child(_label(GameClock.format_hhmm(session.clock.time_sec), Color("222222"), 10, true))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.add_child(sp)
	status.add_child(_label("LTE ▮▮▮ 82%", Color("222222"), 10, true))
	v.add_child(status)
	v.add_child(_label("① 지하철 도착정보", Color("0052a4")))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _box(Color.WHITE, Color("d0d6df"), 3))
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 0)
	card.add_child(cv)
	cv.add_child(_label("영등포 → 부평", Color("111111")))
	cv.add_child(_label("남은 시간 " + GameClock.format_duration(session.time_left()), Color("d7263d")))
	var mh := HBoxContainer.new()
	mh.add_child(_label("멘탈", Color("666666"), 10, true))
	mh.add_child(_mental_bar(90))
	cv.add_child(mh)
	v.add_child(card)
	if session.player_state == GameSession.PlayerState.ON_TRAIN:
		_phone_train_info(v)
	else:
		_phone_arrivals(v)
	v.add_child(_label("알림", Color("444444"), 10, true))
	v.add_child(_label("· 서동탄행 열차에 탔다.", Color("333333"), 10, true))
	v.add_child(_label("· 부평역까지 40분 안에 도착하라.", Color("333333"), 10, true))
	stage.add_child(phone)
	phone.position = Vector2(470, 4)


func _phone_train_info(v: VBoxContainer) -> void:
	var tr := session.train
	var t := session.clock.time_sec
	v.add_child(_label("탑승 중 · " + tr.display_name(), Color("444444"), 10, true))
	var i := tr.next_stop_index(tr.status_at(t)["index"])
	var n := 0
	while i >= 0 and n < 4:
		var r := HBoxContainer.new()
		r.add_child(_label("●" if n == 0 else "○", Color("0052a4"), 10, true))
		r.add_child(_label(session.network.station_name(tr.station_at(i)), Color("111111") if n == 0 else Color("555555")))
		var sp2 := Control.new()
		sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(sp2)
		r.add_child(_label("%d분" % int(ceil((tr.arr(i) - t) / 60.0)), Color("d7263d"), 10, true))
		v.add_child(r)
		i = tr.next_stop_index(i + 1)
		n += 1


func _phone_arrivals(v: VBoxContainer) -> void:
	v.add_child(_label(session.network.station_name(session.station_id) + " · " + session.network.direction_label(session.station_id, session.direction), Color("444444"), 10, true))
	for info in session.scheduler.upcoming(session.station_id, session.direction, session.clock.time_sec, 3):
		var tr: Train = info["train"]
		var r := HBoxContainer.new()
		var tag := _label("급행" if tr.is_express() else "일반", Color.WHITE, 10, true)
		var tagbox := PanelContainer.new()
		tagbox.add_theme_stylebox_override("panel", _box(Color("d7263d") if tr.is_express() else Color("0052a4"), Color(0, 0, 0, 0), 1))
		tagbox.add_child(tag)
		r.add_child(tagbox)
		r.add_child(_label(tr.dest_label + "행", Color("111111")))
		var sp2 := Control.new()
		sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(sp2)
		r.add_child(_label(LedBoard._eta_text(info, session.station_id, session.clock.time_sec), Color("d7263d"), 10, true))
		v.add_child(r)


func _prompt(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.8), Color.WHITE, 3))
	p.add_child(_label(text, Color.WHITE))
	return p
