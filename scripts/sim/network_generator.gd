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
##
## 더 헷갈리게: 본선은 복복선(급행선·완행선), 주요역은 승강장이 나뉘고(완행 1번·급행 2번, 분기역은 A행 1번·B행 2번,
## 셔틀이 갈라지는 역은 3번 승강장), 행선지마다 서는 역이 다르다(A행은 이 역을 건너뛰고 B행은 저 역을 건너뛰는 식).
## 다른 호선 2개: X(2호선 색)는 A·B 갈래를 세로로 가로지르고, Y(9호선 색)는 본선을 세로로 가로지른 뒤 꺾어서
## A 갈래·X를 가로지른다. 모든 역에 노선도 좌표(map)를 매겨, 선이 만나는 곳은 반드시 환승역이다.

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
	var junction: String = trunk[trunk.size() - 1]
	var has_e: bool = line_e.size() >= 3
	var trunk_chain := _chain("trunk", trunk, 2, "%s·%s" % [a_end, b_end], t0, rng)
	trunk_chain["tracks"] = 2   # 본선은 급행선·완행선이 따로 있는 복복선
	chains.append(trunk_chain)
	chains.append(_chain("line_a", line_a, 1, a_end, t0, rng))
	chains.append(_chain("line_b", line_b, 3, b_end, t0, rng))
	chains.append(_chain("line_c", line_c, 0, c_end, t0, rng))
	chains.append(_chain("line_d", line_d, 4, d_end, t0, rng))
	if has_e:
		chains.append(_chain("line_e", line_e, 0, e_end, t0, rng))

	# 승강장: 본선 주요역은 완행 1번·급행 2번, 분기역은 A행 1번·B행 2번, 셔틀이 갈라지는 역은 3번까지
	var majors: Array = [t0, junction]
	for k in range(3, trunk.size() - 1, 3):
		majors.append(trunk[k])
	if has_e and not majors.has(trunk[ke]):
		majors.append(trunk[ke])
	var plat_count := {}
	for sid in majors:
		plat_count[sid] = 2
	if has_e:
		plat_count[trunk[ke]] = 3
	for st: Dictionary in stations:
		if plat_count.has(st["id"]):
			st["platforms"] = plat_count[st["id"]]

	# 정차 패턴: 행선지마다 서는 역이 조금씩 다르다 (본선 작은 역은 A행·B행이 번갈아 건너뛴다)
	var minor_trunk: Array = []
	for k in range(1, trunk.size() - 1):
		if not majors.has(trunk[k]):
			minor_trunk.append(trunk[k])
	var skip_a := {}
	var skip_b := {}
	for k in minor_trunk.size():
		if rng.randf() < 0.45:
			if k % 2 == 0:
				skip_a[minor_trunk[k]] = true
			else:
				skip_b[minor_trunk[k]] = true
	var keep_a := { line_a[ka]: true, a_end: true, junction: true }
	var keep_b := { line_b[kb]: true, b_end: true, junction: true }
	var la_stops: Array = []
	var lb_stops: Array = []
	var ea_stops: Array = []
	var eb_stops: Array = []
	var lc_stops: Array = []
	for sid in trunk:
		if not skip_a.has(sid):
			la_stops.append(sid)
		if not skip_b.has(sid):
			lb_stops.append(sid)
		if majors.has(sid):
			ea_stops.append(sid)
			eb_stops.append(sid)
			lc_stops.append(sid)
	for k in range(1, line_a.size()):
		var sid: String = line_a[k]
		var key := keep_a.has(sid)
		if key or rng.randf() < 0.75:
			la_stops.append(sid)
		if key or rng.randf() < 0.35:
			ea_stops.append(sid)
		if k <= ka and (key or rng.randf() < 0.5):
			lc_stops.append(sid)
	for k in range(1, line_b.size()):
		var sid: String = line_b[k]
		var key := keep_b.has(sid)
		if key or rng.randf() < 0.75:
			lb_stops.append(sid)
		if key or rng.randf() < 0.35:
			eb_stops.append(sid)
	for k in range(1, line_c.size()):
		lc_stops.append(line_c[k])
	# 서는 열차가 하나도 없는 역이 없게
	for sid in line_a:
		if not la_stops.has(sid) and not ea_stops.has(sid) and not lc_stops.has(sid):
			la_stops.append(sid)
	for sid in line_b:
		if not lb_stops.has(sid) and not eb_stops.has(sid):
			lb_stops.append(sid)

	var a_plat := { junction: 1 }
	var b_plat := { junction: 2 }
	var ex_plat := { junction: 1 }
	var exb_plat := { junction: 2 }
	for sid in majors:
		if sid != junction:
			ex_plat[sid] = 2
			exb_plat[sid] = 2
	var services: Array = [
		_service("L_T", "local", [t0, junction], "all", [junction], [t0], 12, 0, 6),
		_service("L_A", "local", [t0, a_end], la_stops, [a_end], [t0], 10, 3, 9),
		_service("L_B", "local", [t0, b_end], lb_stops, [b_end], [t0], 10, 8, 4),
		_service("L_C", "local", [t0, line_a[ka], c_end], lc_stops, [c_end], [t0], 20, 5.5, 14),
		_service("S_D", "shuttle", [line_b[kb], d_end], "all", [d_end], [line_b[kb]], 20, 0, 10),
		_service("E_A", "express", [t0, a_end], ea_stops, [a_end], [t0], 15, 7, 2),
		_service("E_B", "express", [t0, b_end], eb_stops, [b_end], [t0], 15, 12.5, 9.5),
	]
	(services[1] as Dictionary)["platforms"] = a_plat
	(services[2] as Dictionary)["platforms"] = b_plat
	(services[3] as Dictionary)["platforms"] = a_plat
	(services[5] as Dictionary)["platforms"] = ex_plat
	(services[6] as Dictionary)["platforms"] = exb_plat
	if has_e:
		var se := _service("S_E", "shuttle", [trunk[ke], e_end], "all", [e_end], [trunk[ke]], 20, 10, 5)
		se["platforms"] = { trunk[ke]: 3 }
		services.append(se)
	# ── 다른 호선 2개 (실제 노선도처럼 서로 교차하게 배치) ──
	# 2호선 색 X: 세로로 곧게 뻗어 A 갈래·B 갈래를 가로지른다.
	# 9호선 색 Y: 아래에서 올라와 본선을 가로지르고, 꺾어서 A 갈래(분기 직후 역)·X를 차례로 가로지른다.
	# 환승역은 같은 이름 역끼리 자동으로 이어진다 (역 id는 "x:이름", "y:이름")
	var n_t := trunk.size()
	var jx := float(n_t - 1)
	var kx_cands: Array = []
	for k in range(3, mini(line_a.size(), line_b.size()) - 1):
		if k != ka and k != kb:
			kx_cands.append(k)
	var kx: int = kx_cands[rng.randi_range(0, kx_cands.size() - 1)] if not kx_cands.is_empty() else 2
	var m_cands: Array = []
	for i in range(ke + 2, n_t - 2):
		if majors.has(trunk[i]):
			m_cands.append(i)
	if m_cands.is_empty():
		for i in range(ke + 2, n_t - 2):
			m_cands.append(i)
	var mt: int = m_cands[rng.randi_range(0, m_cands.size() - 1)] if not m_cands.is_empty() else n_t - 3
	var cross_a: String = line_a[kx]
	var cross_b: String = line_b[kx]
	var cross_t: String = trunk[mt]
	var cross_ay: String = line_a[1]
	var xa := _names(rng, used, rng.randi_range(2, 3))
	var xb := _names(rng, used, 3)
	var xc := _names(rng, used, rng.randi_range(2, 3))
	var line_x: Array = xa + [cross_a] + xb + [cross_b] + xc
	var cross_x: String = xb[0]
	var ya := _names(rng, used, rng.randi_range(2, 3))
	var y_corner := _names(rng, used, 1)
	var yh1 := _names(rng, used, clampi(n_t - 2 - mt, 0, 3))
	var yh2 := _names(rng, used, clampi(kx - 2, 0, 2))
	var yc := _names(rng, used, rng.randi_range(2, 3))
	var line_y: Array = ya + [cross_t] + y_corner + yh1 + [cross_ay] + yh2 + [cross_x] + yc

	# 노선도 좌표 (1 = 한 정거장). 본선은 가로, A는 위로·B는 아래로 비스듬히 갈라졌다가 가로로.
	var pos := {}
	for i in n_t:
		pos[trunk[i]] = Vector2(i, 0)
	for k in range(1, line_a.size()):
		pos[line_a[k]] = Vector2(jx + k, -mini(k, 2))
	for k in range(1, line_b.size()):
		pos[line_b[k]] = Vector2(jx + k, mini(k, 2))
	for j in range(1, line_c.size()):
		pos[line_c[j]] = Vector2(jx + ka, -2 - j)
	for j in range(1, line_d.size()):
		pos[line_d[j]] = Vector2(jx + kb, 2 + j)
	for j in range(1, line_e.size()):
		pos[line_e[j]] = Vector2(ke, -j)
	var xcol := jx + kx
	for i in xa.size():
		pos[xa[i]] = Vector2(xcol, -2 - (xa.size() - i))
	for i in xb.size():
		pos[xb[i]] = Vector2(xcol, -1 + i)
	for i in xc.size():
		pos[xc[i]] = Vector2(xcol, 3 + i)
	for i in ya.size():
		pos[ya[i]] = Vector2(mt, ya.size() - i)
	pos[y_corner[0]] = Vector2(mt, -1)
	for i in yh1.size():
		pos[yh1[i]] = Vector2(lerpf(mt, jx + 1, float(i + 1) / (yh1.size() + 1)), -1)
	for i in yh2.size():
		pos[yh2[i]] = Vector2(lerpf(jx + 1, xcol, float(i + 1) / (yh2.size() + 1)), -1)
	for i in yc.size():
		pos[yc[i]] = Vector2(xcol + 1 + i, -1)

	var x_ids: Array = []
	for n: String in line_x:
		x_ids.append("x:" + n)
		stations.append({ "id": "x:" + n, "name": n, "name_en": "", "line": "2", "transfer": [] })
	var y_ids: Array = []
	for n: String in line_y:
		y_ids.append("y:" + n)
		stations.append({ "id": "y:" + n, "name": n, "name_en": "", "line": "9", "transfer": [] })
	# 지하: 본선 앞쪽 절반과 X(2호선 색) 노선은 지하, 나머지(갈래·Y)는 지상
	var under := {}
	for i in n_t:
		if i < n_t / 2:
			under[trunk[i]] = true
	for st: Dictionary in stations:
		var sid: String = st["id"]
		st["under"] = sid.begins_with("x:") or (not sid.begins_with("y:") and under.has(sid))
	for st: Dictionary in stations:
		var nm: String = st["name"]
		if pos.has(nm):
			var v: Vector2 = pos[nm]
			st["map"] = [v.x, v.y]
	chains.append(_chain("line_x", x_ids, 5, line_x[line_x.size() - 1], line_x[0], rng))
	chains.append(_chain("line_y", y_ids, 6, line_y[line_y.size() - 1], line_y[0], rng))
	services.append(_service("L_X", "local", [x_ids[0], x_ids[x_ids.size() - 1]], "all", [line_x[line_x.size() - 1]], [line_x[0]], 6, 0, 3))
	services.append(_service("L_Y", "local", [y_ids[0], y_ids[y_ids.size() - 1]], "all", [line_y[line_y.size() - 1]], [line_y[0]], 8, 1, 5))
	var ey_stops: Array = [y_ids[0], y_ids[y_ids.size() - 1], "y:" + cross_t, "y:" + cross_ay, "y:" + cross_x]
	for id: String in y_ids:
		if not ey_stops.has(id) and rng.randf() < 0.35:
			ey_stops.append(id)
	services.append(_service("E_Y", "express", [y_ids[0], y_ids[y_ids.size() - 1]], ey_stops, [line_y[line_y.size() - 1]], [line_y[0]], 12, 5, 9))
	for sv: Dictionary in services:
		sv["fixed_stops"] = true   # 설계한 정차 패턴을 그대로 쓴다 (무작위로 바꾸지 않음)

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
		var path := net.find_path(a, b, true)
		if path.size() < 9:
			continue
		var crosses := false
		for k in range(1, path.size() - 1):
			var sid := path[k]
			if net.next_stations(sid, Train.Dir.DOWN).size() + net.next_stations(sid, Train.Dir.UP).size() > 2 \
					or net.line_of(sid) != net.line_of(path[k - 1]):
				crosses = true   # 분기역을 지나거나 다른 호선으로 갈아탄다
		if crosses or attempt > 150:
			start = a
			dest = b
			break
	var path := net.find_path(start, dest, true)
	var dir := "down"
	if path.size() > 1 and net.next_stations(start, Train.Dir.UP).has(path[1]):
		dir = "up"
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

static var _real_cache: Dictionary = {}

## 실제 노선(1~9호선) 역 이름: 가상 노선에 실제 역 이름이 나오지 않게
static func _real_names() -> Dictionary:
	if _real_cache.is_empty():
		_real_cache["-"] = true
		var f := FileAccess.open("res://data/stations.json", FileAccess.READ)
		if f != null:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				for st: Dictionary in (d as Dictionary).get("stations", []):
					_real_cache[str(st.get("name", ""))] = true
	return _real_cache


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
		if n.length() > 5 or used.has(n) or BAD_NAMES.has(n) or _real_names().has(n) or n.ends_with("역"):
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
		"dwell_sec": 30, "run_factor": 0.78 if kind == "express" else 1.0,
	}
