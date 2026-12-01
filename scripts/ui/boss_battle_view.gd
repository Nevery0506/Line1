class_name BossBattleView
extends Control
## 진상 대전 화면. BossBattle(규칙)이 돌려주는 "연출 단계"를 차례로 재생한다.
##   등장: 출입문 와이프 → LED 경고 자막 → 보스 컷인
##   대전: 보스 이름표(인내심·기세·페이즈) · 내 상태(멘탈·체면·졸음) · 턴·시간 · 관중 줄 · 대사창(타이핑) · 명령창
##   연출: 히트스톱, 화면 흔들기, 숫자 팝업, 입자(토시 폭우·음파·가방·안개·깃털·인파 등), 페이즈 배너, 퇴장
##   결과: 승리(안내방송 패러디·등급 도장·도감 카드) / 패배(영혼 빠지기·흑역사 일기)
## 보스 외형은 bosses.json의 look으로 도트를 그린다. look.sprite에 텍스처 경로를 넣으면 그 그림을 쓴다.

signal closed(result: Dictionary)

enum Mode { INTRO, MENU, SKILLS, ITEMS, TALK, QUIZ, PLAY, RESULT }

const INK := Color("1b1f27")
const PANEL := Color(0.05, 0.06, 0.08, 0.92)
const EDGE := Color("5a6070")
const AMBER := Color("ffb000")
const GREEN := Color("3dff6e")
const RED := Color("ff3b30")
const DIM := Color("8c94a0")
const TYPE_COL := { "영업형": Color("e67e22"), "소음형": Color("e74c3c"), "영역형": Color("3498db"), "어르신형": Color("8e44ad") }
const TYPE_SPEED := 45.0          ## 대사 타이핑 (글자/초)
const INTRO_SEC := 2.6
const TALK_KINDS := ["E", "WASD", "LR"]

var session: GameSession
var battle: BossBattle
var mode: int = Mode.INTRO
var cursor: int = 0
var _t := 0.0
var _intro_t := 0.0
var _queue: Array[Dictionary] = []
var _cur: Dictionary = {}
var _typed := 0.0
var _hitstop := 0.0
var _shake := 0.0
var _flash := 0.0
var _flash_col := Color.WHITE
var _banner := ""
var _banner_t := 0.0
var _particles: Array[Dictionary] = []
var _popups: Array[Dictionary] = []
var _boss_off := Vector2.ZERO     ## 돌진·넉백
var _boss_alpha := 1.0
var _exit := ""                   ## 퇴장 연출 종류
var _exit_t := 0.0
var _soul_t := -1.0
var _shown_patience := 100.0
var _shown_mental := 100.0
var _talk: Dictionary = {}        ## 말빨 미니게임 { kind, need, got, until, seq, idx, last }
var _result: Dictionary = {}
var _result_t := 0.0
var _boss_person := Person.new(777)
var _me := Person.new(424242)
var _minion_person := Person.new(31337)
var _audience: Array[Person] = []
var _aud_icon := ""
var _aud_t := 0.0
var _feather_spots: Array[Vector2] = []
var _sprite: Texture2D = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_me.is_player = true
	_me.show_marker = false
	for k in 6:
		var p := Person.new(1000 + k * 37)
		_audience.append(p)


func start(s: GameSession, b: BossBattle) -> void:
	session = s
	battle = b
	mode = Mode.INTRO
	_intro_t = 0.0
	_queue.clear()
	_cur = {}
	_particles.clear()
	_popups.clear()
	_exit = ""
	_soul_t = -1.0
	_boss_alpha = 1.0
	_boss_off = Vector2.ZERO
	_result = {}
	_shown_patience = battle.patience
	_shown_mental = battle.mental()
	var look: Dictionary = battle.boss.get("look", {})
	_boss_person = Person.new(hash(battle.boss.get("id", "")))
	_boss_person.facing = -1
	if look.has("top"):
		_boss_person.custom_top = Color(str(look["top"]))
	_boss_person.elder = bool(look.get("elder", false))
	_boss_person.act = "pigeon" if look.get("pigeon", false) else str(look.get("act", ""))
	_sprite = null
	var sp := str(look.get("sprite", ""))
	if not sp.is_empty() and ResourceLoader.exists(sp):
		_sprite = load(sp)
	visible = true


# ── 입력 (main.gd가 넘겨준다) ──────────────────────────────

func handle_key(key: Key) -> void:
	match mode:
		Mode.INTRO:
			if key in [KEY_SPACE, KEY_ENTER, KEY_E]:
				_intro_t = INTRO_SEC
		Mode.PLAY:
			if key in [KEY_SPACE, KEY_ENTER, KEY_E]:
				if _typed < _cur_text().length():
					_typed = 999.0
				else:
					_next_step()
		Mode.MENU:
			_menu_key(key)
		Mode.SKILLS:
			var sks := battle.skills()
			if key >= KEY_1 and key < KEY_1 + sks.size():
				_play(battle.use_skill(sks[key - KEY_1]["id"]))
			elif key in [KEY_ESCAPE, KEY_BACKSPACE, KEY_Q]:
				mode = Mode.MENU
		Mode.ITEMS:
			var idx := [KEY_Z, KEY_X, KEY_C, KEY_1, KEY_2, KEY_3].find(key)
			if idx >= 0:
				_play(battle.use_item(idx % 3))
			elif key in [KEY_ESCAPE, KEY_BACKSPACE, KEY_Q]:
				mode = Mode.MENU
		Mode.QUIZ:
			if key >= KEY_1 and key <= KEY_3:
				_play(battle.answer_quiz(key - KEY_1))
		Mode.TALK:
			_talk_key(key)
		Mode.RESULT:
			if _result_t > 0.8 and key in [KEY_ENTER, KEY_SPACE, KEY_E, KEY_R]:
				visible = false
				closed.emit(_result)


func _commands() -> Array[String]:
	var out: Array[String] = []
	for c: String in battle.order:
		out.append(c)
	if not battle.minion.is_empty():
		out.append("둘이 싸우게 두기")
	return out


func _menu_key(key: Key) -> void:
	var cmds := _commands()
	if key == KEY_UP or key == KEY_W:
		cursor = posmod(cursor - 2, cmds.size())
	elif key == KEY_DOWN or key == KEY_S:
		cursor = posmod(cursor + 2, cmds.size())
	elif key == KEY_LEFT or key == KEY_A:
		cursor = posmod(cursor - 1, cmds.size())
	elif key == KEY_RIGHT or key == KEY_D:
		cursor = posmod(cursor + 1, cmds.size())
	elif key >= KEY_1 and key < KEY_1 + cmds.size():
		cursor = key - KEY_1
		_choose(cmds[cursor])
	elif key in [KEY_E, KEY_ENTER, KEY_SPACE]:
		_choose(cmds[cursor])


func _choose(cmd: String) -> void:
	match cmd:
		"대응":
			mode = Mode.SKILLS
		"아이템":
			mode = Mode.ITEMS
		"말빨":
			_start_talk()
		"도망":
			_play(battle.flee())
		"둘이 싸우게 두기":
			_play(battle.let_them_fight())


