class_name BossBattle
extends RefCounted
## 진상 대전 (턴제 보스전) 규칙. 화면과 무관해서 헤드리스로 테스트할 수 있다.
## 플레이어 행동 하나(기술·아이템·말빨·도망·퀴즈 답·둘이 싸우게 두기)마다 내 턴 → 진상 턴 → 열차 이벤트 → 관중 반응 →
## 게임 시간 20~30초 흐름 순서로 진행하고, 화면이 재생할 "연출 단계" 목록을 돌려준다.
##   단계: { "text": 대사, "fx": 효과 이름, "who": "me"/"boss"/"minion"/"all", "dmg": 숫자 팝업, "crit": bool }
## 상태값: 내 멘탈(HP, GameSession.mental 공유)·체면·졸음(GameSession.drowsiness 공유), 진상 인내심(HP)·기세.

const COMMANDS := ["대응", "아이템", "말빨", "도망"]
const TURN_MIN_SEC := 20.0
const TURN_MAX_SEC := 30.0
const EVENT_CHANCE := 0.55
const AUDIENCE_CHANCE := 0.5
const MOOD_AT := 0.3

var data: Dictionary            ## bosses.json 전체
var boss: Dictionary            ## 이 판의 보스
var session: GameSession        ## 없으면(테스트) 멘탈·졸음을 직접 갖는다
var rng := RandomNumberGenerator.new()
var rank: int = 0
var allies: Array = []          ## 아군이 된 진상 id (지원 공격)

var patience: float = 100.0
var patience_max: float = 100.0
var momentum: float = 0.0
var face: float = 100.0
var phase: int = 0
var turn: int = 0
var shield: float = 0.0
var guard_noise: int = 0        ## 이어폰: 남은 턴
var fog: int = 0                ## 보랏빛 안개: 남은 턴 (명령이 흐려지고 빗나가기 쉽다)
var feathers: int = 0           ## 깃털 폭풍: 남은 턴 (버튼이 가려진다)
var event: Dictionary = {}      ## 이번 턴 열차 이벤트 (다음 내 행동에 영향)
var order: Array = COMMANDS.duplicate()   ## 명령 순서 (터널 암전이면 뒤섞인다)
var minion: Dictionary = {}     ## 2:1 난입한 진상 { name, hp, atk }
var mood: String = ""           ## 인내심 30% 아래 변심: cry / friendly / call
var quiz: Dictionary = {}       ## 답해야 하는 퀴즈 { q, choices, answer, source }
var sneak: float = 0.0          ## 어깨 베개: 빠져나간 정도 (0~100)
var awake: bool = false
var turns_left: int = -1        ## 문 앞 장승: 문 닫히기까지 남은 턴
var pp: Dictionary = {}
var ally_bonus: float = 0.0
var finished: bool = false
var result: Dictionary = {}
var start_mental: float = 100.0
var _mental: float = 100.0      ## session이 없을 때
var _drowsy: float = 0.0
var stats := { "crits": 0, "claps": 0, "recs": 0, "candies": 0, "hits_taken": 0, "events": [] }
var log_lines: Array[String] = []   ## 흑역사 일기용 기록


func _init(all_data: Dictionary, boss_id: String, game_session: GameSession = null, seed_value: int = -1, player_rank: int = 0, ally_ids: Array = []) -> void:
	data = all_data
	session = game_session
	rank = player_rank
	allies = ally_ids
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	for b: Dictionary in data.get("bosses", []):
		if b["id"] == boss_id:
			boss = b
	patience_max = float(boss.get("hp", 100))
	patience = patience_max
	if boss.get("special", "") == "door_timer":
		turns_left = int(boss.get("turn_limit", 5))
	for sk in skills():
		pp[sk["id"]] = int(sk.get("pp", 3))
	start_mental = mental()


static func load_data(path: String = "res://data/bosses.json") -> Dictionary:
	var d: Variant = JsonUtil.read(path)
	return d if typeof(d) == TYPE_DICTIONARY else {}


