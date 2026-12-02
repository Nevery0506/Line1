class_name FeedbackPanel
extends Control
## 문의함 (베타 의견 보내기).
## 종류·내용·닉네임(선택)을 적고, 게임 정보(버전·OS·지금 모드와 역)를 붙여서
##  - "보내기": 중계 서버(data/feedback.json의 relay_url)가 있으면 로그인 없이 바로 GitHub issue로 접수된다.
##    중계 서버가 없거나 실패하면 브라우저에서 저장소의 새 글 창을 내용이 채워진 채로 연다 (GitHub 로그인 필요)
##  - "내용 복사": 클립보드에 복사해 카톡·디스코드 등으로 보낼 수 있게 한다
## 보낸 내용은 user://feedback/ 에도 저장한다 (기록용).

const REPO_ISSUE_URL := "https://github.com/Nevery0506/Line1/issues/new"
const CATEGORIES := ["버그 신고", "불편한 점", "바라는 점", "노선·시간표 오류", "기타"]
const MAX_URL_BODY := 6000   ## 주소 길이 제한(약 8천 자) 때문에 인코딩한 본문은 이 길이까지만 싣는다

signal closed

var context_text := ""   ## 여는 쪽에서 채우는 게임 상황 (모드·역·시각 등)

var _category: OptionButton
var _message: TextEdit
var _nick: LineEdit
var _attach: CheckBox
var _info: Label
var _status: Label
var _send: Button
var _relay_url := ""
var _relay_key := ""
var _http: HTTPRequest
var _pending: Array = []


func _ready() -> void:
	_build()


func _build() -> void:
	if _message != null:
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -230
	panel.offset_right = 230
	panel.offset_top = -168
	panel.offset_bottom = 168
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("141a24")
	sb.border_color = LedStyle.AMBER
	sb.set_border_width_all(1)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)

	var title := Label.new()
	title.text = "의견 보내기 (BETA)"
	title.add_theme_color_override("font_color", LedStyle.AMBER)
	box.add_child(title)
	var sub := _small("버그, 불편한 점, 바라는 점 무엇이든 적어 주세요. 다음 업데이트에 반영합니다.")
	box.add_child(sub)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(_small("종류", false))
	_category = OptionButton.new()
	for c: String in CATEGORIES:
		_category.add_item(c)
	_category.focus_mode = Control.FOCUS_NONE
	row.add_child(_category)
	var nick_cap := _small("닉네임(선택)", false)
	row.add_child(nick_cap)
	_nick = LineEdit.new()
	_nick.placeholder_text = "답장 받을 이름"
	_nick.custom_minimum_size = Vector2(110, 0)
	_nick.max_length = 30
	row.add_child(_nick)
	box.add_child(row)

	_message = TextEdit.new()
	_message.placeholder_text = "어떤 상황에서 무엇이 있었는지 적어 주세요.\n예) 2호선 신도림역에서 내선순환을 탔는데 …"
	_message.custom_minimum_size = Vector2(0, 90)
	_message.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_message.add_theme_font_override("font", UiFit.SMALL_FONT)
	_message.add_theme_font_size_override("font_size", 10)
	box.add_child(_message)

	_attach = CheckBox.new()
	_attach.text = "게임 정보 함께 보내기 (버전·운영체제·지금 모드와 역)"
	_attach.button_pressed = true
	_attach.focus_mode = Control.FOCUS_NONE
	_attach.add_theme_font_override("font", UiFit.SMALL_FONT)
	_attach.add_theme_font_size_override("font_size", 10)
	_attach.toggled.connect(func(_on: bool) -> void: _refresh_info())
	box.add_child(_attach)
	_info = _small("")
	_info.add_theme_color_override("font_color", Color(0.55, 0.6, 0.68))
	box.add_child(_info)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 6)
	_load_relay()
	var send := Button.new()
	_send = send
	send.text = "보내기" if not _relay_url.is_empty() else "GitHub로 보내기"
	send.pressed.connect(_on_send)
	buttons.add_child(send)
	var copy := Button.new()
	copy.text = "내용 복사"
	copy.pressed.connect(_on_copy)
	buttons.add_child(copy)
	var close := Button.new()
	close.text = "닫기"
	close.pressed.connect(close_panel)
	buttons.add_child(close)
	for b: Button in [send, copy, close]:
		b.focus_mode = Control.FOCUS_NONE
	box.add_child(buttons)
	_status = _small("로그인 없이 바로 접수됩니다." if not _relay_url.is_empty() else
			"GitHub로 보내기: 브라우저에서 글쓰기 창이 열립니다 (GitHub 로그인 필요). 계정이 없으면 '내용 복사' 후 전달해 주세요.")
	box.add_child(_status)
	hide()


func _small(text: String, wrap := true) -> Label:
	var l := Label.new()
	l.text = text
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", UiFit.SMALL_FONT)
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", Color(0.78, 0.82, 0.88))
	return l


func open(context: String = "") -> void:
	_build()
	context_text = context
	_refresh_info()
	show()
	_message.grab_focus()


func close_panel() -> void:
	hide()
	closed.emit()


func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		close_panel()
		get_viewport().set_input_as_handled()


## 함께 보낼 게임 정보
func info_lines() -> PackedStringArray:
	var out := PackedStringArray()
	var up := get_tree().root.get_node_or_null("Updater") if is_inside_tree() else null
	out.append("버전: v%s" % (str(up.get("current_version")) if up != null else "?"))
	out.append("운영체제: %s %s" % [OS.get_name(), Engine.get_architecture_name()])
	if not context_text.is_empty():
		out.append_array(context_text.split("\n"))
	return out


