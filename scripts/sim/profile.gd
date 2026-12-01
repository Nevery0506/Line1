class_name Profile
extends RefCounted
## 출근 경력(저장 데이터): 날짜, 직급, 코인, 아이템 가방, 장착 슬롯.
## 출근에 성공하면 코인을 벌고 다음 날로, 지각하면 코인 없이(감봉) 같은 날을 다시 출근한다.
## 성공 PROMOTE_EVERY번마다 승진하고, 직급이 오를수록 출근길이 어려워진다(인턴·사원: 쉬움, 주임·대리: 보통, 과장부터: 가상 노선).

const RANKS := ["인턴", "사원", "주임", "대리", "과장", "차장", "부장"]
const PROMOTE_EVERY := 3
const SLOT_COUNT := 3
const START_COINS := 300
const SLOT_KEYS := ["Z", "X", "C"]

## 오늘의 변수: 날마다 하나. villain(진상 빈도 배율), incident(운행 장애 배율), drain(서서 갈 때 멘탈 감소 배율), mental(시작 멘탈 증감)
const DAY_MODS := [
	{ "id": "clear", "name": "맑음", "desc": "평범한 출근길이다.", "weight": 4 },
	{ "id": "rain", "name": "비", "desc": "우산과 젖은 옷… 서서 가면 멘탈이 더 빨리 닳는다.", "weight": 2, "drain": 1.4 },
	{ "id": "monday", "name": "월요일", "desc": "모두가 예민하다. 진상이 더 자주 나온다.", "weight": 2, "villain": 1.4 },
	{ "id": "strike", "name": "파업 예고", "desc": "운행 장애가 평소보다 잦다.", "weight": 1, "incident": 2.0 },
	{ "id": "friday", "name": "불금", "desc": "기분이 좋다. 멘탈 +10으로 시작.", "weight": 2, "mental": 10.0 },
]

var day: int = 1
var rank: int = 0
var wins: int = 0                 ## 이번 직급에서 성공한 횟수
var total_wins: int = 0
var coins: int = START_COINS
var seed_base: int = 0
var inventory: Dictionary = {}    ## item_id -> 개수
var slots: Array[String] = ["", "", ""]
var items: Array[Dictionary] = [] ## items.json
var dex: Dictionary = {}          ## 진상 도감: 보스 id -> { day, wins, best }
var allies: Array = []            ## 아군이 된 진상 id
var diary: Array = []             ## 흑역사 일기 (최근 것부터)
const GRADE_ORDER := ["C", "B", "A", "S"]
var path: String = "user://profile.cfg"


func load_items(items_path: String) -> void:
	items.clear()
	var data: Variant = JsonUtil.read(items_path)
	if typeof(data) == TYPE_DICTIONARY:
		for it: Dictionary in data.get("items", []):
			items.append(it)


func item(id: String) -> Dictionary:
	for it in items:
		if it["id"] == id:
			return it
	return {}


func rank_name() -> String:
	return RANKS[clampi(rank, 0, RANKS.size() - 1)]


func is_top_rank() -> bool:
	return rank >= RANKS.size() - 1


func difficulty() -> String:
	if rank <= 1:
		return "easy"
	if rank <= 3:
		return "normal"
	return "hard"