# ── 상태 ───────────────────────────────────────────────────

func mental() -> float:
	return session.mental if session != null else _mental


func _set_mental(v: float) -> void:
	v = clampf(v, 0.0, 100.0)
	if session != null:
		session.mental = v
	else:
		_mental = v


func drowsiness() -> float:
	return session.drowsiness if session != null else _drowsy


func boss_type() -> String:
	return str(boss.get("type", ""))


func phase_info() -> Dictionary:
	var ph: Array = boss.get("phases", [])
	return ph[clampi(phase, 0, ph.size() - 1)] if not ph.is_empty() else {}


## 지금 쓸 수 있는 대응 기술 (직급 해금 + 보스 전용 1개). 최대 4개.
func skills() -> Array[Dictionary]:
	var unlocked: Array[Dictionary] = []
	for sk: Dictionary in data.get("skills", []):
		if int(sk.get("rank", 0)) <= rank:
			unlocked.append(sk)
	unlocked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["rank"]) > int(b["rank"]))
	var out: Array[Dictionary] = []
	var special: Dictionary = boss.get("boss_skill", {})
	var room := 3 if not special.is_empty() else 4
	# 보스마다 상황에 맞는 이름·설명 (효과는 같다)
	var flavor: Dictionary = boss.get("skill_flavor", {})
	for sk in unlocked.slice(0, room):
		var f: Dictionary = flavor.get(sk["id"], {})
		if f.is_empty():
			out.append(sk)
		else:
			var copy: Dictionary = sk.duplicate()
			copy["name"] = f.get("name", sk["name"])
			copy["desc"] = f.get("desc", sk.get("desc", ""))
			out.append(copy)
	if not special.is_empty():
		out.append(special)
	return out


func effectiveness(sk: Dictionary) -> float:
	return float((sk.get("eff", {}) as Dictionary).get(boss_type(), 1.0))


static func eff_label(mult: float) -> String:
	if mult >= 1.9:
		return "효과 굉장"
	if mult > 1.05:
		return "효과 좋음"
	if mult < 0.95:
		return "효과 별로"
	return "보통"


## 도망: 정차 중(또는 승강장)일 때만, 신호 대기 중에는 안 된다
func can_flee() -> bool:
	if event.get("id", "") == "signal":
		return false
	if session == null:
		return true
	if session.player_state == GameSession.PlayerState.ON_PLATFORM:
		return true
	if session.train == null:
		return false
	return session.train.status_at(session.clock.time_sec)["phase"] == Train.Phase.DWELLING


func talk_allowed() -> bool:
	return event.get("id", "") != "announce"


# ── 플레이어 행동 ──────────────────────────────────────────

