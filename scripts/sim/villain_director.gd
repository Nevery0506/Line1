class_name VillainDirector
extends RefCounted
## 차내 빌런/돌발 이벤트를 고르고, 플레이어 선택의 결과를 계산한다. (data/villains.json)

var events: Array[Dictionary] = []
var base_chance: float = 0.3      ## 열차가 역을 출발할 때
var platform_chance: float = 0.18 ## 승강장에서 1분 기다릴 때마다
var rush_multiplier: float = 1.5
var rush_hours: Array = []  ## [[시작시, 끝시], ...]


static func load_from_file(path: String) -> VillainDirector:
	var vd := VillainDirector.new()
	var data: Variant = JsonUtil.read(path)
	if typeof(data) != TYPE_DICTIONARY:
		return vd
	vd.base_chance = float(data.get("base_chance", 0.3))
	vd.platform_chance = float(data.get("platform_chance", 0.18))
	vd.rush_multiplier = float(data.get("rush_multiplier", 1.5))
	vd.rush_hours = data.get("rush_hours", [])
	for e: Dictionary in data.get("events", []):
		vd.events.append(e)
	return vd


func is_rush_hour(t: float) -> bool:
	var hour := (int(t) / 3600) % 24
	for range_pair: Array in rush_hours:
		if hour >= int(range_pair[0]) and hour < int(range_pair[1]):
			return true
	return false


## 이벤트를 하나 뽑는다. where: "train" | "platform", crowd: 혼잡도 0~1.
## 발생하지 않으면 빈 Dictionary.
func roll(t: float, rng: RandomNumberGenerator, where: String = "train", crowd: float = 0.5) -> Dictionary:
	var pool: Array[Dictionary] = []
	var total := 0.0
	for e in events:
		if str(e.get("where", "train")) == where:
			pool.append(e)
			total += float(e.get("weight", 1))
	if pool.is_empty():
		return {}
	var chance := (platform_chance if where == "platform" else base_chance) \
			* (rush_multiplier if is_rush_hour(t) else 1.0) * (0.6 + 0.8 * crowd)
	if rng.randf() >= chance:
		return {}
	var pick := rng.randf() * total
	for e in pool:
		pick -= float(e.get("weight", 1))
		if pick <= 0.0:
			return e.duplicate(true)
	return pool.back().duplicate(true)


## 선택지 결과. 반환: { coins, alight_next, busy_sec, seat_next, take_seat, deadline, followup, mental, block_next_alight, block_next_board, train_delay, line_delay, terminate_next_stop, text }
func resolve(event: Dictionary, choice_index: int, rng: RandomNumberGenerator) -> Dictionary:
	var choices: Array = event.get("choices", [])
	var effect: Dictionary = {}
	if choice_index >= 0 and choice_index < choices.size():
		effect = choices[choice_index]
		if effect.has("chance"):
			var ok := rng.randf() < float(effect["chance"])
			var branch: Dictionary = effect.get("success", {}) if ok else effect.get("fail", {})
			var merged: Dictionary = effect.duplicate(true)   # 공통 효과(지연 등) + 성공/실패 효과
			for k in ["chance", "success", "fail"]:
				merged.erase(k)
			merged.merge(branch, true)
			effect = merged
	var fu: Dictionary = effect.get("followup", {})
	return {
		"coins": int(effect.get("coins", 0)),
		"alight_next": bool(effect.get("alight_next", false)),
		"busy_sec": float(effect.get("busy_sec", 0)),
		"seat_next": bool(effect.get("seat_next", false)),
		"take_seat": bool(effect.get("take_seat", false)),
		"deadline": float(effect.get("deadline", 0)),
		"followup": fu.duplicate(true),
		"mental": float(effect.get("mental", 0)),
		"block_next_alight": bool(effect.get("block_next_alight", false)),
		"block_next_board": bool(effect.get("block_next_board", false)),
		"train_delay": float(effect.get("train_delay", 0)),
		"line_delay": float(effect.get("line_delay", 0)),
		"terminate_next_stop": bool(effect.get("terminate_next_stop", false)),
		"stand_up": bool(effect.get("stand_up", false)),
		"text": str(effect.get("result", "")),
	}