# ── 말빨 미니게임 (기존 미니게임 조작) ─────────────────────

func _start_talk() -> void:
	var kind: String = TALK_KINDS[randi() % TALK_KINDS.size()]
	_talk = { "kind": kind, "got": 0, "until": _t + 2.6, "idx": 0, "last": -1 }
	match kind:
		"E":
			_talk["need"] = 12
		"LR":
			_talk["need"] = 10
		"WASD":
			var seq: Array[String] = []
			for k in 4:
				seq.append(["W", "A", "S", "D"][randi() % 4])
			_talk["seq"] = seq
			_talk["need"] = 4
			_talk["until"] = _t + 3.0
	mode = Mode.TALK


func _talk_key(key: Key) -> void:
	match str(_talk["kind"]):
		"E":
			if key == KEY_E:
				_talk["got"] = int(_talk["got"]) + 1
		"LR":
			if key == KEY_LEFT or key == KEY_RIGHT:
				var side := 0 if key == KEY_LEFT else 1
				if side != int(_talk["last"]):
					_talk["got"] = int(_talk["got"]) + 1
					_talk["last"] = side
		"WASD":
			if key in [KEY_W, KEY_A, KEY_S, KEY_D]:
				var want: String = (_talk["seq"] as Array)[int(_talk["idx"])]
				if OS.get_keycode_string(key) == want:
					_talk["idx"] = int(_talk["idx"]) + 1
					_talk["got"] = _talk["idx"]
				else:
					_end_talk(false)
					return
	if int(_talk["got"]) >= int(_talk["need"]):
		_end_talk(true)


func _end_talk(ok: bool) -> void:
	_talk = {}
	_play(battle.talk(ok))


# ── 연출 재생 ──────────────────────────────────────────────

func _play(steps: Array[Dictionary]) -> void:
	if steps.is_empty():
		return
	_queue = steps.duplicate()
	mode = Mode.PLAY
	_next_step()


func _cur_text() -> String:
	return str(_cur.get("text", ""))


func _next_step() -> void:
	while not _queue.is_empty():
		_cur = _queue.pop_front()
		_typed = 0.0
		_fx(_cur)
		if not _cur_text().is_empty():
			return
	_cur = {}
	if battle.finished:
		_show_result()
	elif not battle.quiz.is_empty():
		mode = Mode.QUIZ
	else:
		mode = Mode.MENU
		cursor = clampi(cursor, 0, _commands().size() - 1)


func _fx(step: Dictionary) -> void:
	var fx := str(step.get("fx", ""))
	var who := str(step.get("who", ""))
	var dmg := int(step.get("dmg", 0))
	var boss_c := _boss_center()
	var me_c := Vector2(150, 220)
	if dmg > 0:
		var at := me_c if who == "me" else boss_c
		var crit := bool(step.get("crit", false))
		_popups.append({ "p": at + Vector2(randf_range(-10, 10), -40), "text": ("%d!" % dmg) if not crit else "%d 크리티컬!" % dmg,
			"col": RED if who == "me" else (AMBER if crit else Color.WHITE), "life": 1.2, "size": 24 if crit else 16 })
		_hitstop = 0.09 if not crit else 0.16
		_shake = 4.0 if who == "me" else 2.5
		if who == "boss":
			_boss_off = Vector2(14, 0)
			_flash = 0.12
			_flash_col = Color(1, 1, 1, 0.5)
		else:
			_flash = 0.18
			_flash_col = Color(1, 0.1, 0.1, 0.35)
	match fx:
		"boss_move":
			_boss_off = Vector2(-40, 6)
		"phase":
			_banner = step.get("text", "")
			_banner_t = 1.4
			_flash = 0.3
			_flash_col = Color(1, 1, 1, 0.8)
			_burst(boss_c, "spark", 24, AMBER)
		"crit", "flash":
			_flash = 0.2
			_flash_col = Color(1, 0.95, 0.6, 0.6)
			_burst(boss_c, "spark", 18, AMBER)
		"miss":
			_popups.append({ "p": boss_c + Vector2(0, -60), "text": "MISS", "col": DIM, "life": 1.0, "size": 16 })
		"shake", "wake":
			_shake = 7.0
			if fx == "wake":
				_burst(boss_c + Vector2(0, -70), "text", 3, RED, "!")
		"dark":
			_flash = 0.6
			_flash_col = Color(0, 0, 0, 0.85)
		"heat":
			_flash = 0.5
			_flash_col = Color(1, 0.5, 0.1, 0.3)
		"red":
			_flash = 0.4
			_flash_col = Color(1, 0, 0, 0.25)
		"whoosh":
			for k in 14:
				_particles.append({ "p": Vector2(-20, randf_range(40, 260)), "v": Vector2(randf_range(700, 1000), 0), "life": 0.6, "max": 0.6, "kind": "streak", "col": Color(1, 1, 1, 0.7) })
		"toshi_rain", "toshi":
			for k in 40:
				_particles.append({ "p": Vector2(randf_range(0, size.x), randf_range(-200, 0)), "v": Vector2(randf_range(-20, 20), randf_range(180, 300)), "life": 1.8, "max": 1.8, "kind": "sleeve", "col": Color("6a8f3c").lerp(Color("c9c4b8"), randf()) })
		"sound_wave", "sound", "notes":
			for k in 4:
				_particles.append({ "p": boss_c if fx != "notes" else me_c, "v": Vector2.ZERO, "life": 0.6 + k * 0.2, "max": 0.6 + k * 0.2, "kind": "ring", "col": Color(1, 0.5, 0.3, 0.8) })
			_burst(boss_c + Vector2(20, -60), "text", 5, AMBER, "♪")
		"bags":
			for k in 10:
				_particles.append({ "p": boss_c + Vector2(randf_range(-60, 40), 60), "v": Vector2(randf_range(-260, -120), randf_range(-160, -40)), "life": 1.2, "max": 1.2, "kind": "bag", "col": [Color("5a3c28"), Color("3c5078"), Color("822828"), Color("286e46")][k % 4], "grav": 380.0 })
		"fog":
			for k in 26:
				_particles.append({ "p": boss_c + Vector2(randf_range(-40, 40), randf_range(-40, 20)), "v": Vector2(randf_range(-220, -40), randf_range(-40, 40)), "life": 2.0, "max": 2.0, "kind": "puff", "col": Color(0.6, 0.35, 0.9, 0.35) })
		"garlic":
			for k in 26:
				_particles.append({ "p": me_c + Vector2(randf_range(-20, 20), randf_range(-60, 0)), "v": Vector2(randf_range(120, 300), randf_range(-60, 20)), "life": 1.6, "max": 1.6, "kind": "puff", "col": Color(0.6, 0.85, 0.3, 0.4) })
		"feathers":
			for k in 30:
				_particles.append({ "p": boss_c + Vector2(randf_range(-30, 30), -40), "v": Vector2(randf_range(-300, 60), randf_range(-120, 120)), "life": 1.8, "max": 1.8, "kind": "feather", "col": Color(0.92, 0.92, 0.95) })
		"question", "quiz":
			_burst(boss_c + Vector2(0, -50), "text", 8, Color("9fd3ff"), "?")
		"wave", "crowd":
			for k in 24:
				_particles.append({ "p": Vector2(size.x + randf_range(0, 200), randf_range(150, 300)), "v": Vector2(randf_range(-520, -380), 0), "life": 1.6, "max": 1.6, "kind": "head", "col": Color("2b2f3a") })
			_shake = 5.0
		"afterimage":
			_boss_off = Vector2(-60, 0)
		"allies":
			_burst(me_c + Vector2(40, -40), "text", 4, GREEN, "★")
		"heart":
			_burst(boss_c + Vector2(0, -60), "text", 5, Color("ff6b9a"), "♥")
		"cry":
			_burst(boss_c + Vector2(0, -40), "text", 6, Color("6fb3e8"), "ㅠ")
		"call":
			_flash = 0.2
			_flash_col = Color(1, 0.3, 0.3, 0.3)
		"coin":
			_burst(me_c + Vector2(0, -60), "text", 8, AMBER, "₩")
		"stamp":
			_popups.append({ "p": boss_c + Vector2(-20, -30), "text": "반려", "col": RED, "life": 1.3, "size": 24 })
		"beer":
			_burst(boss_c + Vector2(0, -50), "text", 4, AMBER, "🍺" if false else "건배")
		"chart":
			_burst(me_c + Vector2(30, -70), "text", 4, Color("9fd3ff"), "▮")
		"zzz":
			_burst(me_c + Vector2(10, -80), "text", 3, Color("9b6dff"), "Z")
		"shrug", "bow", "dash", "skill", "talk", "item", "heal", "sneak", "wall", "door", "led", "fight":
			_burst(me_c + Vector2(30, -60), "spark", 8, Color(1, 1, 1, 0.8))
		"aud_clap":
			_aud_icon = "짝짝"
			_aud_t = 1.4
		"aud_candy":
			_aud_icon = "사탕"
			_aud_t = 1.4
		"aud_rec":
			_aud_icon = "●REC"
			_aud_t = 1.6
		"aud_hero":
			_aud_icon = "정의!"
			_aud_t = 1.4
			_burst(boss_c, "spark", 16, Color("9fd3ff"))
		"boss_exit":
			var look: Dictionary = battle.boss.get("look", {})
			_exit = "fly" if look.get("pigeon", false) else ("train" if look.get("train", false) else ("roll" if str(look.get("fx", "")) == "bags" else ("fade" if str(look.get("fx", "")) == "fog" else "walk")))
			_exit_t = 0.0
		"soul":
			_soul_t = 0.0