func use_skill(id: String) -> Array[Dictionary]:
	if finished or not quiz.is_empty():
		return []
	var sk: Dictionary = {}
	for s in skills():
		if s["id"] == id:
			sk = s
	if sk.is_empty() or int(pp.get(id, 0)) <= 0:
		return [{ "text": "지금은 쓸 수 없다.", "fx": "" }]
	pp[id] = int(pp[id]) - 1
	var steps: Array[Dictionary] = [{ "text": "나의 [%s]! %s" % [sk["name"], sk.get("desc", "")], "fx": str(sk.get("fx", "skill")), "who": "me" }]
	# 고른 대응에 따라 내 멘탈도 오르내린다 (참고 버티면 회복, 맞서면 소모)
	var dm := float(sk.get("mental", 0))
	if dm != 0.0:
		_set_mental(mental() + dm)
		steps.append({ "text": "(멘탈 %+d)" % int(dm), "fx": "heal" if dm > 0.0 else "", "who": "me" })
	var sp := str(boss.get("special", ""))
	# 보스 전용 기술
	match id:
		"buy_toshi":
			steps.append({ "text": "토시를 세 켤레 샀다. \"역시 사장님 안목이 있으시네!\"", "fx": "coin" })
			return _cat(steps, _win("ally", int(sk.get("buy", 100))))
		"teach_mute":
			var qz: Dictionary = sk.get("quiz", {})
			quiz = qz.duplicate()
			quiz["source"] = "ally"
			steps.append({ "text": "퀴즈! %s" % qz.get("q", ""), "fx": "quiz" })
			return steps
		"sneak_out":
			sneak += 34.0 * (0.6 if awake else 1.0)
			patience = maxf(0.0, patience_max * (1.0 - sneak / 100.0))
			steps.append({ "text": "살금살금… 어깨에서 조금 빠져나왔다 (%d%%)" % int(minf(100.0, sneak)), "fx": "sneak" })
			if sneak >= 100.0:
				return _cat(steps, _win("sneak"))
			return _cat(steps, _enemy_and_world())
		"call_allies":
			var n := maxi(1, allies.size())
			var dmg := float(sk.get("power", 10)) * (1.0 + 0.6 * n) * rng.randf_range(0.9, 1.1)
			steps.append({ "text": "아군 %d명이 달려왔다! \"우리가 도와주마!\"" % allies.size() if not allies.is_empty() else "주변 승객들이 힘을 보탠다!", "fx": "allies" })
			steps.append_array(_hit_boss(dmg, false))
			return _cat(steps, _after_player())
	if sp == "sneak" and float(sk.get("power", 0)) > 0.0 and id != "fake_sleep":
		awake = true
		momentum = 100.0
		steps.append({ "text": "앗, 수면왕이 깼다!! \"…뭘 봐?\" (각성: 공격하면 안 됐다)", "fx": "wake", "who": "boss" })
		return _cat(steps, _enemy_and_world())
	# 일반 공격
	var mult := effectiveness(sk)
	if sk.get("guard", "") == "noise":
		guard_noise = 3
	if sk.has("momentum"):
		momentum = clampf(momentum + float(sk["momentum"]), 0.0, 100.0)
	if sk.has("ally_bonus"):
		ally_bonus += float(sk["ally_bonus"])
	if not sk.get("sure", false) and _misses():
		steps.append({ "text": "빗나갔다!%s" % (" (잔상이었다)" if sp == "dodge" else (" (안개 때문에)" if fog > 0 else " (졸려서 헛손질)")), "fx": "miss", "who": "boss" })
		return _cat(steps, _after_player())
	var dmg := float(sk.get("power", 10)) * mult * rng.randf_range(0.85, 1.15)
	if id == boss.get("weakness", "@"):
		dmg *= 1.5
		steps.append({ "text": "★ 특효! 진상이 크게 흔들린다!", "fx": "flash" })
	elif mult >= 1.9:
		steps.append({ "text": "효과가 굉장하다!", "fx": "" })
	elif mult < 0.95:
		steps.append({ "text": "별로 통하지 않는 것 같다…", "fx": "" })
	steps.append_array(_hit_boss(dmg, false))
	return _cat(steps, _after_player())


## 말빨: 미니게임(E 연타·WASD·←→) 결과. 성공하면 크리티컬.
func talk(success: bool) -> Array[Dictionary]:
	if finished or not quiz.is_empty():
		return []
	var steps: Array[Dictionary] = [{ "text": "말빨 대결!", "fx": "talk", "who": "me" }]
	if not talk_allowed():
		steps.append({ "text": "안내방송에 묻혀 아무도 못 들었다…", "fx": "led" })
		return _cat(steps, _after_player())
	if boss.get("special", "") == "sneak":
		if success:
			sneak += 20.0
			patience = maxf(0.0, patience_max * (1.0 - sneak / 100.0))
			steps.append({ "text": "속삭이듯 \"잠시만요…\" 조금 빠져나왔다 (%d%%)" % int(minf(100.0, sneak)), "fx": "sneak" })
			if sneak >= 100.0:
				return _cat(steps, _win("sneak"))
		else:
			awake = true
			momentum = 100.0
			steps.append({ "text": "목소리가 너무 컸다! 수면왕이 깼다!", "fx": "wake" })
		return _cat(steps, _enemy_and_world())
	if success:
		stats["crits"] = int(stats["crits"]) + 1
		momentum = maxf(0.0, momentum - 15.0)
		_set_mental(mental() + 3.0)
		steps.append({ "text": "크리티컬! 말문이 막힌 진상! (속이 시원하다, 멘탈 +3)", "fx": "crit" })
		steps.append_array(_hit_boss(14.0 * 2.0 * rng.randf_range(0.9, 1.1), true))
	else:
		face = maxf(0.0, face - 5.0)
		_set_mental(mental() - 4.0)
		steps.append({ "text": "말이 꼬였다… (체면 -5, 멘탈 -4)", "fx": "miss" })
		steps.append_array(_hit_boss(5.0, false))
	return _cat(steps, _after_player())


