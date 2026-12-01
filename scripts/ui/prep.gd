extends Control
## 출근 준비 화면 (게임 시작 → 여기).
##   왼쪽: 자취방 그림  ·  위: 출근 N일차 / 직급 / 코인
##   오른쪽: 오늘의 출근 카드(출발→회사, 시각, 오늘의 변수) · 가방(아이템 3칸, Z/X/C) · 상점 · 출근하기

const MAIN_SCENE := "res://scenes/main.tscn"
const TITLE_SCENE := "res://scenes/title.tscn"
const DIM := Color(0.6, 0.66, 0.74)
const PANEL_X := 300.0

var profile: Profile
var _today: Dictionary = {}
var _info: Label
var _coins: Label
var _card: Label
var _mod: Label
var _slot_buttons: Array[Button] = []
var _slot_menu: PopupMenu
var _menu_slot := -1
var _shop: PanelContainer
var _shop_list: VBoxContainer
var _shop_coins: Label
var _me := Person.new(424242)
var _t := 0.0


func _ready() -> void:
	profile = Game.profile
	_me.is_player = true
	_today = profile.today(Game.missions.size())
	_build()
	_refresh()


func _process(delta: float) -> void:
	_t += delta
	_me.anim_t = _t
	queue_redraw()


# ── 화면 구성 ──────────────────────────────────────────────

func _build() -> void:
	# 윗줄
	var top := HBoxContainer.new()
	top.position = Vector2(8, 4)
	top.size = Vector2(624, 18)
	add_child(top)
	_info = Label.new()
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_info)
	_coins = Label.new()
	_coins.add_theme_color_override("font_color", LedStyle.AMBER)
	top.add_child(_coins)

	var right := VBoxContainer.new()
	right.position = Vector2(PANEL_X, 28)
	right.size = Vector2(332, 320)
	right.add_theme_constant_override("separation", 5)
	add_child(right)

	# 오늘의 출근 카드
	var card := PanelContainer.new()
	right.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 2)
	card.add_child(cv)
	var ct := Label.new()
	ct.text = "오늘의 출근길"
	ct.add_theme_color_override("font_color", LedStyle.AMBER)
	cv.add_child(ct)
	_card = Label.new()
	_card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card.custom_minimum_size = Vector2(316, 0)
	cv.add_child(_card)
	_mod = Label.new()
	_mod.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mod.custom_minimum_size = Vector2(316, 0)
	_mod.add_theme_color_override("font_color", Color("9fd3ff"))
	cv.add_child(_mod)

	# 가방
	var bag := PanelContainer.new()
	right.add_child(bag)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 3)
	bag.add_child(bv)
	var bt := Label.new()
	bt.text = "가방 (출근 중 Z/X/C로 사용)"
	bt.add_theme_color_override("font_color", LedStyle.AMBER)
	bv.add_child(bt)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	bv.add_child(row)
	for k in Profile.SLOT_COUNT:
		var b := Button.new()
		b.custom_minimum_size = Vector2(102, 22)
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_open_slot_menu.bind(k))
		row.add_child(b)
		_slot_buttons.append(b)
	var hint := Label.new()
	hint.text = "칸을 눌러 가진 아이템을 넣는다. 착용형은 챙기기만 해도 효과."
	hint.add_theme_color_override("font_color", DIM)
	hint.add_theme_font_size_override("font_size", 10)
	bv.add_child(hint)
	_slot_menu = PopupMenu.new()
	_slot_menu.id_pressed.connect(_on_slot_menu)
	add_child(_slot_menu)

	# 버튼
	var go := Button.new()
	go.text = "출근하기"
	go.custom_minimum_size = Vector2(0, 30)
	go.add_theme_color_override("font_color", LedStyle.GREEN)
	go.pressed.connect(_go)
	right.add_child(go)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 4)
	right.add_child(row2)
	var shop_b := Button.new()
	shop_b.text = "상점"
	shop_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_b.pressed.connect(_open_shop)
	row2.add_child(shop_b)
	var back := Button.new()
	back.text = "타이틀로"
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(TITLE_SCENE))
	row2.add_child(back)

	_build_shop()


func _build_shop() -> void:
	_shop = PanelContainer.new()
	_shop.visible = false
	_shop.position = Vector2(20, 14)
	_shop.size = Vector2(600, 332)
	add_child(_shop)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_shop.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := Label.new()
	title.text = "역 앞 편의점 & 수상한 잡화점"
	title.add_theme_color_override("font_color", LedStyle.AMBER)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_shop_coins = Label.new()
	_shop_coins.add_theme_color_override("font_color", LedStyle.AMBER)
	head.add_child(_shop_coins)
	var close := Button.new()
	close.text = "닫기"
	close.pressed.connect(func() -> void: _shop.hide())
	head.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(588, 296)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_shop_list = VBoxContainer.new()
	_shop_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_list.add_theme_constant_override("separation", 3)
	scroll.add_child(_shop_list)