func _refresh_info() -> void:
	_info.text = " · ".join(info_lines()) if _attach.button_pressed else "(게임 정보 없이 보냅니다)"


## 보낼 글: [제목, 본문]
func compose() -> Array:
	var cat: String = CATEGORIES[_category.selected]
	var msg := _message.text.strip_edges()
	var first := msg.split("\n")[0] if not msg.is_empty() else "(내용 없음)"
	if first.length() > 40:
		first = first.substr(0, 40) + "…"
	var title := "[베타 의견][%s] %s" % [cat, first]
	var body := msg
	if not _nick.text.strip_edges().is_empty():
		body += "\n\n보낸 사람: %s" % _nick.text.strip_edges()
	if _attach.button_pressed:
		body += "\n\n---\n" + "\n".join(info_lines())
	return [title, body]


## GitHub 새 글 주소 (제목·본문이 채워진다)
static func issue_url(title: String, body: String) -> String:
	var enc := body.uri_encode()
	if enc.length() > MAX_URL_BODY:
		var keep := body.length()
		while keep > 0 and (body.substr(0, keep) + "\n…(너무 길어 잘렸습니다. 나머지는 '내용 복사'로 붙여 주세요)").uri_encode().length() > MAX_URL_BODY:
			keep = int(keep * 0.9)
		enc = (body.substr(0, keep) + "\n…(너무 길어 잘렸습니다. 나머지는 '내용 복사'로 붙여 주세요)").uri_encode()
	return "%s?title=%s&body=%s" % [REPO_ISSUE_URL, title.uri_encode(), enc]


func _load_relay() -> void:
	var f := FileAccess.open("res://data/feedback.json", FileAccess.READ)
	if f == null:
		return
	var d: Variant = JSON.parse_string(f.get_as_text())
	if d is Dictionary:
		_relay_url = str((d as Dictionary).get("relay_url", "")).strip_edges()
		_relay_key = str((d as Dictionary).get("key", ""))


func _on_send() -> void:
	if _message.text.strip_edges().is_empty():
		_set_status("내용을 적어 주세요.", LedStyle.RED)
		return
	var c := compose()
	_save_local(c)
	if not _relay_url.is_empty():
		_send_relay(c)
		return
	_open_browser(c)


## 중계 서버로 보내기 (로그인 없이 GitHub issue로 접수)
func _send_relay(c: Array) -> void:
	if _http == null:
		_http = HTTPRequest.new()
		_http.timeout = 15.0
		add_child(_http)
		_http.request_completed.connect(_on_relay_done)
	_pending = c
	var headers := PackedStringArray(["Content-Type: application/json"])
	if not _relay_key.is_empty():
		headers.append("X-Feedback-Key: " + _relay_key)
	var payload := JSON.stringify({ "title": c[0], "body": c[1] })
	if _http.request(_relay_url, headers, HTTPClient.METHOD_POST, payload) != OK:
		_relay_failed()
		return
	_send.disabled = true
	_set_status("보내는 중…", LedStyle.AMBER)


func _on_relay_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_send.disabled = false
	var d: Variant = JSON.parse_string(body.get_string_from_utf8())
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and d is Dictionary and bool((d as Dictionary).get("ok", false)):
		_set_status("접수되었습니다! (#%d) 의견 고맙습니다." % int((d as Dictionary).get("number", 0)), LedStyle.GREEN)
		_message.text = ""
		return
	if code == 429:
		_set_status("잠깐만요, 너무 자주 보냈습니다. 1분 뒤에 다시 보내 주세요.", LedStyle.RED)
		return
	_relay_failed()


func _relay_failed() -> void:
	_send.disabled = false
	DisplayServer.clipboard_set("%s\n\n%s" % [_pending[0], _pending[1]] if _pending.size() == 2 else "")
	_set_status("서버로 보내지 못했습니다 (인터넷 연결 확인). 내용을 복사해 두었으니 'GitHub로 보내기'가 필요하면 다시 눌러 주세요.", LedStyle.RED)
	_relay_url = ""   # 다음 번에는 브라우저로
	_send.text = "GitHub로 보내기"


func _open_browser(c: Array) -> void:
	var err := OS.shell_open(issue_url(c[0], c[1]))
	if err == OK:
		_set_status("브라우저에서 글쓰기 창을 열었습니다. 로그인 후 'Submit new issue'(글 올리기)를 누르면 접수됩니다. 고맙습니다!", LedStyle.GREEN)
	else:
		DisplayServer.clipboard_set("%s\n\n%s" % [c[0], c[1]])
		_set_status("브라우저를 열지 못했습니다. 내용을 복사해 두었으니 개발자에게 직접 전달해 주세요.", LedStyle.RED)


func _on_copy() -> void:
	if _message.text.strip_edges().is_empty():
		_set_status("내용을 적어 주세요.", LedStyle.RED)
		return
	var c := compose()
	_save_local(c)
	DisplayServer.clipboard_set("%s\n\n%s" % [c[0], c[1]])
	_set_status("복사했습니다. 카톡·디스코드 등에 붙여 넣어 보내 주세요.", LedStyle.GREEN)


func _set_status(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)


func _save_local(c: Array) -> void:
	DirAccess.make_dir_recursive_absolute("user://feedback")
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
	var f := FileAccess.open("user://feedback/feedback_%s.txt" % stamp, FileAccess.WRITE)
	if f != null:
		f.store_string("%s\n\n%s\n" % [c[0], c[1]])