## 아이템 (휴대 가방 칸)
func use_item(slot: int) -> Array[Dictionary]:
	if finished or session == null or slot < 0 or slot >= session.item_slots.size() or not quiz.is_empty():
		return []
	var id := session.item_slots[slot]
	if id.is_empty() or session.is_passive(id):
		return [{ "text": "쓸 수 있는 아이템이 아니다.", "fx": "" }]
	session.item_slots[slot] = ""
	session.items_used.append(id)
	var steps: Array[Dictionary] = [{ "text": "%s을(를) 꺼냈다!" % session.item_name(id), "fx": "item", "who": "me" }]
	var sp := str(boss.get("special", ""))
	match id:
		"coffee":
			session.drowsiness = maxf(0.0, session.drowsiness - 50.0)
			momentum = maxf(0.0, momentum - 10.0)
			steps.append({ "text": "정신이 번쩍! 졸음 -50", "fx": "heal" })
		"gimbap":
			if sp == "gimbap_ally":
				steps.append({ "text": "삼각김밥을 나눠 주자 비둘기 왕이 고개를 숙였다…", "fx": "feathers" })
				return _cat(steps, _win("ally"))
			_set_mental(mental() + 15.0)
			steps.append({ "text": "삼각김밥 냠냠. 멘탈 +15", "fx": "heal" })
		"garlic":
			if sp == "garlic_duel":
				steps.append({ "text": "마늘 도시락 vs 향수! 냄새 대결이 시작됐다!", "fx": "garlic" })
				steps.append_array(_hit_boss(patience_max * 0.6, true))
			else:
				steps.append({ "text": "마늘 냄새에 진상도 움찔!", "fx": "garlic" })
				steps.append_array(_hit_boss(patience_max * 0.2, false))
		"recorder":
			if not boss.get("final", false) and rng.randf() < 0.45:
				steps.append({ "text": "\"이 역은 종착역입니다~\" 진상이 속아서 내렸다!", "fx": "led" })
				return _cat(steps, _win("left"))
			steps.append({ "text": "녹음기를 틀었지만 진상은 꿈쩍도 하지 않는다.", "fx": "led" })
		"whistle":
			momentum = maxf(0.0, momentum - 40.0)
			steps.append({ "text": "삐익! 비둘기 떼에 진상이 놀랐다. (기세 -40)", "fx": "feathers" })
		_:
			steps.append({ "text": "별일 없었다.", "fx": "" })
	return _cat(steps, _after_player())


## 도망 (정차 중에만, 확률)
func flee() -> Array[Dictionary]:
	if finished:
		return []
	if not can_flee():
		return [{ "text": "지금은 도망칠 수 없다! (%s)" % ("신호 대기 중" if event.get("id", "") == "signal" else "열차가 달리는 중"), "fx": "" }]
	var steps: Array[Dictionary] = [{ "text": "슬그머니 다른 칸으로…", "fx": "dash", "who": "me" }]
	if rng.randf() < 0.45 + face / 400.0:
		face = maxf(0.0, face - 10.0)
		steps.append({ "text": "도망쳤다! (체면 -10)", "fx": "" })
		finished = true
		result = _make_result(false)
		result["fled"] = true
		return steps
	steps.append({ "text": "인파에 막혀 못 빠져나갔다!", "fx": "miss" })
	return _cat(steps, _enemy_and_world())


