class_name IncidentDirector
extends RefCounted
## 운행 장애(지연 사유) 발생기. data/incidents.json
## 약한 순서: 출퇴근 혼잡 < 열차 고장 < 장애인 이동권 시위 < 철도노조 태업 < 파업 < 열차 사고 (3~150분)
## 난이도에 따라 발생 확률, 지연 크기(범위 안의 위치), 무거운 사유의 비중이 달라진다.

const DIFFICULTIES := ["easy", "normal", "hard"]

var causes: Array[Dictionary] = []
var check_interval_sec: float = 300.0
var start_grace_sec: float = 180.0
var difficulty_table: Dictionary = {}


static func load_from_file(path: String) -> IncidentDirector:
	var d := IncidentDirector.new()
	var data: Variant = JsonUtil.read(path)
	if typeof(data) != TYPE_DICTIONARY:
		return d
	d.check_interval_sec = float(data.get("check_interval_min", 5)) * 60.0
	d.start_grace_sec = float(data.get("start_grace_min", 3)) * 60.0
	d.difficulty_table = data.get("difficulty", {})
	for c: Dictionary in data.get("causes", []):
		d.causes.append(c)
	return d


func _diff(difficulty: String) -> Dictionary:
	return difficulty_table.get(difficulty, difficulty_table.get("normal", {}))


## 이번 확인 주기에 장애가 생기는지. 생기면 { cause, delay_sec } 아니면 빈 Dictionary.
## force_cause_id를 주면 그 사유로 반드시 만든다 (테스트·연출용).
func roll(t: float, rng: RandomNumberGenerator, difficulty: String, is_rush: bool, force_cause_id: String = "") -> Dictionary:
	var diff := _diff(difficulty)
	var pool: Array[Dictionary] = []
	var total := 0.0
	for c in causes:
		if not force_cause_id.is_empty():
			if c["id"] == force_cause_id:
				pool = [c]
				total = 1.0
				break
			continue
		if c.get("rush_only", false) and not is_rush:
			continue
		var w := float(c.get("weight", 1))
		if c.get("heavy", false):
			w *= float(diff.get("heavy_weight", 1.0))
		if w <= 0.0:
			continue
		pool.append(c)
		total += w
	if pool.is_empty():
		return {}
	if force_cause_id.is_empty() and rng.randf() >= float(diff.get("chance", 0.1)):
		return {}
	var pick := rng.randf() * total
	var cause: Dictionary = pool.back()
	for c in pool:
		pick -= float(c.get("weight", 1)) * (float(diff.get("heavy_weight", 1.0)) if c.get("heavy", false) else 1.0)
		if pick <= 0.0:
			cause = c
			break
	var sev: Array = diff.get("severity", [0.0, 1.0])
	var pos := rng.randf_range(float(sev[0]), float(sev[1]))
	var rng_min: Array = cause.get("delay_min", [3, 10])
	var minutes := lerpf(float(rng_min[0]), float(rng_min[1]), pos)
	return { "cause": cause, "delay_sec": roundf(minutes) * 60.0 }


## 안내 문구 만들기
static func describe(cause: Dictionary, station_name: String, dir_text: String) -> String:
	return str(cause.get("text", "")).replace("{station}", station_name).replace("{dir}", dir_text)