func _refresh() -> void:
	var left := Profile.PROMOTE_EVERY - profile.wins
	_info.text = "출근 %d일차 · %s%s" % [profile.day, profile.rank_name(),
			"" if profile.is_top_rank() else "  (승진까지 출근 성공 %d번)" % left]
	_coins.text = "진상 도감 %d/10 · 아군 %d · %d 코인" % [profile.dex.size(), profile.allies.size(), profile.coins]
	if not profile.dex_title().is_empty():
		_info.text += "  [칭호: %s]" % profile.dex_title()
	var diff_name: String = GameSession.DIFFICULTY_NAMES[_today["difficulty"]]
	var idx: int = _today["mission_index"]
	if idx >= 0:
		var m: Dictionary = Game.missions[idx]
		_card.text = "%s → %s\n%s 출발 · 난이도 %s\n%s" % [
			Game.network.station_name(m.get("start", "")), Game.network.station_name(m.get("destination", "")),
			m.get("start_time", ""), diff_name, m.get("description", "")]
	else:
		_card.text = "새 지사로 발령! 처음 보는 노선\n출발역·회사는 출근길에 공개 · 난이도 %s\n휴대전화 노선도(Tab → 3)로 길을 찾자." % diff_name
	var mod: Dictionary = _today["mod"]
	_mod.text = "오늘의 변수: %s — %s" % [mod["name"], mod["desc"]]
	for k in Profile.SLOT_COUNT:
		var id := profile.slots[k]
		var b := _slot_buttons[k]
		if id.is_empty():
			b.text = "%s: 빈 칸" % Profile.SLOT_KEYS[k]
			b.tooltip_text = ""
		else:
			var it := profile.item(id)
			b.text = "%s: %s" % [Profile.SLOT_KEYS[k], it.get("short", it.get("name", id))]
			b.tooltip_text = "%s\n%s" % [it.get("name", ""), it.get("desc", "")]
		b.clip_text = false
		UiFit.fit_button(b, b.custom_minimum_size.x - 8.0)
	if _shop.visible:
		_fill_shop()


# ── 가방 ───────────────────────────────────────────────────

func _open_slot_menu(slot: int) -> void:
	_menu_slot = slot
	_slot_menu.clear()
	_slot_menu.add_item("비우기", 0)
	var n := 1
	for it in profile.items:
		var id: String = it["id"]
		var free := profile.free_count(id) + (1 if profile.slots[slot] == id else 0)
		if profile.count(id) <= 0:
			continue
		_slot_menu.add_item("%s (가진 것 %d)" % [it["name"], profile.count(id)], n)
		_slot_menu.set_item_metadata(_slot_menu.get_item_index(n), id)
		_slot_menu.set_item_disabled(_slot_menu.get_item_index(n), free <= 0)
		n += 1
	if n == 1:
		_slot_menu.add_item("(가진 아이템이 없다 — 상점에서 사자)", 99)
		_slot_menu.set_item_disabled(_slot_menu.get_item_index(99), true)
	var b := _slot_buttons[slot]
	_slot_menu.popup(Rect2i(Vector2i(b.global_position + Vector2(0, b.size.y)), Vector2i(160, 0)))


func _on_slot_menu(item_id: int) -> void:
	if _menu_slot < 0:
		return
	if item_id == 0:
		profile.equip(_menu_slot, "")
	else:
		var meta: Variant = _slot_menu.get_item_metadata(_slot_menu.get_item_index(item_id))
		profile.equip(_menu_slot, str(meta))
	profile.save()
	_refresh()


# ── 상점 ───────────────────────────────────────────────────

func _open_shop() -> void:
	_fill_shop()
	_shop.show()


func _fill_shop() -> void:
	_shop_coins.text = "%d 코인  " % profile.coins
	for c in _shop_list.get_children():
		_shop_list.remove_child(c)
		c.queue_free()
	for kind: String in ["basic", "funny"]:
		var sec := Label.new()
		sec.text = "■ 편의점 (간단하고 저렴)" if kind == "basic" else "■ 수상한 잡화점 (비싸지만 병맛)"
		sec.add_theme_color_override("font_color", Color("9fd3ff"))
		_shop_list.add_child(sec)
		for it in profile.items:
			if it.get("kind", "") != kind:
				continue
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			_shop_list.add_child(row)
			var info := Label.new()
			var use_text := "착용형" if it.get("use", "") == "passive" else "사용형"
			info.text = "%s  [%s · 가진 것 %d]\n  %s" % [it["name"], use_text, profile.count(it["id"]), it.get("desc", "")]
			info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info.custom_minimum_size = Vector2(470, 0)
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(info)
			var buy := Button.new()
			buy.text = "%d 코인" % int(it["price"])
			buy.custom_minimum_size = Vector2(84, 22)
			buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			buy.disabled = profile.coins < int(it["price"])
			buy.pressed.connect(_buy.bind(str(it["id"])))
			row.add_child(buy)


