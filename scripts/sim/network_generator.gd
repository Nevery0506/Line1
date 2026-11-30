class_name NetworkGenerator
extends RefCounted
## 어려움 모드용 가상 노선 생성기.
## 지어낸 역 이름으로 본선 + 여러 갈래의 분기 노선을 만들고, 완행·급행·셔틀 운행계통과
## 무작위 출발역·목적지(분기를 하나 이상 지나야 하는 길)를 정한다.
##
##   줄 0          ┌─ 분기 C ─┐            ┌── 분기 E (본선 중간에서)
##   줄 1      ┌── 노선 A ──────────┐
##   줄 2  본선 ────────┤
##   줄 3      └── 노선 B ──────────┘
##   줄 4               └─ 분기 D ─┘

const SYLLABLES := ["가", "나", "다", "라", "마", "바", "사", "아", "자", "하", "새", "한", "누", "도", "미", "소",
		"은", "청", "솔", "별", "달", "빛", "온", "단", "해", "들", "숲", "결", "람", "담", "울", "실", "골", "뫼",
		"내", "봄", "여", "윤", "채", "구름", "바람", "노을", "마루", "나래", "다온", "가온", "보라", "이슬", "하늘"]
const SUFFIXES := ["", "", "", "", "동", "리", "천", "포", "곡", "원", "대", "말", "골", "터", "나루"]
const BAD_NAMES := ["서울", "구로", "인천", "수원", "용산", "부평", "주안", "소사", "부천", "안양", "군포", "의왕", "화서",
		"신길", "대방", "남영", "역곡", "개봉", "온수", "송내", "부개", "백운", "동암", "간석", "도화", "도원", "독산",
		"석수", "관악", "명학", "금정", "당정", "광명", "중동", "구일"]


## 반환: { "stations": {...}, "services": {...}, "mission": {...} } (RailNetwork에 그대로 넣는 형식)
static func generate(rng: RandomNumberGenerator) -> Dictionary:
	var used := {}
	var stations: Array = []
	var chains: Array = []

	var trunk := _names(rng, used, rng.randi_range(9, 12))
	var line_a := [trunk[trunk.size() - 1]] + _names(rng, used, rng.randi_range(8, 11))
	var line_b := [trunk[trunk.size() - 1]] + _names(rng, used, rng.randi_range(8, 11))
	var ka := rng.randi_range(3, line_a.size() - 4)
	var kb := rng.randi_range(3, line_b.size() - 4)
	var line_c := [line_a[ka]] + _names(rng, used, rng.randi_range(4, 6))
	var line_d := [line_b[kb]] + _names(rng, used, rng.randi_range(3, 5))
	var ke := rng.randi_range(2, 3)
	var line_e := [trunk[ke]] + _names(rng, used, mini(trunk.size() - 2 - ke, rng.randi_range(3, 4)))

	for name in used:
		var tf: Array = []
		if rng.randf() < 0.2:
			tf.append("%d호선" % rng.randi_range(2, 9))
		stations.append({ "id": name, "name": name, "name_en": "", "transfer": tf })

	var a_end: String = line_a[line_a.size() - 1]
	var b_end: String = line_b[line_b.size() - 1]
	var c_end: String = line_c[line_c.size() - 1]
	var d_end: String = line_d[line_d.size() - 1]
	var e_end: String = line_e[line_e.size() - 1]
	var t0: String = trunk[0]
	chains.append(_chain("trunk", trunk, 2, "%s·%s" % [a_end, b_end], t0, rng))
	chains.append(_chain("line_a", line_a, 1, a_end, t0, rng))
	chains.append(_chain("line_b", line_b, 3, b_end, t0, rng))
	chains.append(_chain("line_c", line_c, 0, c_end, t0, rng))
	chains.append(_chain("line_d", line_d, 4, d_end, t0, rng))
	if line_e.size() >= 3:
		chains.append(_chain("line_e", line_e, 0, e_end, t0, rng))

	var services: Array = [
		_service("L_A", "local", [t0, a_end], "all", [a_end], [t0], 10, 0, 4),
		_service("L_B", "local", [t0, b_end], "all", [b_end], [t0], 10, 5, 8),
		_service("L_C", "local", [t0, line_a[ka], c_end], "all", [c_end], [t0], 20, 2.5, 12),
		_service("S_D", "shuttle", [line_b[kb], d_end], "all", [d_end], [line_b[kb]], 30, 0, 15),
		_service("L_T", "local", [t0, trunk[trunk.size() - 1]], "all", [trunk[trunk.size() - 1]], [t0], 30, 7.5, 22),
		_service("E_A", "express", [trunk[1], a_end], "all", ["급행 " + a_end], [trunk[1]], 15, 7, 2),
		_service("E_B", "express", [t0, b_end], "all", [b_end], [t0], 30, 12.5, 20),
	]
	(services[5] as Dictionary)["down_labels"] = [a_end]
	(services[5] as Dictionary)["up_labels"] = [trunk[1]]
	if line_e.size() >= 3:
		services.append(_service("S_E", "shuttle", [trunk[ke], e_end], "all", [e_end], [trunk[ke]], 30, 10, 25))

	return {
		"stations": { "stations": stations, "chains": chains },
		"services": { "services": services },
	}