## 2:1일 때: 둘이 싸우게 두기
func let_them_fight() -> Array[Dictionary]:
	if finished or minion.is_empty():
		return []
	var steps: Array[Dictionary] = [{ "text": "\"두 분이 먼저 정리하시죠\" 한발 물러섰다.", "fx": "", "who": "me" }]
	if rng.randf() < 0.6:
		steps.append({ "text": "진상끼리 말다툼이 붙었다!", "fx": "fight" })
		steps.append_array(_hit_boss(patience_max * 0.15, false))
		steps.append({ "text": "%s은(는) 지쳐서 내렸다." % minion["name"], "fx": "exit", "who": "minion" })
		minion = {}
		return _cat(steps, _after_player(true))
	steps.append({ "text": "둘이 한편이 되어 나를 노려본다!", "fx": "shake" })
	return _cat(steps, _enemy_and_world())


## 퀴즈 답 (보스 전용 퀴즈·질문 폭탄)
func answer_quiz(choice: int) -> Array[Dictionary]:
	if quiz.is_empty():
		return []
	var q := quiz
	quiz = {}
	var right := choice == int(q.get("answer", 0))
	var steps: Array[Dictionary] = []
	if q.get("source", "") == "ally":
		if right:
			steps.append({ "text": "정답! 소리가 쏙 줄었다. \"오, 이렇게 하는 거구먼!\"", "fx": "flash" })
			return _cat(steps, _win("ally"))
		face = maxf(0.0, face - 10.0)
		steps.append({ "text": "땡! 오히려 소리가 더 커졌다… (체면 -10)", "fx": "miss" })
		return _cat(steps, _enemy_and_world())
	if right:
		momentum = maxf(0.0, momentum - 20.0)
		steps.append({ "text": "정답! 토론가가 말문이 막혔다.", "fx": "flash" })
		steps.append_array(_hit_boss(patience_max * 0.15, true))
		return _cat(steps, _after_player())
	_set_mental(mental() - 8.0)
	steps.append({ "text": "오답… \"그것 보세요, 제 말이 맞잖아요\" (멘탈 -8)", "fx": "miss", "who": "me", "dmg": 8 })
	return _cat(steps, _after_player())


# ── 진행 ───────────────────────────────────────────────────

static func _cat(a: Array[Dictionary], b: Array[Dictionary]) -> Array[Dictionary]:
	a.append_array(b)
	return a


func _misses() -> bool:
	var miss := drowsiness() / 250.0
	if fog > 0:
		miss += 0.2
	var ph := phase_info()
	for mv: Dictionary in ph.get("moves", []):
		if mv.has("dodge"):
			miss += float(mv["dodge"])
			break
	return rng.randf() < miss


func _hit_boss(dmg: float, crit: bool) -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	if shield > 0.0:
		var absorbed := minf(shield, dmg)
		shield -= absorbed
		dmg -= absorbed
		steps.append({ "text": "가방 성벽이 막았다! (방어막 %d 남음)" % int(shield) if shield > 0.0 else "가방 성벽이 무너졌다!", "fx": "bags", "who": "boss" })
	if dmg > 0.0:
		patience = maxf(0.0, patience - dmg)
		steps.append({ "text": "", "fx": "hit", "who": "boss", "dmg": int(round(dmg)), "crit": crit })
	return steps


func _after_player(skip_minion: bool = false) -> Array[Dictionary]:
	if patience <= 0.0:
		return _win("defeat")
	return _enemy_and_world(skip_minion)


