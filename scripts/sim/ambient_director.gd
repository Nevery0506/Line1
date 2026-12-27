class_name AmbientDirector
extends RefCounted
## 시간을 멈추지 않는 가벼운 장면 (data/scenes.json): 옆 사람 대화, 휴대전화 메시지, 혼잣말, 한강 창밖.
## 같은 장면은 한 번 출근길에 다시 나오지 않는다.

const PATH := "res://data/scenes.json"

var scenes: Array[Dictionary] = []
var river: Array = []        ## [[역 id, 역 id], ...] 한강을 건너는 지상 구간
var river_lines: Array = []  ## 한강을 건널 때 문구 { text, hours? }
var interval: Vector2 = Vector2(35, 80)   ## 다음 장면까지 (게임 초) 최소~최대

static var _shared: AmbientDirector = null


static func shared() -> AmbientDirector:
	if _shared == null:
		_shared = load_from_file(PATH)
	return _shared


static func load_from_file(path: String) -> AmbientDirector:
	var ad := AmbientDirector.new()
	var data: Variant = JsonUtil.read(path)
	if typeof(data) != TYPE_DICTIONARY:
		return ad
	var iv: Array = data.get("interval", [35, 80])
	ad.interval = Vector2(float(iv[0]), float(iv[1]))
	ad.river = data.get("river", [])
	ad.river_lines = data.get("river_lines", [])
	for s: Dictionary in data.get("scenes", []):
		ad.scenes.append(s)
	return ad


func next_gap(rng: RandomNumberGenerator) -> float:
	return rng.randf_range(interval.x, interval.y)


## 두 역 사이가 한강 다리인가
func is_river(a: String, b: String) -> bool:
	for p: Array in river:
		if (str(p[0]) == a and str(p[1]) == b) or (str(p[0]) == b and str(p[1]) == a):
			return true
	return false


static func _hour_ok(s: Dictionary, hour: float) -> bool:
	if not s.has("hours"):
		return true
	var h: Array = s["hours"]
	return hour >= float(h[0]) and hour < float(h[1])


func river_line(hour: float, rng: RandomNumberGenerator) -> String:
	var pool: Array[String] = []
	for r: Dictionary in river_lines:
		if _hour_ok(r, hour):
			pool.append(str(r["text"]))
	return "" if pool.is_empty() else pool[rng.randi() % pool.size()]


## ctx: { hour, crowd(0~1), left(남은 초), seated, used(Dictionary) }
## 조건에 맞는 장면 하나를 가중치로 뽑는다. 없으면 빈 Dictionary.
func pick(ctx: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var hour := float(ctx.get("hour", 8.0))
	var crowd := float(ctx.get("crowd", 0.5))
	var left := float(ctx.get("left", 9999.0))
	var seated := bool(ctx.get("seated", false))
	var used: Dictionary = ctx.get("used", {})
	var pool: Array[Dictionary] = []
	var total := 0.0
	for s in scenes:
		if used.has(str(s.get("id", ""))):
			continue
		if not _hour_ok(s, hour):
			continue
		if s.has("late") and (left < float(ctx.get("late_sec", 600.0))) != bool(s["late"]):
			continue
		if s.has("min_crowd") and crowd < float(s["min_crowd"]):
			continue
		if s.has("max_crowd") and crowd > float(s["max_crowd"]):
			continue
		if s.has("seated") and seated != bool(s["seated"]):
			continue
		pool.append(s)
		total += float(s.get("weight", 1))
	if pool.is_empty():
		return {}
	var r := rng.randf() * total
	for s in pool:
		r -= float(s.get("weight", 1))
		if r <= 0.0:
			return s.duplicate(true)
	return pool.back().duplicate(true)