func _buy(id: String) -> void:
	if profile.buy(id):
		# 빈 칸이 있으면 바로 챙긴다
		for k in Profile.SLOT_COUNT:
			if profile.slots[k].is_empty():
				profile.equip(k, id)
				break
		profile.save()
	_refresh()


func _go() -> void:
	# 시간표를 만드는 데 1~3초 걸린다: 먼저 안내를 띄우고 다음 프레임에 시작
	var cover := ColorRect.new()
	cover.color = Color(0, 0, 0, 0.85)
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	var l := Label.new()
	l.text = "출근 준비 중… (오늘 시간표를 확인하는 중)"
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cover.add_child(l)
	add_child(cover)
	await get_tree().process_frame
	await get_tree().process_frame
	Game.start_today()
	get_tree().change_scene_to_file(MAIN_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _shop.visible:
		_shop.hide()
		get_viewport().set_input_as_handled()


# ── 자취방 그림 ────────────────────────────────────────────

func _draw() -> void:
	draw_rect(Rect2(0, 0, size.x, size.y), Color("101318"))
	var room := Rect2(8, 28, PANEL_X - 18, 318)
	var floor_y := room.end.y - 60.0
	draw_rect(Rect2(room.position, Vector2(room.size.x, floor_y - room.position.y)), Color("c9b89a"))
	draw_rect(Rect2(room.position.x, floor_y, room.size.x, room.end.y - floor_y), Color("7a5c3e"))
	for k in range(int(room.position.x), int(room.end.x), 24):
		draw_rect(Rect2(k, floor_y, 1, room.end.y - floor_y), Color("6a4f35"))
	# 창문: 이른 아침 하늘
	var win := Rect2(room.position.x + 20, room.position.y + 26, 110, 70)
	draw_rect(win.grow(3), Color("e8e2d4"))
	var sky := Color("1b2540").lerp(Color("f2a65a"), 0.55 + 0.05 * sin(_t * 0.5))
	draw_rect(win, sky)
	for k in 6:
		var bh := 14.0 + float((k * 37) % 23)
		draw_rect(Rect2(win.position.x + k * 19, win.end.y - bh, 16, bh), Color("2b2f3a"))
	draw_rect(Rect2(win.position.x + win.size.x * 0.5 - 1, win.position.y, 2, win.size.y), Color("e8e2d4"))
	# 벽시계
	var cc := Vector2(room.end.x - 46, room.position.y + 44)
	draw_circle(cc, 15, Color("f5f5f0"))
	draw_arc(cc, 15, 0, TAU, 24, Color("333333"), 2)
	draw_line(cc, cc + Vector2(0, -10), Color("222222"), 2)
	var a := _t * 2.0
	draw_line(cc, cc + Vector2(sin(a), -cos(a)) * 12.0, Color("d7263d"), 1)
	# 침대
	draw_rect(Rect2(room.position.x + 12, floor_y - 30, 120, 30), Color("4a6fa5"))
	draw_rect(Rect2(room.position.x + 12, floor_y - 38, 26, 12), Color("f0f0f0"))
	draw_rect(Rect2(room.position.x + 40, floor_y - 34, 92, 8), Color("5b80b8"))
	# 책상과 노트북
	var desk_x := room.end.x - 110
	draw_rect(Rect2(desk_x, floor_y - 34, 96, 6), Color("8b6b4a"))
	draw_rect(Rect2(desk_x + 4, floor_y - 28, 4, 28), Color("6e5338"))
	draw_rect(Rect2(desk_x + 88, floor_y - 28, 4, 28), Color("6e5338"))
	draw_rect(Rect2(desk_x + 30, floor_y - 52, 36, 18), Color("2a2d34"))
	draw_rect(Rect2(desk_x + 33, floor_y - 49, 30, 12), Color("3d6fb6").lightened(0.2 * (0.5 + 0.5 * sin(_t * 3.0))))
	# 현관문과 가방
	draw_rect(Rect2(room.position.x + 150, floor_y - 96, 40, 96), Color("6b4a32"))
	draw_circle(Vector2(room.position.x + 184, floor_y - 48), 2, Color("e0c060"))
	# 나 (출근 준비 중)
	_me.draw(self, Vector2(room.position.x + 220, floor_y + 34), false, 3)
	var font := get_theme_default_font()
	draw_string(font, Vector2(room.position.x, room.end.y - 8), "오늘도 지옥철이 기다린다…", HORIZONTAL_ALIGNMENT_CENTER, room.size.x, 12, Color(1, 1, 1, 0.85))