## 진상 턴 → 페이즈·변심 → 열차 이벤트 → 관중 → 시간
func _enemy_and_world(skip_minion: bool = false) -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	turn += 1
	steps.append_array(_phase_check())
	steps.append_array(_enemy_turn())
	if not minion.is_empty() and not skip_minion and not finished:
		var d := float(minion["atk"]) * rng.randf_range(0.8, 1.2)
		_set_mental(mental() - d)
		steps.append({ "text": "%s도 거든다! \"맞아요 맞아!\"" % minion["name"], "fx": "hit", "who": "me", "dmg": int(round(d)) })
	if finished:
		return steps
	# 아군 지원
	if not allies.is_empty() and rng.randf() < 0.35:
		var who: String = allies[rng.randi_range(0, allies.size() - 1)]
		steps.append({ "text": _ally_line(who), "fx": "allies" })
		steps.append_array(_hit_boss(8.0 + 4.0 * allies.size(), false))
		if patience <= 0.0:
			return _cat(steps, _win("defeat"))
	steps.append_array(_train_event())
	if finished:
		return steps
	steps.append_array(_audience())
	if patience <= 0.0 and not finished:
		return _cat(steps, _win("defeat"))
	if fog > 0:
		fog -= 1
	if feathers > 0:
		feathers -= 1
	if guard_noise > 0:
		guard_noise -= 1
	if turns_left > 0:
		turns_left -= 1
		if turns_left == 0 and not finished:
			steps.append({ "text": "삐- 삐- 문이 닫혔다! 내릴 역을 지나쳤다…", "fx": "door" })
			return _cat(steps, _lose("door"))
		steps.append({ "text": "문 닫힘까지 %d턴" % turns_left, "fx": "" })
	_advance_time()
	if session != null and session.is_finished():
		return _cat(steps, _lose("time"))
	if mental() <= 0.0:
		return _cat(steps, _lose("mental"))
	if face <= 0.0:
		face = 0.0
	return steps


func _phase_check() -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	var ph: Array = boss.get("phases", [])
	var ratio := patience / patience_max
	while phase + 1 < ph.size() and ratio <= float(ph[phase + 1]["at"]):
		phase += 1
		steps.append({ "text": "페이즈 %d: %s!" % [phase + 1, ph[phase]["name"]], "fx": "phase", "who": "boss" })
		if boss.get("final", false) and not allies.is_empty():
			steps.append({ "text": "아군들이 나타났다! \"버텨! 거의 다 왔어!\"", "fx": "allies" })
			steps.append_array(_hit_boss(12.0 * allies.size(), false))
	if mood.is_empty() and ratio < MOOD_AT and not boss.get("final", false) and boss.get("special", "") != "sneak":
		var r := rng.randf()
		if r < 0.33:
			mood = "cry"
			steps.append({ "text": "진상이 갑자기 훌쩍인다… \"나도 힘들다고…\" (공격력 반감)", "fx": "cry", "who": "boss" })
		elif r < 0.66:
			mood = "friendly"
			ally_bonus += 0.25
			steps.append({ "text": "진상이 머쓱하게 웃는다. 친해질 수 있을 것 같다?", "fx": "heart", "who": "boss" })
		else:
			mood = "call"
			minion = { "name": "동료 진상", "hp": 30.0, "atk": 5.0 }
			steps.append({ "text": "\"야, 이리 와 봐!\" 동료 진상을 불렀다! (2:1)", "fx": "call", "who": "minion" })
	return steps


