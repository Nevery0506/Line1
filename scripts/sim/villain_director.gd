class_name VillainDirector
extends RefCounted
## 차내 빌런/돌발 이벤트를 고르고, 플레이어 선택의 결과를 계산한다. (data/villains.json)

var events: Array[Dictionary] = []
var base_chance: float = 0.3
var rush_multiplier: float = 1.5
var rush_hours: Array = []  ## [[시작시, 끝시], ...]


static func load_from_file(path: String) -> VillainDirector:
	var vd := VillainDirector.new()
	var data: Variant = JsonUtil.read(path)
	if typeof(data) != TYPE_DICTIONARY:
		return vd
	vd.base_chance = float(data.get("base_chance", 0.3))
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


## 이벤트를 하나 뽑는다. 발생하지 않으면 빈 Dictionary.
func roll(t: float, rng: RandomNumberGenerator) -> Dictionary:
	if events.is_empty():
		return {}
	var chance := base_chance * (rush_multiplier if is_rush_hour(t) else 1.0)
	if rng.randf() >= chance:
		return {}
	var total := 0.0
	for e in events:
		total += float(e.get("weight", 1))
	var pick := rng.randf() * total
	for e in events:
		pick -= float(e.get("weight", 1))
		if pick <= 0.0:
			return e.duplicate(true)
	return events.back().duplicate(true)


## 선택지 결과. 반환: { mental, block_next_alight, train_delay, text }
func resolve(event: Dictionary, choice_index: int, rng: RandomNumberGenerator) -> Dictionary:
	var choices: Array = event.get("choices", [])
	var effect: Dictionary = {}
	if choice_index >= 0 and choice_index < choices.size():
		effect = choices[choice_index]
		if effect.has("chance"):
			var ok := rng.randf() < float(effect["chance"])
			effect = effect.get("success", {}) if ok else effect.get("fail", {})
	return {
		"mental": float(effect.get("mental", 0)),
		"block_next_alight": bool(effect.get("block_next_alight", false)),
		"train_delay": float(effect.get("train_delay", 0)),
		"text": str(effect.get("result", "")),
	}
