class_name NetworkGenerator
extends RefCounted
## 하드코어용 가상 노선 생성기 (일본 JR·사철식 직결 운행).
##
##   5호선   3호선
##     │       │
##  W1─┼──J1═══╪════════ H ════════ J2 ──────── E1      ═ 복복선 (완행선 + 급행선)
##     │  ╱    │   1호선 │ 2호선      ╲                 H : 1·2호선 직결역 (갈아타지 않고 이어 달린다)
##  W2─┼─╱     │                      ╲
##     │       H2 (3·4호선 직결)        ╲
##             └──────── 4호선 ─────────┼──── (2호선 갈래와 환승) ── E2
##
## - 1호선(W1·W2 두 갈래)과 2호선(E1·E2 두 갈래)은 H에서 한 노선처럼 이어 달린다. J1 ~ H ~ J2는 복복선.
## - 3호선과 4호선도 H2에서 직결. 3호선은 1호선, 4호선은 2호선 갈래, 5호선은 1호선 본선·갈래를 가로지른다.
## - 열차 등급 (뒤로 갈수록 서는 역이 적다): 완행 > 쾌속 > 급행 > 특급 > 직통.
##   쾌속은 한 노선에서는 모든 역에 서고, 직결해 들어간 쪽에서는 급행처럼 달린다.
##   특급(판이 시작될 때 만든다)과 직통은 승차권을 사야 탄다.
## - 복복선 구간의 급행 정차역과 J1·H·J2는 완행선 1번·급행선 2번 승강장.
## - 선이 만나는 곳은 반드시 환승역이다 (모든 역에 노선도 좌표를 매긴다).

const SYLLABLES := ["가", "나", "다", "라", "마", "바", "사", "아", "자", "하", "새", "한", "누", "도", "미", "소",
		"은", "청", "솔", "별", "달", "빛", "온", "단", "해", "들", "숲", "결", "람", "담", "울", "실", "골", "뫼",
		"내", "봄", "여", "윤", "채", "구름", "바람", "노을", "마루", "나래", "다온", "가온", "보라", "이슬", "하늘"]
const SUFFIXES := ["", "", "", "", "동", "리", "천", "포", "곡", "원", "대", "말", "골", "터", "나루"]
const BAD_NAMES := ["서울", "구로", "인천", "수원", "용산", "부평", "주안", "소사", "부천", "안양", "군포", "의왕", "화서",
		"신길", "대방", "남영", "역곡", "개봉", "온수", "송내", "부개", "백운", "동암", "간석", "도화", "도원", "독산",
		"석수", "관악", "명학", "금정", "당정", "광명", "중동", "구일"]