func _enemy_turn() -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	var move: Dictionary
	momentum = minf(100.0, momentum + rng.randf_range(18.0, 26.0))
	if momentum >= 100.0:
		move = boss.get("special_move", {})
		momentum = 0.0
		steps.append({ "text": "필살기! [%s]" % move.get("name", ""), "fx": str(move.get("fx", "special")), "who": "boss" })
	else:
		var moves: Array = phase_info().get("moves", [])
		move = moves[rng.randi_range(0, moves.size() - 1)] if not moves.is_empty() else {}
		steps.append({ "text": "%s의 [%s]! %s" % [boss.get("name", ""), move.get("name", ""), move.get("text", "")], "fx": "boss_move", "who": "boss" })
	if move.has("shield"):
		shield += float(move["shield"])
	if move.has("fog"):
		fog = int(move["fog"])
	if move.has("feathers"):
		feathers = int(move["feathers"])
	if move.get("quiz", false):
		var pool: Array = boss.get("quiz_pool", [])
		if not pool.is_empty():
			quiz = (pool[rng.randi_range(0, pool.size() - 1)] as Dictionary).duplicate()
			quiz["source"] = "bomb"
			steps.append({ "text": "질문 폭탄! %s" % quiz["q"], "fx": "quiz" })
	var hits := int(move.get("hits", 1))
	var total := 0.0
	for k in hits:
		var d := float(boss.get("atk", 8)) * float(move.get("power", 1.0)) * rng.randf_range(0.85, 1.15)
		if move.get("noise", false) or boss_type() == "소음형":
			if guard_noise > 0 or (session != null and session.passives.has("earphone")):
				d *= 0.5
			if event.get("id", "") == "express":
				d *= 2.0
		if awake:
			d *= 2.0
		if mood == "cry":
			d *= 0.5
		if face < 30.0:
			d *= 1.2
		total += d
	_set_mental(mental() - total)
	stats["hits_taken"] = int(stats["hits_taken"]) + hits
	steps.append({ "text": "", "fx": "hurt", "who": "me", "dmg": int(round(total)) })
	if mental() <= 0.0:
		return _cat(steps, _lose("mental"))
	event = {}   # 지난 턴 이벤트 효과 끝
	order = COMMANDS.duplicate()
	return steps


func _train_event() -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	if rng.randf() > EVENT_CHANCE:
		return steps
	var ev := _pick(data.get("train_events", []))
	if ev.is_empty():
		return steps
	event = ev
	(stats["events"] as Array).append(ev["name"])
	steps.append({ "text": "[%s] %s" % [ev["name"], ev["text"]], "fx": str(ev.get("fx", "")) })
	match ev["id"]:
		"brake":
			if boss.get("special", "") == "brake_win":
				steps.append({ "text": "캐리어가 데굴데굴 굴러간다! 수호자가 허둥지둥 쫓아간다!", "fx": "bags" })
				return _cat(steps, _win("brake"))
			_set_mental(mental() - 3.0)
			patience = maxf(1.0, patience - patience_max * 0.05)
		"tunnel":
			order = COMMANDS.duplicate()
			order.shuffle()
		"rush":
			if not boss.get("final", false) and rng.randf() < 0.2:
				steps.append({ "text": "인파에 휩쓸려 진상이 내려 버렸다!", "fx": "crowd" })
				return _cat(steps, _win("left"))
			if minion.is_empty() and rng.randf() < 0.35:
				minion = { "name": "새로 탄 진상", "hp": 30.0, "atk": 5.0 }
				steps.append({ "text": "새 진상이 난입했다! (2:1)", "fx": "call", "who": "minion" })
		"aircon":
			_set_mental(mental() - 4.0)
	return steps


func _audience() -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	if rng.randf() > AUDIENCE_CHANCE:
		return steps
	var a := _pick(data.get("audience", []))
	if a.is_empty():
		return steps
	steps.append({ "text": "[관중] %s" % a["text"], "fx": "aud_" + str(a["id"]) })
	match a["id"]:
		"clap":
			face = minf(100.0, face + 8.0)
			stats["claps"] = int(stats["claps"]) + 1
		"candy":
			_set_mental(mental() + 6.0)
			stats["candies"] = int(stats["candies"]) + 1
		"rec":
			face = maxf(0.0, face - 10.0)
			stats["recs"] = int(stats["recs"]) + 1
		"hero":
			steps.append_array(_hit_boss(patience_max * 0.12, false))
	return steps


func _pick(list: Array) -> Dictionary:
	var total := 0.0
	for x: Dictionary in list:
		total += float(x.get("weight", 1))
	var r := rng.randf() * total
	for x: Dictionary in list:
		r -= float(x.get("weight", 1))
		if r <= 0.0:
			return x
	return {}