## 생성된 노선에서 미션을 고른다: 분기를 하나 이상 지나는 8정거장 이상의 길.
static func make_mission(net: RailNetwork, rng: RandomNumberGenerator) -> Dictionary:
	var ids: Array = net.stations.keys()
	var start := ""
	var dest := ""
	for attempt in 200:
		var a: String = ids[rng.randi_range(0, ids.size() - 1)]
		var b: String = ids[rng.randi_range(0, ids.size() - 1)]
		var path := net.find_path(a, b)
		if path.size() < 9:
			continue
		var crosses := false
		for k in range(1, path.size() - 1):
			var sid := path[k]
			if net.next_stations(sid, Train.Dir.DOWN).size() + net.next_stations(sid, Train.Dir.UP).size() > 2:
				crosses = true
		if crosses or attempt > 150:
			start = a
			dest = b
			break
	var path := net.find_path(start, dest)
	var dir := "down" if net.next_stations(start, Train.Dir.DOWN).has(path[1]) else "up"
	var rush_morning := rng.randf() < 0.5
	var minute := rng.randi_range(0, 18) * 5
	var start_min := (7 * 60 if rush_morning else 17 * 60 + 30) + minute
	return {
		"id": "random",
		"title": "가상 노선",
		"description": "처음 보는 노선이다. 휴대전화 노선도(3번)로 길을 찾아 %s까지 가자." % net.station_call(dest),
		"start": start,
		"start_direction": dir,
		"destination": dest,
		"start_time": "%02d:%02d" % [start_min / 60, start_min % 60],
		"time_limit_min": 60,
	}


# ── 내부 ───────────────────────────────────────────────────

static func _names(rng: RandomNumberGenerator, used: Dictionary, count: int) -> Array:
	var out: Array = []
	var guard := 0
	while out.size() < count and guard < 5000:
		guard += 1
		var n := ""
		var parts := 1 if rng.randf() < 0.25 else 2
		var prev := ""
		for k in parts:
			var syl: String = SYLLABLES[rng.randi_range(0, SYLLABLES.size() - 1)]
			if syl == prev:
				syl = SYLLABLES[(SYLLABLES.find(syl) + 7) % SYLLABLES.size()]
			n += syl
			prev = syl
		if n.length() < 2:
			n += SYLLABLES[rng.randi_range(0, SYLLABLES.size() - 1)]
		n += SUFFIXES[rng.randi_range(0, SUFFIXES.size() - 1)]
		if n.length() > 5 or used.has(n) or BAD_NAMES.has(n) or n.ends_with("역"):
			continue
		used[n] = true
		out.append(n)
	return out


static func _chain(id: String, names: Array, row: int, down_dir: String, up_dir: String, rng: RandomNumberGenerator) -> Dictionary:
	var runs: Array = []
	for k in names.size() - 1:
		runs.append(rng.randi_range(9, 18) * 10)
	return { "id": id, "map_row": row, "down_dir": down_dir, "up_dir": up_dir, "stations": names, "run_sec": runs }


static func _service(id: String, kind: String, route: Array, stops: Variant, down_labels: Array, up_labels: Array,
		headway: float, down_off: float, up_off: float) -> Dictionary:
	return {
		"id": id, "kind": kind, "route": route, "stops": stops,
		"down_labels": down_labels, "up_labels": up_labels,
		"first": "05:30", "last": "23:30",
		"headway_min": headway, "down_offset_min": down_off, "up_offset_min": up_off,
		"dwell_sec": 30, "run_factor": 0.85 if kind == "express" else 1.0,
	}