## 반환: { "stations": {...}, "services": {...} } (RailNetwork에 그대로 넣는 형식)
static func generate(rng: RandomNumberGenerator) -> Dictionary:
	var used := {}
	var n1 := rng.randi_range(12, 14)          # 1호선 본선 역 수 (W1 ~ H)
	var k1 := rng.randi_range(4, 5)            # 갈림역 J1 순번
	var m_b := rng.randi_range(4, 5)           # 1호선 갈래(W2쪽) 역 수 (J1 제외)
	var k2 := rng.randi_range(5, 6)            # 2호선 H 다음 ~ J2 까지 역 수
	var n_e1 := rng.randi_range(4, 6)          # 2호선 J2 다음 본선 역 수
	var n_e2 := rng.randi_range(6, 7)          # 2호선 J2 다음 갈래 역 수
	var c := rng.randi_range(k1 + 3, n1 - 3)   # 3호선이 1호선을 가로지르는 순번

	var l1n := _names(rng, used, n1)
	var bn := _names(rng, used, m_b)
	var m2n := _names(rng, used, k2 + n_e1)
	var e2n := _names(rng, used, n_e2)
	var n3 := rng.randi_range(4, 5)
	var l3_north := _names(rng, used, n3)
	var l3_mid := _names(rng, used, 2)
	var h2n: String = _names(rng, used, 1)[0]
	var l4_corner: String = _names(rng, used, 1)[0]
	var xj2 := float(n1 - 1 + k2)
	var x_cross4 := xj2 + 4.0
	var span4 := x_cross4 - float(c)
	var n4_mid := maxi(2, int(span4 / 1.4) - 1)
	var l4_mid := _names(rng, used, n4_mid)
	var l4_tail := _names(rng, used, 2)
	var l5_top := _names(rng, used, 3)
	var l5_mid := _names(rng, used, 1)
	var l5_bot := _names(rng, used, 2)

	var stations: Array = []
	var pos := {}
	var line_of := {}
	var add := func(id: String, nm: String, line: String, p: Vector2) -> void:
		stations.append({ "id": id, "name": nm, "name_en": "", "line": line, "transfer": [] })
		pos[id] = p
		line_of[id] = line

	# 1호선 본선 W1 ~ H
	var L1: Array = []
	for i in n1:
		add.call("a:" + l1n[i], l1n[i], "1", Vector2(i, 0))
		L1.append("a:" + l1n[i])
	var W1: String = L1[0]
	var J1: String = L1[k1]
	var H: String = L1[n1 - 1]
	# 1호선 갈래 W2 ~ J1 (왼쪽 아래에서 비스듬히 들어온다)
	var B: Array = []
	for t in m_b:
		add.call("a:" + bn[t], bn[t], "1", Vector2(k1 - m_b + t, m_b - t))
		B.append("a:" + bn[t])
	var W2: String = B[0]
	# 2호선 H ~ J2 ~ E1, 갈래 J2 ~ E2
	var M2: Array = [H]
	for j in m2n.size():
		add.call("b:" + m2n[j], m2n[j], "2", Vector2(n1 - 1 + j + 1, 0))
		M2.append("b:" + m2n[j])
	var J2: String = M2[k2]
	var E1: String = M2[M2.size() - 1]
	var EB: Array = [J2]
	for t in n_e2:
		add.call("b:" + e2n[t], e2n[t], "2", Vector2(xj2 + t + 1, t + 1))
		EB.append("b:" + e2n[t])
	var E2: String = EB[EB.size() - 1]
	# 3호선 (북쪽 ~ 1호선과 환승 ~ H2), 4호선 (H2 ~ 모퉁이 ~ 동쪽, 2호선 갈래와 환승)
	var L3: Array = []
	for i in n3:
		add.call("c:" + l3_north[i], l3_north[i], "3", Vector2(c, -(n3 - i)))
		L3.append("c:" + l3_north[i])
	var x13: String = l1n[c]
	add.call("c:" + x13, x13, "3", Vector2(c, 0))
	L3.append("c:" + x13)
	for i in 2:
		add.call("c:" + l3_mid[i], l3_mid[i], "3", Vector2(c, i + 1))
		L3.append("c:" + l3_mid[i])
	add.call("c:" + h2n, h2n, "3", Vector2(c, 3))
	L3.append("c:" + h2n)
	var H2: String = "c:" + h2n
	var L4: Array = [H2]
	add.call("d:" + l4_corner, l4_corner, "4", Vector2(c, 4))
	L4.append("d:" + l4_corner)
	for i in n4_mid:
		var x := lerpf(float(c), x_cross4, float(i + 1) / float(n4_mid + 1))
		add.call("d:" + l4_mid[i], l4_mid[i], "4", Vector2(x, 4))
		L4.append("d:" + l4_mid[i])
	var x24: String = e2n[3]
	add.call("d:" + x24, x24, "4", Vector2(x_cross4, 4))
	L4.append("d:" + x24)
	for i in 2:
		add.call("d:" + l4_tail[i], l4_tail[i], "4", Vector2(x_cross4 + i + 1, 4))
		L4.append("d:" + l4_tail[i])
	# 5호선: 1호선 본선(k1-2)과 갈래를 세로로 가로지른다
	var x5 := float(k1 - 2)
	var L5: Array = []
	for i in 3:
		add.call("e:" + l5_top[i], l5_top[i], "5", Vector2(x5, -(3 - i)))
		L5.append("e:" + l5_top[i])
	var x15: String = l1n[k1 - 2]
	add.call("e:" + x15, x15, "5", Vector2(x5, 0))
	L5.append("e:" + x15)
	add.call("e:" + l5_mid[0], l5_mid[0], "5", Vector2(x5, 1))
	L5.append("e:" + l5_mid[0])
	var xb5: String = bn[m_b - 2]
	add.call("e:" + xb5, xb5, "5", Vector2(x5, 2))
	L5.append("e:" + xb5)
	for i in 2:
		add.call("e:" + l5_bot[i], l5_bot[i], "5", Vector2(x5, 3 + i))
		L5.append("e:" + l5_bot[i])

	# 지하/지상: 직결역 H 주변 도심과 3·4호선 직결 구간은 지하
	for st: Dictionary in stations:
		var p: Vector2 = pos[st["id"]]
		var l: String = st["line"]
		st["map"] = [p.x, p.y]
		st["under"] = ((l == "1" or l == "2") and p.y == 0.0 and p.x >= c - 1 and p.x <= n1 + 2) \
				or (l == "3" and p.y >= -1.0) or (l == "4" and p.y <= 4.0 and p.x <= c + 2)

	# 구간
	var chains: Array = []
	var w_lbl := "%s·%s" % [l1n[0], bn[0]]
	var e_lbl := "%s·%s" % [m2n[m2n.size() - 1], e2n[n_e2 - 1]]
	chains.append(_chain("1w", L1.slice(0, k1 + 1), "1", e_lbl, w_lbl, rng))
	var quad := _chain("1q", L1.slice(k1), "1", e_lbl, w_lbl, rng)
	quad["tracks"] = 2
	chains.append(quad)
	chains.append(_chain("1b", B + [J1], "1", e_lbl, w_lbl, rng))
	var quad2 := _chain("2a", M2.slice(0, k2 + 1), "2", e_lbl, w_lbl, rng)
	quad2["tracks"] = 2
	chains.append(quad2)
	chains.append(_chain("2e", M2.slice(k2), "2", m2n[m2n.size() - 1], w_lbl, rng))
	chains.append(_chain("2b", EB, "2", e2n[n_e2 - 1], w_lbl, rng))
	chains.append(_chain("3", L3, "3", l4_tail[1], l3_north[0], rng))
	chains.append(_chain("4", L4, "4", l4_tail[1], l3_north[0], rng))
	chains.append(_chain("5", L5, "5", l5_bot[1], l5_top[0], rng))

	# 급행 정차역 (노선마다 완행의 약 55~65%, 양 끝·갈림역·직결역·환승역은 반드시)
	var r := rng.randf_range(0.55, 0.65)
	var ex := {}
	var main1: Array = L1
	var br1: Array = B + [J1]
	ex.merge(_even_pick(main1, int(round(main1.size() * r)), _idset([W1, J1, H, L1[c], L1[k1 - 2]]), rng))
	ex.merge(_even_pick(br1, int(round(br1.size() * r)), _idset([W2, J1, B[m_b - 2]]), rng))
	ex.merge(_even_pick(M2, int(round(M2.size() * r)), _idset([H, J2, E1]), rng))
	ex.merge(_even_pick(EB, int(round(EB.size() * r)), _idset([J2, EB[4], E2]), rng))
	var l34: Array = L3 + L4.slice(1)
	ex.merge(_even_pick(l34, int(round(l34.size() * r)), _idset([L3[0], "c:" + x13, H2, "d:" + x24, L4[L4.size() - 1]]), rng))
	ex.merge(_even_pick(L5, int(round(L5.size() * r)), _idset([L5[0], "e:" + x15, "e:" + xb5, L5[L5.size() - 1]]), rng))

	# 경로 (하행 순서 = 서→동, 북→남)
	var r_main := L1 + M2.slice(1, k2 + 1) + M2.slice(k2 + 1)                    # W1 ~ E1
	var r_w2e2 := B + L1.slice(k1) + M2.slice(1, k2 + 1) + EB.slice(1)           # W2 ~ E2
	var r_w1e2 := L1 + M2.slice(1, k2 + 1) + EB.slice(1)                         # W1 ~ E2
	var line1_part := {}
	for sid in L1 + B:
		line1_part[sid] = true

	# 승강장: 복복선(J1 ~ H ~ J2) 구간의 급행 정차역과 양 끝 갈림역·직결역은 완행선 1번·급행선 2번
	var quad_major := { J1: true, H: true, J2: true }
	for k in range(k1 + 1, n1 - 1):
		if ex.has(L1[k]):
			quad_major[L1[k]] = true
	for k in range(1, k2):
		if ex.has(M2[k]):
			quad_major[M2[k]] = true
	for st: Dictionary in stations:
		if quad_major.has(st["id"]):
			st["platforms"] = 2

	var services: Array = []
	var sv := func(id: String, kind: String, route: Array, stops: Variant, down_l: String, up_l: String, hw: float, fast_on_quad: bool, factor: float) -> void:
		var d := _service(id, kind, route.duplicate(), stops, [down_l], [up_l], hw, rng.randf_range(0.0, hw), rng.randf_range(0.0, hw))
		d["run_factor"] = factor
		d["track"] = "E" if fast_on_quad else "L"
		d["fixed_stops"] = true
		d["exact_stops"] = true
		if kind == "direct":
			d["dwell_sec"] = 40
		var plats := {}
		if fast_on_quad:
			for sid: String in route:
				if quad_major.has(sid):
					plats[sid] = 2
		d["platforms"] = plats
		services.append(d)
	var n_w1: String = l1n[0]
	var n_w2: String = bn[0]
	var n_e1n: String = m2n[m2n.size() - 1]
	var n_e2n: String = e2n[n_e2 - 1]
	var nh: String = l1n[n1 - 1]
	# 완행
	sv.call("L1", "local", L1, "all", nh, n_w1, 12, false, 1.0)
	sv.call("L1B", "local", B + L1.slice(k1), "all", nh, n_w2, 20, false, 1.0)
	sv.call("L2", "local", M2, "all", n_e1n, nh, 12, false, 1.0)
	sv.call("L2B", "local", M2.slice(0, k2 + 1) + EB.slice(1), "all", n_e2n, nh, 20, false, 1.0)
	# 쾌속: 1호선 구간은 모든 역(완행선), 2호선에 들어가면 급행 / 반대로 1호선 쪽에서는 급행(급행선), 2호선 갈래(J2 다음)에서는 모든 역
	var rapid1: Array = []
	for sid: String in r_main:
		if line1_part.has(sid) or ex.has(sid):
			rapid1.append(sid)
	sv.call("R1", "rapid", r_main, rapid1, n_e1n, n_w1, 30, false, 0.85)
	var rapid2: Array = []
	for sid: String in r_w2e2:
		if EB.has(sid) or ex.has(sid):
			rapid2.append(sid)
	sv.call("R2", "rapid", r_w2e2, rapid2, n_e2n, n_w2, 30, true, 0.85)
	# 급행
	sv.call("X1", "express", r_main, _filter(r_main, ex), n_e1n, n_w1, 30, true, 0.78)
	sv.call("X2", "express", r_w2e2, _filter(r_w2e2, ex), n_e2n, n_w2, 30, true, 0.78)
	# 직통 (표 필요): 양 끝 + 직결역만 서는 가장 빠른 열차
	sv.call("D1", "direct", r_w1e2, [W1, H, E2], n_e2n, n_w1, 60, true, 0.36)
	# 3·4호선 직결: 완행·쾌속(3호선 완행 → 4호선 급행)·급행, 5호선: 완행·급행
	sv.call("L34", "local", l34, "all", l4_tail[1], l3_north[0], 12, false, 1.0)
	var rapid34: Array = []
	for sid: String in l34:
		if L3.has(sid) or ex.has(sid):
			rapid34.append(sid)
	sv.call("R34", "rapid", l34, rapid34, l4_tail[1], l3_north[0], 30, false, 0.85)
	sv.call("X34", "express", l34, _filter(l34, ex), l4_tail[1], l3_north[0], 30, false, 0.78)
	sv.call("L5", "local", L5, "all", l5_bot[1], l5_top[0], 12, false, 1.0)
	sv.call("X5", "express", L5, _filter(L5, ex), l5_bot[1], l5_top[0], 30, false, 0.78)

	return {
		"stations": { "stations": stations, "chains": chains },
		"services": { "services": services },
	}