## 한 턴에 게임 시간 20~30초 (지각 압박)
func _advance_time() -> void:
	if session == null:
		return
	session.advance_game_time(roundf(rng.randf_range(TURN_MIN_SEC, TURN_MAX_SEC)))


func _ally_line(who: String) -> String:
	match who:
		"speaker_grandpa":
			return "스피커폰 할아버지: \"이놈! 내가 혼내 주마!\""
		"toshi":
			return "토시맨: \"토시 방패 받아!\""
		"pigeon_king":
			return "비둘기 왕: \"구구구!\" 비둘기 떼가 진상을 쪼았다"
		_:
			return "아군이 도와준다!"


# ── 끝 ─────────────────────────────────────────────────────

func _win(how: String, spent: int = 0) -> Array[Dictionary]:
	finished = true
	patience = 0.0 if how != "sneak" else patience
	result = _make_result(true)
	result["how"] = how
	result["spent"] = spent
	var ally: Dictionary = boss.get("ally", {})
	if how == "ally":
		result["ally"] = ally.get("id", boss.get("id", ""))
	elif not ally.is_empty() and rng.randf() < 0.1 + ally_bonus:
		result["ally"] = ally.get("id", "")
	var text := str(boss.get("defeat", "진상이 하차했다."))
	if how == "left":
		text = "진상이 다음 역에서 내렸다!"
	elif how == "ally":
		text = "%s이(가) 동료가 되었다!" % boss.get("name", "")
	return [{ "text": text, "fx": "boss_exit", "who": "boss" }]


func _lose(why: String) -> Array[Dictionary]:
	finished = true
	result = _make_result(false)
	result["lost"] = why
	var text: String = { "mental": "멘탈이 바닥났다…", "door": "내릴 역을 지나쳤다…", "time": "제한시간이 지났다… 지각이다." }.get(why, "졌다…")
	return [{ "text": text, "fx": "soul", "who": "me" }]


func _make_result(won: bool) -> Dictionary:
	var lost := maxf(0.0, start_mental - mental())
	var grade := "C"
	if won:
		if turn <= 5 and lost <= 15.0 and face >= 70.0:
			grade = "S"
		elif turn <= 8 and lost <= 30.0 and face >= 40.0:
			grade = "A"
		elif lost <= 50.0:
			grade = "B"
	var mult := { "S": 1.5, "A": 1.2, "B": 1.0, "C": 0.8 }
	return {
		"won": won, "boss_id": boss.get("id", ""), "boss_name": boss.get("name", ""), "grade": grade if won else "",
		"turns": turn, "mental_lost": int(round(lost)), "face": int(round(face)), "crits": stats["crits"],
		"claps": stats["claps"], "recs": stats["recs"], "candies": stats["candies"], "ally": "",
		"coins": int(round((100.0 + 20.0 * float(boss.get("no", 1))) * float(mult[grade]))) if won else 0,
		"diary": "" if won else diary(),
	}


## 흑역사 일기: 이 판에서 실제로 일어난 일로 쓴다
func diary() -> String:
	var lines := PackedStringArray()
	lines.append("오늘 열차에서 %s을(를) 만났다." % boss.get("name", "진상"))
	lines.append("%d턴을 버텼지만 멘탈이 무너졌다." % turn)
	var evs: Array = stats["events"]
	if not evs.is_empty():
		lines.append("하필 %s까지 겹쳤다." % ", ".join(PackedStringArray(evs.slice(0, 2))))
	if int(stats["recs"]) > 0:
		lines.append("관중 %d명이 촬영 중이었다…" % stats["recs"])
	var tip: String = { "영업형": "무시하기나 회의 화법", "소음형": "이어폰", "영역형": "내리는 척", "어르신형": "정중한 거절" }.get(boss_type(), "상성")
	lines.append("교훈: %s에게는 %s이(가) 낫다." % [boss_type(), tip])
	return "\n".join(lines)