func _burst(at: Vector2, kind: String, n: int, col: Color, text: String = "") -> void:
	for k in n:
		_particles.append({ "p": at, "v": Vector2(randf_range(-140, 140), randf_range(-180, -40)), "life": 0.9, "max": 0.9,
			"kind": kind, "col": col, "text": text, "grav": 240.0 })


func _show_result() -> void:
	_result = battle.result.duplicate()
	mode = Mode.RESULT
	_result_t = 0.0


# ── 진행 ───────────────────────────────────────────────────

func _process(delta: float) -> void:
	if not visible or battle == null:
		return
	_t += delta
	if _hitstop > 0.0:
		_hitstop -= delta
		queue_redraw()
		return
	if mode == Mode.INTRO:
		_intro_t += delta
		if _intro_t >= INTRO_SEC:
			_play([{ "text": "%s이(가) 나타났다! \"%s\"" % [battle.boss.get("name", ""), battle.boss.get("intro", "")], "fx": "" }])
	if mode == Mode.PLAY and _typed < _cur_text().length():
		_typed += delta * TYPE_SPEED
	if mode == Mode.TALK and not _talk.is_empty() and _t >= float(_talk["until"]):
		_end_talk(false)
	if mode == Mode.RESULT:
		_result_t += delta
	_shake = maxf(0.0, _shake - delta * 18.0)
	_flash = maxf(0.0, _flash - delta)
	_banner_t = maxf(0.0, _banner_t - delta)
	_aud_t = maxf(0.0, _aud_t - delta)
	_boss_off = _boss_off.lerp(Vector2.ZERO, clampf(delta * 8.0, 0.0, 1.0))
	_shown_patience = move_toward(_shown_patience, battle.patience, delta * 80.0)
	_shown_mental = move_toward(_shown_mental, battle.mental(), delta * 60.0)
	if _exit != "":
		_exit_t += delta
	if _soul_t >= 0.0:
		_soul_t += delta
	for p in _particles:
		p["life"] = float(p["life"]) - delta
		p["v"] = (p["v"] as Vector2) + Vector2(0, float(p.get("grav", 0.0)) * delta)
		p["p"] = (p["p"] as Vector2) + (p["v"] as Vector2) * delta
	_particles = _particles.filter(func(p: Dictionary) -> bool: return float(p["life"]) > 0.0)
	for p in _popups:
		p["life"] = float(p["life"]) - delta
		p["p"] = (p["p"] as Vector2) + Vector2(0, -30 * delta)
	_popups = _popups.filter(func(p: Dictionary) -> bool: return float(p["life"]) > 0.0)
	_boss_person.anim_t += delta * 6.0
	_minion_person.anim_t += delta * 6.0
	for a in _audience:
		a.anim_t += delta * 6.0
	if battle.feathers > 0 and _feather_spots.size() != 3:
		_feather_spots = [Vector2(randf_range(0, 1), randf_range(0, 1)), Vector2(randf_range(0, 1), randf_range(0, 1)), Vector2(randf_range(0, 1), randf_range(0, 1))]
	elif battle.feathers <= 0:
		_feather_spots.clear()
	queue_redraw()


func _boss_center() -> Vector2:
	return Vector2(470, 126) + _boss_off


# ── 그리기 ─────────────────────────────────────────────────