static func _idset(ids: Array) -> Dictionary:
	var out := {}
	for x in ids:
		out[x] = true
	return out


static func _filter(route: Array, keep: Dictionary) -> Array:
	var out: Array = []
	for sid in route:
		if keep.has(sid) or sid == route[0] or sid == route[route.size() - 1]:
			out.append(sid)
	return out


## ids 위에서 count개를 고르게 (must는 반드시, 나머지는 목표 지점을 조금씩 흔들어 가까운 역)
static func _even_pick(ids: Array, count: int, must: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var out := {}
	for x in ids:
		if must.has(x):
			out[x] = true
	var fill := count - out.size()
	var n := ids.size()
	if fill <= 0 or n < 3:
		return out
	var gap := float(n - 1) / float(fill + 1)
	for k in range(1, fill + 1):
		var aim := gap * k + rng.randf_range(-0.3, 0.3) * gap
		var best := -1
		var best_d := INF
		for i in range(1, n - 1):
			if out.has(ids[i]):
				continue
			var d := absf(float(i) - aim)
			if d < best_d:
				best_d = d
				best = i
		if best >= 0:
			out[ids[best]] = true
	return out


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


static func _chain(id: String, ids: Array, line: String, down_dir: String, up_dir: String, rng: RandomNumberGenerator) -> Dictionary:
	var runs: Array = []
	for k in ids.size() - 1:
		runs.append(rng.randi_range(9, 18) * 10)
	return { "id": id, "map_row": 0, "line": line, "down_dir": down_dir, "up_dir": up_dir, "stations": ids, "run_sec": runs }


static func _service(id: String, kind: String, route: Array, stops: Variant, down_labels: Array, up_labels: Array,
		headway: float, down_off: float, up_off: float) -> Dictionary:
	return {
		"id": id, "kind": kind, "route": route, "stops": stops,
		"down_labels": down_labels, "up_labels": up_labels,
		"first": "05:30", "last": "23:30",
		"headway_min": headway, "down_offset_min": down_off, "up_offset_min": up_off,
		"dwell_sec": 30, "run_factor": 0.78 if kind == "express" else 1.0,
	}