## 오늘의 출근: { difficulty, mission_index(-1이면 가상 노선), seed, mod }
func today(mission_count: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d" % [seed_base, day])
	var total := 0.0
	for m in DAY_MODS:
		total += float(m["weight"])
	var r := rng.randf() * total
	var mod: Dictionary = DAY_MODS[0]
	for m in DAY_MODS:
		r -= float(m["weight"])
		if r <= 0.0:
			mod = m
			break
	if day == 1:
		mod = DAY_MODS[0]
	var diff := difficulty()
	var idx := -1
	if diff != "hard" and mission_count > 0:
		idx = 0 if day == 1 else rng.randi_range(0, mission_count - 1)
	return { "difficulty": diff, "mission_index": idx, "seed": rng.randi(), "mod": mod }


# ── 상점·가방 ──────────────────────────────────────────────

func count(id: String) -> int:
	return int(inventory.get(id, 0))


func buy(id: String) -> bool:
	var it := item(id)
	if it.is_empty() or coins < int(it["price"]):
		return false
	coins -= int(it["price"])
	inventory[id] = count(id) + 1
	return true


## 슬롯에 넣을 수 있는 남은 개수 (다른 슬롯에 이미 넣은 만큼 뺀다)
func free_count(id: String) -> int:
	return count(id) - slots.count(id)


func equip(slot: int, id: String) -> bool:
	if slot < 0 or slot >= SLOT_COUNT:
		return false
	if id.is_empty():
		slots[slot] = ""
		return true
	if slots[slot] == id:
		return true
	if free_count(id) <= 0:
		return false
	slots[slot] = id
	return true


## 출근하며 쓴 아이템을 가방에서 뺀다. used: 써 버린 아이템 id 목록(챙겨 간 passive 포함)
func consume(used: Array) -> void:
	for id: String in used:
		inventory[id] = maxi(0, count(id) - 1)
		if count(id) == 0:
			inventory.erase(id)
	for k in SLOT_COUNT:
		if not slots[k].is_empty() and free_count(slots[k]) < 0:
			slots[k] = ""


# ── 출근 결과 ──────────────────────────────────────────────

## 성공: 기본 + 직급 + 남은 시간(분당 10) + 남은 멘탈/2. 실패: 0 (감봉)
static func reward(success: bool, rank_value: int, time_left_sec: float, mental: float) -> int:
	if not success:
		return 0
	return 150 + rank_value * 30 + int(maxf(0.0, time_left_sec) / 60.0) * 10 + int(mental / 2.0)


## 결과를 반영한다. 돌려주는 값: { coins, promoted, new_rank }
func apply_result(success: bool, time_left_sec: float, mental: float, used: Array) -> Dictionary:
	consume(used)
	var gained := reward(success, rank, time_left_sec, mental)
	coins += gained
	var promoted := false
	if success:
		day += 1
		wins += 1
		total_wins += 1
		if wins >= PROMOTE_EVERY and not is_top_rank():
			rank += 1
			wins = 0
			promoted = true
	return { "coins": gained, "promoted": promoted, "new_rank": rank_name() }


# ── 진상 대전 ──────────────────────────────────────────────

## 직급이 오를수록 진상 대전이 자주 (인턴 15% ~ 부장 75%)
func boss_chance() -> float:
	return clampf(0.15 + 0.1 * rank, 0.0, 0.75)


## 진상 대전 결과 기록: 도감, 아군, 흑역사, 코인
func record_battle(r: Dictionary) -> void:
	var id: String = r.get("boss_id", "")
	if id.is_empty():
		return
	if r.get("won", false):
		var e: Dictionary = dex.get(id, { "day": day, "wins": 0, "best": "C" })
		e["wins"] = int(e.get("wins", 0)) + 1
		if GRADE_ORDER.find(str(r.get("grade", "C"))) > GRADE_ORDER.find(str(e.get("best", "C"))):
			e["best"] = r.get("grade", "C")
		dex[id] = e
		coins += int(r.get("coins", 0)) - int(r.get("spent", 0))
		var ally: String = r.get("ally", "")
		if not ally.is_empty() and not allies.has(ally):
			allies.append(ally)
	elif not str(r.get("diary", "")).is_empty():
		diary.push_front("%d일차 · %s\n%s" % [day, r.get("boss_name", ""), r["diary"]])
		diary = diary.slice(0, 20)


func dex_title() -> String:
	return "진상 박사" if dex.size() >= 10 else ""


# ── 저장 ───────────────────────────────────────────────────

func reset() -> void:
	day = 1
	rank = 0
	wins = 0
	total_wins = 0
	coins = START_COINS
	seed_base = randi()
	inventory = {}
	slots = ["", "", ""]
	dex = {}
	allies = []
	diary = []


func load_file() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		reset()
		save()
		return
	day = int(cfg.get_value("career", "day", 1))
	rank = int(cfg.get_value("career", "rank", 0))
	wins = int(cfg.get_value("career", "wins", 0))
	total_wins = int(cfg.get_value("career", "total_wins", 0))
	coins = int(cfg.get_value("career", "coins", START_COINS))
	seed_base = int(cfg.get_value("career", "seed", randi()))
	inventory = cfg.get_value("bag", "inventory", {})
	var s: Array = cfg.get_value("bag", "slots", ["", "", ""])
	slots = ["", "", ""]
	for k in mini(s.size(), SLOT_COUNT):
		slots[k] = str(s[k])
	dex = cfg.get_value("boss", "dex", {})
	allies = cfg.get_value("boss", "allies", [])
	diary = cfg.get_value("boss", "diary", [])
	consume([])   # 개수보다 많이 장착된 슬롯 정리


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("career", "day", day)
	cfg.set_value("career", "rank", rank)
	cfg.set_value("career", "wins", wins)
	cfg.set_value("career", "total_wins", total_wins)
	cfg.set_value("career", "coins", coins)
	cfg.set_value("career", "seed", seed_base)
	cfg.set_value("bag", "inventory", inventory)
	cfg.set_value("bag", "slots", slots)
	cfg.set_value("boss", "dex", dex)
	cfg.set_value("boss", "allies", allies)
	cfg.set_value("boss", "diary", diary)
	cfg.save(path)