func _draw() -> void:
	if battle == null:
		return
	var font := get_theme_default_font()
	var sh := Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake)) if _shake > 0.0 else Vector2.ZERO
	draw_set_transform(sh)
	_draw_background()
	_draw_audience(font)
	_draw_boss()
	_draw_me()
	_draw_particles(font)
	draw_set_transform(Vector2.ZERO)
	_draw_hud(font)
	_draw_bottom(font)
	for p in _popups:
		var a := clampf(float(p["life"]) / 0.4, 0.0, 1.0)
		var sz := int(p["size"])
		var tw := font.get_string_size(str(p["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		draw_string_outline(font, (p["p"] as Vector2) - Vector2(tw * 0.5, 0), str(p["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 4, Color(0, 0, 0, a))
		draw_string(font, (p["p"] as Vector2) - Vector2(tw * 0.5, 0), str(p["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(p["col"], a))
	if battle.fog > 0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.45, 0.25, 0.7, 0.18 + 0.05 * sin(_t * 2.0)))
	if _banner_t > 0.0:
		var a := clampf(_banner_t / 0.3, 0.0, 1.0)
		draw_rect(Rect2(0, 120, size.x, 44), Color(0, 0, 0, 0.75 * a))
		draw_rect(Rect2(0, 120, size.x, 3), Color(AMBER, a))
		draw_rect(Rect2(0, 161, size.x, 3), Color(AMBER, a))
		draw_string(font, Vector2(0, 150), _banner, HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, Color(1, 1, 1, a))
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(_flash_col, _flash_col.a * clampf(_flash / 0.2, 0.0, 1.0)))
	if mode == Mode.INTRO:
		_draw_intro(font)
	if mode == Mode.RESULT:
		_draw_result(font)


func _draw_background() -> void:
	var w := size.x
	var h := size.y
	var platform: bool = battle.boss.get("id", "") == "line_cutter"
	draw_rect(Rect2(0, 0, w, h), Color("2b2f3a") if platform else Color("d8dde3").darkened(0.35))
	if platform:
		draw_rect(Rect2(0, 60, w, 120), Color("121419"))
		for x in range(0, int(w), 80):
			draw_rect(Rect2(x, 60, 4, 120), Color("8f98a3"))
		draw_rect(Rect2(0, 180, w, h - 180), Color("55575d"))
		draw_rect(Rect2(0, 180, w, 3), Color("f2c230"))
		return
	for x in range(10, int(w), 160):
		draw_rect(Rect2(x, 40, 120, 70), Color("8fb8de").darkened(0.4))
		var sc := fmod(_t * 120.0, 120.0)
		draw_rect(Rect2(x + 120 - sc, 40, 2, 70), Color(0.2, 0.22, 0.26))
	draw_rect(Rect2(0, 170, w, 18), Color("3d6fb6").darkened(0.45))
	draw_rect(Rect2(0, 188, w, h - 188), Color("6b6f78").darkened(0.3))
	draw_colored_polygon(_ellipse(Vector2(470, 190), 90, 13), Color(0, 0, 0, 0.3))
	draw_colored_polygon(_ellipse(Vector2(150, 288), 95, 14), Color(0, 0, 0, 0.3))


static func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 20:
		var a := TAU * k / 20.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func _draw_audience(font: Font) -> void:
	for k in _audience.size():
		var x := 250.0 + k * 22.0
		_audience[k].draw(self, Vector2(x, 186), false, 2)
	if _aud_t > 0.0:
		var c := RED if _aud_icon.contains("REC") else AMBER
		draw_string(font, Vector2(250, 120 - 10 * sin(_aud_t * 6.0)), _aud_icon, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, c)


func _draw_boss() -> void:
	var look: Dictionary = battle.boss.get("look", {})
	var feet := Vector2(470, 188) + _boss_off + Vector2(0, roundf(sin(_t * 2.2) * 2.0))
	var a := _boss_alpha
	match _exit:
		"walk":
			feet.x += _exit_t * 260.0
		"fly":
			feet += Vector2(_exit_t * 200.0, -_exit_t * 260.0)
		"roll":
			feet.x += _exit_t * 420.0
		"train":
			feet.x += _exit_t * _exit_t * 400.0
		"fade":
			a = maxf(0.0, 1.0 - _exit_t)
	if a <= 0.0 or feet.x > size.x + 120:
		return
	# 보스별 대기 루프 효과 (뒤쪽)
	match str(look.get("fx", "")):
		"sound":
			for k in 3:
				var r := 18.0 + fmod(_t * 30.0 + k * 14.0, 42.0)
				draw_arc(feet + Vector2(24, -110), r, -0.8, 0.8, 12, Color(1, 0.5, 0.3, 0.6 * (1.0 - r / 60.0)), 2.0)
		"fog":
			for k in 5:
				draw_circle(feet + Vector2(sin(_t + k) * 40.0, -60 - k * 14), 16 + k * 3, Color(0.6, 0.35, 0.9, 0.12))
		"zzz":
			draw_string(get_theme_default_font(), feet + Vector2(30, -140 - fmod(_t * 20.0, 30.0)), "Z z", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.6, 0.45, 1.0))
		"door":
			draw_rect(Rect2(feet.x - 70, feet.y - 160, 140, 160), Color(0.7, 0.73, 0.78, 0.5))
			draw_rect(Rect2(feet.x - 2, feet.y - 160, 4, 160), Color(0.4, 0.42, 0.46))
		"afterimage":
			for k in 3:
				var ghost := Person.new(_boss_person.look)
				ghost.custom_top = _boss_person.custom_top
				ghost.facing = -1
				ghost.alpha = 0.25 - k * 0.06
				ghost.draw(self, feet + Vector2(30 + k * 26 + sin(_t * 4.0 + k) * 6.0, 0), false, 6)
		"question":
			for k in 3:
				draw_string(get_theme_default_font(), feet + Vector2(-60 + k * 40, -150 + sin(_t * 3.0 + k) * 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("9fd3ff"))
		"toshi":
			for k in 4:
				draw_rect(Rect2(feet.x - 60 + k * 32, feet.y - 150 + sin(_t * 2.0 + k) * 8, 18, 8), Color("6a8f3c").lightened(0.1 * k))
		"bags":
			var bag_n := 3 + int(battle.shield / 10.0)
			for k in bag_n:
				draw_rect(Rect2(feet.x - 80 + (k % 4) * 40, feet.y - 30 - (k / 4) * 28, 34, 26), [Color("5a3c28"), Color("3c5078"), Color("822828"), Color("286e46")][k % 4])
	if _sprite != null:
		var tex_size := _sprite.get_size() * 3.0
		draw_texture_rect(_sprite, Rect2(feet - Vector2(tex_size.x * 0.5, tex_size.y), tex_size), false, Color(1, 1, 1, a))
	elif look.get("train", false):
		_draw_train_boss(feet, a)
	elif look.get("pigeon", false):
		_draw_pigeon_boss(feet, a)
	else:
		_boss_person.alpha = a
		_boss_person.draw(self, feet, false, 6)
	if not battle.minion.is_empty():
		_minion_person.facing = -1
		_minion_person.draw(self, Vector2(568, 190) + Vector2(0, sin(_t * 3.0) * 2.0), false, 4)
	if battle.awake:
		draw_string(get_theme_default_font(), feet + Vector2(-8, -150), "!!", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, RED)
	if battle.mood == "cry":
		draw_string(get_theme_default_font(), feet + Vector2(-20, -128), "ㅠㅠ", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("6fb3e8"))


## 비둘기 왕: 커다란 비둘기 + 왕관, 고개를 까딱거린다
func _draw_pigeon_boss(feet: Vector2, a: float) -> void:
	var s := 6.0
	var bob := 1.0 if fmod(_t, 0.6) < 0.3 else 0.0
	var px := func(x: float, y: float, w: float, h: float, c: Color) -> void:
		draw_rect(Rect2(feet.x + x * s, feet.y + y * s, w * s, h * s), Color(c, a))
	var body := Color("8a8f99")
	px.call(-2, -1, 1, 1, Color("d77a4a"))       # 발
	px.call(1, -1, 1, 1, Color("d77a4a"))
	px.call(-5, -9, 10, 8, body)                 # 몸통
	px.call(-7, -7, 3, 4, body.darkened(0.2))    # 꼬리
	px.call(-3, -7, 6, 3, body.lightened(0.15))  # 날개
	px.call(2, -10, 3, 3, Color("4f7a6a"))       # 목 (초록 광택)
	px.call(2 + bob, -14, 4, 4, body)            # 머리
	px.call(4 + bob, -13, 1, 1, Color("d7263d")) # 눈
	px.call(6 + bob, -12, 2, 1, Color("c9b28a")) # 부리
	# 왕관
	var cx := feet.x + (4 + bob) * s
	var cy := feet.y - 14 * s
	draw_colored_polygon(PackedVector2Array([Vector2(cx - 14, cy), Vector2(cx - 14, cy - 16), Vector2(cx - 7, cy - 8), Vector2(cx, cy - 20), Vector2(cx + 7, cy - 8), Vector2(cx + 14, cy - 16), Vector2(cx + 14, cy)]), Color(1, 0.8, 0.1, a))


## 최종 보스 「만원 열차」: 열차 앞모습이 숨을 쉬듯 부풀었다 줄었다
func _draw_train_boss(feet: Vector2, a: float) -> void:
	var breathe := 1.0 + 0.03 * sin(_t * 2.0)
	var w := 170.0 * breathe
	var h := 150.0 * breathe
	var r := Rect2(feet.x - w * 0.5, feet.y - h, w, h)
	draw_rect(r, Color(0.78, 0.8, 0.84, a))
	draw_rect(Rect2(r.position.x, r.position.y + h * 0.62, w, 12), Color(0, 0.32, 0.64, a))
	draw_rect(Rect2(r.position.x + 14, r.position.y + 14, w - 28, 18), Color(0.05, 0.05, 0.05, a))
	draw_string(get_theme_default_font(), Vector2(r.position.x + 14, r.position.y + 28), "만원  만원  만원", HORIZONTAL_ALIGNMENT_CENTER, w - 28, 12, Color(1, 0.4, 0.2, a))
	for k in 2:
		var eye := Rect2(r.position.x + 22 + k * (w * 0.5), r.position.y + 42, w * 0.32, 38)
		draw_rect(eye, Color(0.12, 0.17, 0.27, a))
		# 창문 속 사람들 (빽빽)
		for j in 5:
			draw_rect(Rect2(eye.position.x + 4 + j * 9, eye.position.y + 14 + (j % 2) * 3, 7, 24), Color(0.95, 0.78, 0.65, a * 0.8))
	draw_rect(Rect2(r.position.x + 10, r.end.y - 14, 20, 10), Color(1, 0.9, 0.5, a))
	draw_rect(Rect2(r.end.x - 30, r.end.y - 14, 20, 10), Color(1, 0.9, 0.5, a))


func _draw_me() -> void:
	var y := 290.0
	if _soul_t >= 0.0:
		_me.draw(self, Vector2(150, y), false, 7)
		var up := _soul_t * 50.0
		for k in 3:
			draw_arc(Vector2(150, y - 150 - up - k * 18), 12 - k * 2, 0, TAU, 16, Color(0.8, 0.9, 1.0, maxf(0.0, 0.8 - _soul_t * 0.2)), 2.0)
		return
	_me.facing = 1
	_me.draw(self, Vector2(150, y), false, 7)


func _draw_particles(font: Font) -> void:
	for p in _particles:
		var a := clampf(float(p["life"]) / float(p["max"]), 0.0, 1.0)
		var c: Color = p["col"]
		c.a *= a
		var pos: Vector2 = p["p"]
		match str(p["kind"]):
			"spark":
				draw_rect(Rect2(pos, Vector2(3, 3)), c)
			"text":
				draw_string(font, pos, str(p.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, c)
			"sleeve":
				draw_rect(Rect2(pos, Vector2(16, 7)), c)
				draw_rect(Rect2(pos + Vector2(0, 2), Vector2(16, 1)), c.darkened(0.3))
			"ring":
				var rr := (1.0 - a) * 90.0 + 10.0
				draw_arc(pos, rr, 0, TAU, 24, c, 2.0)
			"bag":
				draw_rect(Rect2(pos, Vector2(22, 16)), c)
			"puff":
				draw_circle(pos, 10 + (1.0 - a) * 18.0, c)
			"feather":
				draw_rect(Rect2(pos, Vector2(8, 3)), c)
				draw_rect(Rect2(pos + Vector2(2, 1), Vector2(6, 1)), Color(0.7, 0.7, 0.75, a))
			"head":
				draw_rect(Rect2(pos, Vector2(16, 40)), c)
				draw_rect(Rect2(pos + Vector2(2, -12), Vector2(12, 12)), Color(0.95, 0.78, 0.65, a))
			"streak":
				draw_rect(Rect2(pos, Vector2(60, 2)), c)


func _bar(x: float, y: float, w: float, h: float, frac: float, col: Color, label: String, font: Font) -> void:
	draw_rect(Rect2(x, y, w, h), Color(0.2, 0.21, 0.25))
	draw_rect(Rect2(x, y, w * clampf(frac, 0.0, 1.0), h), col)
	draw_string(font, Vector2(x - 4 - font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, y + h), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DIM)


func _panel(r: Rect2, edge: Color) -> void:
	draw_rect(r, PANEL)
	draw_rect(r, edge, false, 1.0)


func _draw_hud(font: Font) -> void:
	var b := battle.boss
	# 보스 이름표
	_panel(Rect2(10, 8, 270, 74), AMBER)
	draw_string(font, Vector2(16, 24), str(b.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
	var t := battle.boss_type()
	var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 6
	draw_rect(Rect2(16, 29, tw, 13), TYPE_COL.get(t, DIM))
	draw_string(font, Vector2(19, 40), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	var ph := battle.phase_info()
	draw_string(font, Vector2(22 + tw, 40), "페이즈 %d/%d · %s" % [battle.phase + 1, (b.get("phases", []) as Array).size(), ph.get("name", "")], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	var plabel := "인내심" if b.get("special", "") != "sneak" else "남은 어깨"
	_bar(78, 47, 160, 7, _shown_patience / battle.patience_max, Color("ff5a46"), plabel, font)
	draw_string(font, Vector2(242, 55), "%d%%" % int(100.0 * battle.patience / battle.patience_max), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	var mcol := AMBER if battle.momentum < 80.0 or fmod(_t, 0.4) < 0.2 else RED
	_bar(78, 64, 160, 5, battle.momentum / 100.0, mcol, "기세", font)
	if battle.shield > 0.0:
		draw_string(font, Vector2(242, 70), "방어 %d" % int(battle.shield), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("9fd3ff"))
	# 턴·시간
	_panel(Rect2(290, 8, 340, 16), EDGE)
	var clock := GameClock.format_hhmm(session.clock.time_sec) if session != null else "--:--"
	var left := GameClock.format_duration(session.time_left()) if session != null else ""
	draw_string(font, Vector2(296, 21), "턴 %d · 한 턴 +20~30초 · %s · 남은 %s" % [battle.turn + 1, clock, left], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	var y := 28.0
	if battle.turns_left > 0:
		_panel(Rect2(290, y, 340, 16), RED)
		draw_string(font, Vector2(296, y + 13), "문 닫힘까지 %d턴! (그 전에 이겨야 내릴 수 있다)" % battle.turns_left, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
		y += 19
	if not battle.event.is_empty():
		_panel(Rect2(290, y, 340, 16), RED)
		draw_string(font, Vector2(296, y + 13), "! %s" % battle.event.get("name", ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
		y += 19
	if b.get("special", "") == "sneak":
		_panel(Rect2(290, y, 340, 16), Color("9b6dff"))
		draw_string(font, Vector2(296, y + 13), "빠져나간 정도 %d%% %s" % [int(minf(100.0, battle.sneak)), "· 각성!!" if battle.awake else "· 공격하면 깬다"], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	# 2:1
	if not battle.minion.is_empty():
		_panel(Rect2(520, 82, 110, 18), RED)
		draw_string(font, Vector2(526, 95), "+ %s" % battle.minion["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, RED)
	# 내 상태
	_panel(Rect2(372, 194, 258, 74), Color("00a84d"))
	var rank_name: String = Profile.RANKS[clampi(battle.rank, 0, Profile.RANKS.size() - 1)]
	draw_string(font, Vector2(378, 208), "나 · %s" % rank_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GREEN)
	_bar(430, 216, 150, 6, _shown_mental / 100.0, GREEN, "멘탈", font)
	draw_string(font, Vector2(586, 223), "%d" % int(battle.mental()), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	_bar(430, 232, 150, 5, battle.face / 100.0, Color("78c8ff"), "체면", font)
	_bar(430, 248, 150, 5, battle.drowsiness() / 100.0, Color("9b6dff"), "졸음", font)


func _draw_bottom(font: Font) -> void:
	# 대사창
	_panel(Rect2(6, 296, 392, 58), Color("5a6070"))
	var text := _cur_text()
	if mode == Mode.PLAY:
		var shown := text.substr(0, int(_typed))
		# 길면 작은 글꼴로 3줄까지
		var small: bool = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x > 376 * 2 - 20
		draw_multiline_string(UiFit.SMALL_FONT if small else font, Vector2(14, 312), shown, HORIZONTAL_ALIGNMENT_LEFT, 376, 10 if small else 12, 3, Color.WHITE)
		if _typed >= text.length() and fmod(_t, 0.6) < 0.4:
			draw_string(font, Vector2(380, 350), "▼", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
	elif mode == Mode.MENU:
		draw_string(font, Vector2(14, 314), "어떻게 할까?", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
		draw_string(font, Vector2(14, 332), "방향키·1~%d 고르기 · E 결정%s" % [_commands().size(), "  (명령이 뒤섞였다!)" if battle.order != BossBattle.COMMANDS else ""], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DIM)
		if not battle.talk_allowed():
			draw_string(font, Vector2(14, 348), "안내방송 중: 말빨이 통하지 않는다", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
	# 명령창
	_panel(Rect2(404, 296, 230, 58), Color("5a6070"))
	if mode == Mode.MENU:
		var cmds := _commands()
		for i in cmds.size():
			var x := 414.0 + (i % 2) * 110.0
			var yy := 314.0 + (i / 2) * 18.0
			var label := "%d %s" % [i + 1, cmds[i]]
			var col := Color.WHITE
			if cmds[i] == "도망" and not battle.can_flee():
				col = Color(0.4, 0.42, 0.48)
			if battle.fog > 0:
				label = "%d %s" % [i + 1, "???" if (i + int(_t)) % 2 == 0 else cmds[i]]
				col = Color(0.75, 0.55, 1.0)
			if i == cursor:
				draw_rect(Rect2(x - 6, yy - 12, 104, 16), Color(0.12, 0.3, 0.18))
				col = GREEN if col == Color.WHITE else col
			draw_string(font, Vector2(x, yy), ("▶" if i == cursor else " ") + label, HORIZONTAL_ALIGNMENT_LEFT, 100, 12, col)
		for fs in _feather_spots:
			var fp := Vector2(408 + fs.x * 200, 300 + fs.y * 44)
			draw_circle(fp, 14, Color(0.93, 0.93, 0.96))
			draw_circle(fp + Vector2(10, 4), 10, Color(0.88, 0.88, 0.92))
	if mode == Mode.SKILLS:
		_draw_skills(font)
	elif mode == Mode.ITEMS:
		_draw_items(font)
	elif mode == Mode.QUIZ:
		_draw_quiz(font)
	elif mode == Mode.TALK:
		_draw_talk(font)


func _draw_skills(font: Font) -> void:
	_panel(Rect2(6, 210, 628, 144), AMBER)
	draw_string(font, Vector2(14, 226), "대응 — 기술을 고르세요 (1~%d, Esc 뒤로)" % battle.skills().size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
	var sks := battle.skills()
	for i in sks.size():
		var sk: Dictionary = sks[i]
		var y := 244.0 + i * 27.0
		var mult := battle.effectiveness(sk)
		var special: bool = sk.get("id", "") == battle.boss.get("boss_skill", {}).get("id", "@")
		var eff: String = "★ 특효" if special or sk.get("id", "") == battle.boss.get("weakness", "@") else BossBattle.eff_label(mult)
		var ecol := AMBER if eff.begins_with("★") else (GREEN if mult > 1.05 else (Color("ff8c64") if mult < 0.95 else Color.WHITE))
		var left := int(battle.pp.get(sk["id"], 0))
		var col := Color.WHITE if left > 0 else Color(0.45, 0.47, 0.52)
		draw_string(font, Vector2(16, y), "%d. %s" % [i + 1, sk["name"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER if special else col)
		var rk: String = "보스 전용" if special else Profile.RANKS[clampi(int(sk.get("rank", 0)), 0, Profile.RANKS.size() - 1)]
		draw_string(font, Vector2(190, y), "[%s]" % rk, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DIM)
		draw_string(font, Vector2(16, y + 13), str(sk.get("desc", "")), HORIZONTAL_ALIGNMENT_LEFT, 500, 12, Color(0.75, 0.77, 0.82))
		draw_string(font, Vector2(470, y), eff, HORIZONTAL_ALIGNMENT_RIGHT, 100, 12, ecol)
		draw_string(font, Vector2(580, y), "%d/%d" % [left, int(sk.get("pp", 3))], HORIZONTAL_ALIGNMENT_RIGHT, 44, 12, DIM)
		var dm := int(sk.get("mental", 0))
		if dm != 0:
			draw_string(font, Vector2(470, y + 13), "멘탈 %+d" % dm, HORIZONTAL_ALIGNMENT_RIGHT, 100, 12, GREEN if dm > 0 else Color("ff8c64"))


func _draw_items(font: Font) -> void:
	_panel(Rect2(6, 250, 628, 104), Color("9fd3ff"))
	draw_string(font, Vector2(14, 266), "아이템 — Z/X/C 또는 1~3 (Esc 뒤로)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("9fd3ff"))
	if session == null:
		return
	for k in 3:
		var id := session.item_slots[k] if k < session.item_slots.size() else ""
		var y := 286.0 + k * 20.0
		var label := "비어 있음"
		var col := Color(0.45, 0.47, 0.52)
		if not id.is_empty():
			label = session.item_name(id) + (" (착용 중 · 효과 자동)" if session.is_passive(id) else "")
			col = Color.WHITE if not session.is_passive(id) else DIM
		draw_string(font, Vector2(16, y), "[%s] %s" % [Profile.SLOT_KEYS[k], label], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		if not id.is_empty():
			draw_string(font, Vector2(260, y), str(session.item_defs.get(id, {}).get("desc", "")), HORIZONTAL_ALIGNMENT_LEFT, 360, 12, Color(0.6, 0.63, 0.7))


func _draw_quiz(font: Font) -> void:
	_panel(Rect2(60, 150, 520, 120), Color("9fd3ff"))
	draw_string(font, Vector2(72, 172), "Q. %s" % battle.quiz.get("q", ""), HORIZONTAL_ALIGNMENT_LEFT, 500, 12, Color("9fd3ff"))
	var ch: Array = battle.quiz.get("choices", [])
	for i in ch.size():
		draw_string(font, Vector2(84, 198 + i * 22), "%d. %s" % [i + 1, ch[i]], HORIZONTAL_ALIGNMENT_LEFT, 480, 12, Color.WHITE)
	draw_string(font, Vector2(72, 262), "1~3으로 답하세요", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DIM)


func _draw_talk(font: Font) -> void:
	if _talk.is_empty():
		return
	_panel(Rect2(140, 140, 360, 96), AMBER)
	var kind := str(_talk["kind"])
	var title: String = { "E": "말빨! E를 연타해서 몰아붙여라", "LR": "말빨! ←/→ 번갈아 연타", "WASD": "말빨! 순서대로 눌러라" }.get(kind, "")
	draw_string(font, Vector2(150, 160), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
	if kind == "WASD":
		var seq: Array = _talk["seq"]
		for i in seq.size():
			var c := GREEN if i < int(_talk["idx"]) else Color.WHITE
			draw_string(font, Vector2(220 + i * 50, 196), "[%s]" % seq[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, c)
	var frac := float(_talk["got"]) / float(_talk["need"])
	draw_rect(Rect2(160, 206, 320, 8), Color(0.2, 0.21, 0.25))
	draw_rect(Rect2(160, 206, 320 * frac, 8), GREEN)
	var left := maxf(0.0, float(_talk["until"]) - _t)
	draw_rect(Rect2(160, 218, 320 * clampf(left / 3.0, 0.0, 1.0), 4), RED)
	draw_string(font, Vector2(150, 232), "성공하면 크리티컬!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DIM)


func _draw_intro(font: Font) -> void:
	var w := size.x
	var h := size.y
	var p := _intro_t
	# 출입문 와이프: 닫히고(0~0.5) → 경고(0.5~1.0) → 열리며 컷인(1.0~)
	var close := clampf(p / 0.5, 0.0, 1.0) if p < 1.0 else clampf(1.0 - (p - 1.0) / 0.5, 0.0, 1.0)
	var half := w * 0.5 * close
	draw_rect(Rect2(0, 0, half, h), Color("b4bac3"))
	draw_rect(Rect2(w - half, 0, half, h), Color("b4bac3"))
	draw_rect(Rect2(half - 40, 60, 24, 130), Color("23324d"))
	draw_rect(Rect2(w - half + 16, 60, 24, 130), Color("23324d"))
	if p > 0.4:
		draw_rect(Rect2(0, 12, w, 20), Color(0.05, 0, 0))
		var msg := "! 진상 출현 !  승객 여러분께서는 각별히 주의하시기 바랍니다  ! 진상 출현 !"
		var off := fmod(p * 160.0, w + 400.0)
		draw_string(font, Vector2(w - off, 27), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, RED)
	if p > 1.0:
		var slide := clampf((p - 1.0) / 0.35, 0.0, 1.0)
		var bx := lerpf(-w, 0.0, slide)
		draw_colored_polygon(PackedVector2Array([Vector2(bx, 120), Vector2(bx + w, 90), Vector2(bx + w, 240), Vector2(bx, 270)]), Color(0.08, 0.09, 0.12, 0.95))
		draw_colored_polygon(PackedVector2Array([Vector2(bx, 126), Vector2(bx + w, 96), Vector2(bx + w, 100), Vector2(bx, 130)]), AMBER)
		draw_colored_polygon(PackedVector2Array([Vector2(bx, 262), Vector2(bx + w, 232), Vector2(bx + w, 236), Vector2(bx, 266)]), AMBER)
		var b := battle.boss
		draw_string(font, Vector2(bx + 40, 150), "BOSS %d%s" % [int(b.get("no", 0)), "  · 보너스" if b.get("bonus", false) else ""], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
		draw_string(font, Vector2(bx + 40, 184), str(b.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
		var sm: Dictionary = b.get("special_move", {})
		draw_string(font, Vector2(bx + 40, 206), "[%s] 필살기: %s" % [b.get("type", ""), sm.get("name", "")], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffc878"))
		draw_string(font, Vector2(bx + 40, 224), "\"%s\"" % b.get("intro", ""), HORIZONTAL_ALIGNMENT_LEFT, 360, 12, Color(0.8, 0.82, 0.86))
		draw_string(font, Vector2(0, 340), "Space: 건너뛰기", HORIZONTAL_ALIGNMENT_CENTER, w, 12, DIM)


func _draw_result(font: Font) -> void:
	var w := size.x
	var r := _result
	var dark := 0.75 if r.get("won", false) or r.get("fled", false) else 0.45
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, minf(dark, _result_t * 2.0)))
	if r.get("won", false) or r.get("fled", false):
		draw_rect(Rect2(0, 12, w, 20), Color.BLACK)
		var ann := "승객 여러분의 협조로 진상이 하차하였습니다. 이용해 주셔서 감사합니다." if r.get("won", false) else "진상을 피해 다른 칸으로 옮겼습니다. 이용에 참고하시기 바랍니다."
		draw_string(font, Vector2(0, 27), ann, HORIZONTAL_ALIGNMENT_CENTER, w, 12, GREEN)
		_panel(Rect2(24, 44, 340, 290), AMBER)
		draw_string(font, Vector2(24, 76), "진상 대전 승리!" if r.get("won", false) else "도망쳤다…", HORIZONTAL_ALIGNMENT_CENTER, 340, 24, AMBER)
		var rows := [["걸린 턴", "%d턴" % r.get("turns", 0)], ["잃은 멘탈", "%d" % r.get("mental_lost", 0)], ["체면", "%d (촬영 %d회)" % [r.get("face", 0), r.get("recs", 0)]],
				["크리티컬 말빨", "%d회" % r.get("crits", 0)], ["관중 반응", "박수 %d · 사탕 %d" % [r.get("claps", 0), r.get("candies", 0)]]]
		for i in rows.size():
			draw_string(font, Vector2(40, 106 + i * 20), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DIM)
			draw_string(font, Vector2(200, 106 + i * 20), rows[i][1], HORIZONTAL_ALIGNMENT_RIGHT, 150, 12, Color.WHITE)
		draw_string(font, Vector2(40, 222), "보상", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
		var coins := int(r.get("coins", 0)) - int(r.get("spent", 0))
		var coin_text := "· 코인 %+d" % coins if _g().career else "· 코인: 실험 모드라 지급하지 않는다"
		draw_string(font, Vector2(40, 240), coin_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
		if not str(r.get("ally", "")).is_empty():
			draw_string(font, Vector2(40, 258), "· 아군 전향: %s이(가) 동료가 되었다!" % battle.boss.get("name", ""), HORIZONTAL_ALIGNMENT_LEFT, 320, 12, GREEN)
		draw_string(font, Vector2(40, 276), "· 진상 도감 %d / 10" % (_g().profile.dex.size() + (0 if _g().profile.dex.has(r.get("boss_id", "")) else 1)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
		if r.get("won", false):
			# 등급 도장 (크게 찍혔다가 자리 잡는다)
			var s := 1.0 + maxf(0.0, 0.6 - _result_t) * 2.0
			var c := Vector2(300, 286)
			draw_arc(c, 34 * s, 0, TAU, 32, RED, 4.0)
			draw_arc(c, 28 * s, 0, TAU, 32, RED, 1.0)
			draw_string(font, c + Vector2(-20 * s, 10 * s), str(r.get("grade", "C")), HORIZONTAL_ALIGNMENT_CENTER, 40 * s, int(24 * s), RED)
			_draw_card(font, Rect2(384, 44, 232, 290))
		draw_string(font, Vector2(0, 352), "Enter: 계속", HORIZONTAL_ALIGNMENT_CENTER, w, 12, DIM)
	else:
		# 영혼이 빠져나가는 모습은 뒤쪽 대전 화면(_draw_me)이 그린다
		draw_string(font, Vector2(40, 336), { "mental": "멘탈이 바닥났다", "door": "내릴 역을 지나쳤다", "time": "지각이다…" }.get(r.get("lost", ""), "졌다"), HORIZONTAL_ALIGNMENT_CENTER, 280, 24, RED)
		var paper := Rect2(340, 36, 280, 300)
		draw_rect(paper, Color("faf6e8"))
		draw_rect(paper, Color("967e5a"), false, 3.0)
		for y in range(int(paper.position.y) + 36, int(paper.end.y), 18):
			draw_line(Vector2(paper.position.x + 8, y), Vector2(paper.end.x - 8, y), Color("e2d8c0"))
		draw_line(Vector2(paper.position.x + 26, paper.position.y + 4), Vector2(paper.position.x + 26, paper.end.y - 4), Color("e6a0a0"))
		draw_string(font, Vector2(paper.position.x, paper.position.y + 24), "흑역사 일기 #%d" % (_g().profile.diary.size() + 1), HORIZONTAL_ALIGNMENT_CENTER, paper.size.x, 12, INK)
		var lines := str(r.get("diary", "")).split("\n")
		for i in lines.size():
			draw_string(font, Vector2(paper.position.x + 32, paper.position.y + 50 + i * 18), lines[i], HORIZONTAL_ALIGNMENT_LEFT, paper.size.x - 40, 12, INK)
		draw_string(font, Vector2(0, 352), "Enter: 계속", HORIZONTAL_ALIGNMENT_CENTER, w, 12, DIM)


## 진상 도감 카드
func _draw_card(font: Font, r: Rect2) -> void:
	var b := battle.boss
	draw_rect(r, Color("f0ecdc"))
	draw_rect(r, Color("786440"), false, 3.0)
	draw_rect(Rect2(r.position.x + 6, r.position.y + 6, r.size.x - 12, 16), Color("786440"))
	draw_string(font, Vector2(r.position.x + 10, r.position.y + 19), "진상 도감 No.%02d" % int(b.get("no", 0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	if not _g().profile.dex.has(b.get("id", "")):
		draw_string(font, Vector2(r.end.x - 40, r.position.y + 19), "NEW", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
	var pic := Rect2(r.position.x + 12, r.position.y + 28, r.size.x - 24, 110)
	draw_rect(pic, Color("c8d2de"))
	var look: Dictionary = b.get("look", {})
	if look.get("train", false):
		draw_rect(Rect2(pic.get_center().x - 40, pic.position.y + 20, 80, 80), Color(0.78, 0.8, 0.84))
		draw_rect(Rect2(pic.get_center().x - 40, pic.position.y + 70, 80, 6), Color(0, 0.32, 0.64))
	else:
		var p := Person.new(_boss_person.look)
		p.custom_top = _boss_person.custom_top
		p.elder = _boss_person.elder
		p.act = _boss_person.act
		p.facing = -1
		p.draw(self, Vector2(pic.get_center().x, pic.end.y - 6), false, 4 if not look.get("pigeon", false) else 6)
	draw_string(font, Vector2(r.position.x, r.position.y + 156), str(b.get("name", "")), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, INK)
	var t := str(b.get("type", ""))
	var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 6
	draw_rect(Rect2(r.get_center().x - tw * 0.5, r.position.y + 162, tw, 13), TYPE_COL.get(t, DIM))
	draw_string(font, Vector2(r.get_center().x - tw * 0.5 + 3, r.position.y + 173), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	var sm: Dictionary = b.get("special_move", {})
	var lines := ["필살기: %s" % sm.get("name", ""), "약점: %s" % _weak_text(), "처음 만난 날: %d일차" % _g().profile.day, "\"%s\"" % b.get("quote", "")]
	for i in lines.size():
		draw_string(font, Vector2(r.position.x + 10, r.position.y + 196 + i * 18), lines[i], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20, 12, INK)


## 전역 Game (이름 있는 클래스 안에서는 노드로 찾는다)
func _g() -> Node:
	return get_tree().root.get_node("Game")


func _weak_text() -> String:
	var b := battle.boss
	var bs: Dictionary = b.get("boss_skill", {})
	if not bs.is_empty():
		return str(bs.get("name", ""))
	if b.has("weakness_item"):
		return "아이템 (%s)" % _g().profile.item(str(b["weakness_item"])).get("name", "")
	if b.get("special", "") == "brake_win":
		return "급정거"
	return "상성 기술"
