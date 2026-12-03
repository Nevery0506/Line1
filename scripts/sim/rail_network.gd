class_name RailNetwork
extends RefCounted
## 노선망 데이터: 역, 역 사이 주행시간, 방향(하행/상행) 연결, 운행계통.
## data/stations.json, data/services.json 을 읽어서 만든다.

var stations: Dictionary = {}                 ## id -> { id, name, name_en, transfer }
var services: Array[ServicePattern] = []
var errors: PackedStringArray = PackedStringArray()

var _run_sec: Dictionary = {}                 ## "a|b" -> 주행시간(초), 양방향 모두 저장
var _next: Array[Dictionary] = [{}, {}]       ## [Train.Dir] -> { id -> Array[String] }
var _dir_names: Array[Dictionary] = [{}, {}]  ## [Train.Dir] -> { id -> Array[String] } 방면 이름

## 노선도 좌표: id -> Vector2. 역 데이터에 map(좌표)이 있으면 그대로, 없으면(가상 노선) 구간마다 map_row 줄에 이어서 배치.
var map_pos: Dictionary = {}
var map_cols: int = 0
var map_rows: int = 0
var map_links: Array[PackedStringArray] = []  ## 노선도에 그릴 인접 역 쌍
var map_rect: Rect2 = Rect2()                 ## 노선도 좌표 범위
var chains: Array[Dictionary] = []            ## 구간 원본 데이터 (휴대전화 노선 띠 그리기용)

## 다른 호선 환승: 이름이 같은 역끼리 이어진다. id -> Array[id]
var line_links: Dictionary = {}
var _transfer_sec: Dictionary = {}            ## "a|b" -> 환승 소요시간(초)
var _quad: Dictionary = {}                    ## "a|b" -> true: 급행선·완행선이 따로 있는 복복선 구간
const TRANSFER_MIN_SEC := 120.0
const TRANSFER_MAX_SEC := 300.0
## 호선별 색
const LINE_COLORS := { "1": Color("0052a4"), "2": Color("00a84d"), "3": Color("ef7c1c"), "4": Color("00a5de"),
		"5": Color("996cac"), "6": Color("cd7c2f"), "7": Color("747f00"), "8": Color("e6186c"), "9": Color("bdb092") }
const LINE_BADGE := { "1": "①", "2": "②", "3": "③", "4": "④", "5": "⑤", "6": "⑥", "7": "⑦", "8": "⑧", "9": "⑨" }

static func load_from_files(stations_path: String, services_path: String) -> RailNetwork:
	return from_data(JsonUtil.read(stations_path), JsonUtil.read(services_path))


## stations.json / services.json과 같은 형식의 데이터로 만든다 (가상 노선 생성기에서 사용)
static func from_data(stations_data: Variant, services_data: Variant) -> RailNetwork:
	var net := RailNetwork.new()
	net.load_stations(stations_data)
	net.load_services(services_data)
	return net


# ── 역/구간 ────────────────────────────────────────────────

func load_stations(data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("stations.json 형식이 올바르지 않습니다.")
		return
	for s: Dictionary in data.get("stations", []):
		var sid: String = s.get("id", "")
		if sid.is_empty() or stations.has(sid):
			errors.append("역 id가 비었거나 중복입니다: '%s'" % sid)
			continue
		stations[sid] = s
	for chain: Dictionary in data.get("chains", []):
		_load_chain(chain)
	_link_same_name_stations()
	_compute_map_rect()


func _link_same_name_stations() -> void:
	var by_name: Dictionary = {}
	for sid: String in stations:
		var n: String = stations[sid].get("name", sid)
		if not by_name.has(n):
			by_name[n] = []
		(by_name[n] as Array).append(sid)
	for n: String in by_name:
		var ids: Array = by_name[n]
		if ids.size() < 2:
			continue
		for a: String in ids:
			for b: String in ids:
				if a != b and line_of(a) != line_of(b):
					_append_unique(line_links, a, b)
					_transfer_sec[_key(a, b)] = 180.0


func _compute_map_rect() -> void:
	var first := true
	for sid: String in map_pos:
		var p: Vector2 = map_pos[sid]
		if first:
			map_rect = Rect2(p, Vector2.ZERO)
			first = false
		else:
			map_rect = map_rect.expand(p)

func _load_chain(chain: Dictionary) -> void:
	chains.append(chain)
	var cid: String = chain.get("id", "?")
	var ids: Array = chain.get("stations", []).duplicate()
	var runs: Array = chain.get("run_sec", [])
	var loop: bool = chain.get("loop", false)
	if runs.size() != ids.size() - (0 if loop else 1):
		errors.append("chain '%s': run_sec 개수(%d)가 역 개수와 맞지 않습니다." % [cid, runs.size()])
		return
	for i in ids.size():
		var sid: String = ids[i]
		if not stations.has(sid):
			errors.append("chain '%s': 알 수 없는 역 '%s'" % [cid, sid])
			return
		if i < ids.size() - 1 or loop:
			_append_unique(_dir_names[Train.Dir.DOWN], sid, chain.get("down_dir", ""))
		if i > 0 or loop:
			_append_unique(_dir_names[Train.Dir.UP], sid, chain.get("up_dir", ""))
	_layout_chain(ids, int(chain.get("map_row", 0)), int(chain.get("col0", -999)))
	if loop:
		map_links.append(PackedStringArray([ids[ids.size() - 1], ids[0]]))
	var quad: bool = int(chain.get("tracks", 1)) >= 2
	for i in runs.size():
		var a: String = ids[i]
		var b: String = ids[(i + 1) % ids.size()]
		if quad:
			_quad[_key(a, b)] = true
			_quad[_key(b, a)] = true
		var sec := float(runs[i])
		_run_sec[_key(a, b)] = sec
		_run_sec[_key(b, a)] = sec
		_append_unique(_next[Train.Dir.DOWN], a, b)
		_append_unique(_next[Train.Dir.UP], b, a)


func _layout_chain(ids: Array, row: int, col0: int = -999) -> void:
	var start_col := 0
	if col0 != -999:
		start_col = col0   # 다른 호선: 환승역이 위아래로 맞도록 열을 지정
	elif map_pos.has(ids[0]):
		start_col = int((map_pos[ids[0]] as Vector2).x)
	for i in ids.size():
		var sid: String = ids[i]
		if not map_pos.has(sid):
			var m: Variant = stations[sid].get("map", null)
			if m is Array and (m as Array).size() == 2:
				map_pos[sid] = Vector2(float(m[0]), float(m[1]))
			else:
				map_pos[sid] = Vector2(start_col + i, row)
		if i > 0:
			map_links.append(PackedStringArray([ids[i - 1], sid]))
		map_cols = maxi(map_cols, start_col + i + 1)
	map_rows = maxi(map_rows, row + 1)


static func _key(a: String, b: String) -> String:
	return a + "|" + b


static func _append_unique(map: Dictionary, key: String, value: String) -> void:
	if value.is_empty():
		return
	if not map.has(key):
		map[key] = []
	var list: Array = map[key]
	if not list.has(value):
		list.append(value)


## 인접한 두 역 사이 주행시간(초). 인접하지 않으면 -1.
func run_time(a: String, b: String) -> float:
	return _run_sec.get(_key(a, b), -1.0)


## 해당 방향으로 바로 다음 역들. 분기역(구로, 금천구청)은 여러 개.
func next_stations(station_id: String, direction: int) -> Array:
	return _next[direction].get(station_id, [])


func has_station(station_id: String) -> bool:
	return stations.has(station_id)


func station_name(station_id: String) -> String:
	if not stations.has(station_id):
		return station_id
	return stations[station_id].get("name", station_id)


func station_name_en(station_id: String) -> String:
	if not stations.has(station_id):
		return ""
	return stations[station_id].get("name_en", "")


## 안내방송용 호칭: "구로" → "구로역", "서울역" → "서울역"
func station_call(station_id: String) -> String:
	var n := station_name(station_id)
	return n if n.ends_with("역") else n + "역"


## 급행선·완행선이 따로 있는 구간인지
func is_quad(a: String, b: String) -> bool:
	return _quad.has(_key(a, b))


## 역의 방향별 승강장 수 (기본 1)
func platform_count(station_id: String) -> int:
	if not stations.has(station_id):
		return 1
	return maxi(1, int(stations[station_id].get("platforms", 1)))


## 이 승강장(역·방향·번호)에 서는 열차들 요약: "급행 해별행 · 달마루행"
func platform_summary(station_id: String, direction: int, platform: int) -> String:
	var parts := PackedStringArray()
	for sp in services:
		var route := sp.route_for(direction)
		var i := route.find(station_id)
		if i < 0 or i == route.size() - 1 or not sp.stops_at(station_id) or sp.platform_at(station_id) != platform:
			continue
		var dest := station_name(route[route.size() - 1])
		var label := ("%s %s행" % [sp.kind_label(), dest]) if not sp.kind_label().is_empty() else "%s행" % dest
		if not parts.has(label):
			parts.append(label)
	return " · ".join(parts) if not parts.is_empty() else "서는 열차 없음"


## 호선 ("1"~"9"). 가상 노선의 본선·갈래는 "1"
func line_of(station_id: String) -> String:
	if not stations.has(station_id):
		return "1"
	return str(stations[station_id].get("line", "1"))


func line_color(station_id: String) -> Color:
	return LINE_COLORS.get(line_of(station_id), LINE_COLORS["1"])


func line_badge(station_id: String) -> String:
	return LINE_BADGE.get(line_of(station_id), "①")


## 직결 운행으로 이어진 호선 묶음의 대표 이름 (예: 1·2호선 직결이면 둘 다 "1+2").
## 열차 시뮬레이션은 이 묶음 단위로 나눠 돌린다 (선로를 같이 쓰는 열차는 한 번에 계산해야 한다).
var _group_cache: Dictionary = {}

func line_group(station_id: String) -> String:
	if _group_cache.is_empty():
		var parent := {}
		for sid: String in stations:
			parent[line_of(sid)] = line_of(sid)
		var find := func(x: String) -> String:
			while parent[x] != x:
				x = parent[x]
			return x
		for sp in services:
			var a: String = find.call(line_of(sp.route[0]))
			for sid in sp.route:
				var b: String = find.call(line_of(sid))
				if a != b:
					parent[b] = a
		var members := {}
		for l: String in parent:
			var root: String = find.call(l)
			if not members.has(root):
				members[root] = []
			(members[root] as Array).append(l)
		for root: String in members:
			var ls: Array = members[root]
			ls.sort()
			var name := "+".join(PackedStringArray(ls))
			for l: String in ls:
				_group_cache[l] = name
	return str(_group_cache.get(line_of(station_id), line_of(station_id)))


## 직결 운행하는 다른 호선 (없으면 ""): 이 역의 호선과 한 묶음인 호선들 중 이 호선이 아닌 것
func through_lines(station_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	var me := line_of(station_id)
	for l in line_group(station_id).split("+"):
		if l != me:
			out.append(l)
	return out


## 이 노선망에 있는 호선들 (번호 순서)
func lines() -> Array[String]:
	var out: Array[String] = []
	for sid: String in stations:
		var l := line_of(sid)
		if not out.has(l):
			out.append(l)
	out.sort()
	return out


## 게임 중에 운행계통을 하나 더한다 (특급). 실패하면 null
func add_service(d: Dictionary) -> ServicePattern:
	var sp := _parse_service(d)
	if sp != null:
		sp.fixed_stops = true
		services.append(sp)
		_group_cache.clear()
	return sp


## 역 번호 ("201", "P142" …). 없으면 "" (역명판에는 호선 번호를 대신 쓴다)
func station_code(station_id: String) -> String:
	return str(stations.get(station_id, {}).get("code", ""))


## 지하역인가 (열차 창밖이 터널, 승강장도 지하). 지하·지상 사이 구간은 가운데쯤에 터널 입구가 있다고 본다.
func is_underground(station_id: String) -> bool:
	return bool(stations.get(station_id, {}).get("under", false))


## 노선이 갈라지는 역 (한 방향으로 갈 수 있는 다음 역이 둘 이상) — 환승역처럼 다룬다
func is_branch(station_id: String) -> bool:
	return next_stations(station_id, Train.Dir.DOWN).size() > 1 or next_stations(station_id, Train.Dir.UP).size() > 1


## station_id에서 direction 방향으로 next_id가 아닌 갈래로 가는 열차들의 행선지 ("천안", "신창" …)
## 갈래마다 [다음 역, 행선지들] 목록
func branch_destinations(station_id: String, direction: int, next_id: String) -> Array:
	var out: Array = []
	for o: String in next_stations(station_id, direction):
		if o == next_id:
			continue
		var labels: Array = []
		for sp: ServicePattern in services:
			if sp.is_limited():
				continue   # 특급(표 필요)은 갈아타기 안내에서 뺀다
			var r := sp.route_for(direction)
			for k in r.size() - 1:
				if r[k] == station_id and r[k + 1] == o:
					var labs := sp.down_labels if direction == Train.Dir.DOWN else sp.up_labels
					for lb: String in labs:
						if not labels.has(lb):
							labels.append(lb)
					break
		if not labels.is_empty():
			out.append([o, labels])
	return out


## 걸어서 갈아탈 수 있는 다른 호선 역들
func transfer_targets(station_id: String) -> Array:
	return line_links.get(station_id, [])


## 환승 소요시간(초). 판마다 randomize_transfers()로 2~5분 사이에서 정해진다.
func transfer_time(a: String, b: String) -> float:
	return _transfer_sec.get(_key(a, b), -1.0)


func randomize_transfers(rng: RandomNumberGenerator) -> void:
	for a: String in line_links:
		for b: String in line_links[a]:
			if a < b:
				var sec := roundf(rng.randf_range(TRANSFER_MIN_SEC, TRANSFER_MAX_SEC) / 10.0) * 10.0
				_transfer_sec[_key(a, b)] = sec
				_transfer_sec[_key(b, a)] = sec


func transfers(station_id: String) -> Array:
	if not stations.has(station_id):
		return []
	return stations[station_id].get("transfer", [])


## 승강장 방면 표시: "인천·천안 방면"
func direction_label(station_id: String, direction: int) -> String:
	var names: Array = _dir_names[direction].get(station_id, [])
	if names.is_empty():
		return "종착"
	return "%s 방면" % "·".join(PackedStringArray(names))


## 두 역 사이 경로(양 끝 포함). 방향 무시, 홉 수 기준 최단 경로. 없으면 빈 배열.
## blocked: 지나갈 수 없는 구간 { "a|b": true } (통제 구간 우회 확인용)
func find_path(from_id: String, to_id: String, with_transfers: bool = false, blocked: Dictionary = {}) -> PackedStringArray:
	if not stations.has(from_id) or not stations.has(to_id):
		return PackedStringArray()
	var prev: Dictionary = { from_id: "" }
	var queue: Array[String] = [from_id]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		if cur == to_id:
			break
		var around: Array = next_stations(cur, Train.Dir.DOWN) + next_stations(cur, Train.Dir.UP)
		if with_transfers:
			around += transfer_targets(cur)
		for n: String in around:
			if not blocked.is_empty() and blocked.has(cur + "|" + n):
				continue
			if not prev.has(n):
				prev[n] = cur
				queue.append(n)
	if not prev.has(to_id):
		return PackedStringArray()
	var path := PackedStringArray()
	var node := to_id
	while not node.is_empty():
		path.append(node)
		node = prev[node]
	path.reverse()
	return path


## 대략적인 이동 시간(초): 역 사이 주행 + 정차 30초, 환승은 환승 소요시간. 길이 없으면 INF.
## blocked 구간은 지나가지 않는다 (통제 구간 우회 시간 추정용).
func travel_time(from_id: String, to_id: String, blocked: Dictionary = {}) -> float:
	var dist: Dictionary = { from_id: 0.0 }
	var done: Dictionary = {}
	while true:
		var u := ""
		var best := INF
		for sid: String in dist:
			if not done.has(sid) and float(dist[sid]) < best:
				best = dist[sid]
				u = sid
		if u.is_empty():
			return INF
		if u == to_id:
			return best
		done[u] = true
		for n: String in next_stations(u, Train.Dir.DOWN) + next_stations(u, Train.Dir.UP):
			if blocked.has(u + "|" + n):
				continue
			var d := best + run_time(u, n) + 30.0
			if d < float(dist.get(n, INF)):
				dist[n] = d
		for n: String in transfer_targets(u):
			var d := best + maxf(60.0, transfer_time(u, n))
			if d < float(dist.get(n, INF)):
				dist[n] = d
	return INF


# ── 운행계통 ───────────────────────────────────────────────

func load_services(data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("services.json 형식이 올바르지 않습니다.")
		return
	for d: Dictionary in data.get("services", []):
		var sp := _parse_service(d)
		if sp != null:
			services.append(sp)


func _parse_service(d: Dictionary) -> ServicePattern:
	var sp := ServicePattern.new()
	sp.id = d.get("id", "?")
	sp.kind = ServicePattern.kind_from_string(d.get("kind", "local"))

	# 경유지 → 전체 역 목록으로 펼치기
	var waypoints: Array = d.get("route", [])
	var route := PackedStringArray()
	for w in range(waypoints.size() - 1):
		var seg := find_path(waypoints[w], waypoints[w + 1])
		if seg.is_empty():
			errors.append("운행계통 '%s': %s → %s 경로를 찾을 수 없습니다." % [sp.id, waypoints[w], waypoints[w + 1]])
			return null
		if not route.is_empty():
			seg = seg.slice(1)
		route.append_array(seg)
	if route.size() < 2:
		errors.append("운행계통 '%s': 경로가 너무 짧습니다." % sp.id)
		return null
	for i in range(route.size() - 1):
		if not next_stations(route[i], Train.Dir.DOWN).has(route[i + 1]):
			errors.append("운행계통 '%s': route는 하행 순서여야 합니다 (%s → %s)." % [sp.id, route[i], route[i + 1]])
			return null
	sp.route = route

	# 정차역
	var stops: Variant = d.get("stops", "all")
	if stops is String and stops == "all":
		for sid in route:
			sp.stop_set[sid] = true
	elif stops is Array:
		for sid: String in stops:
			if not route.has(sid):
				errors.append("운행계통 '%s': 정차역 '%s'이(가) 경로에 없습니다." % [sp.id, sid])
				continue
			sp.stop_set[sid] = true
	else:
		errors.append("운행계통 '%s': stops 형식이 올바르지 않습니다." % sp.id)
	sp.stop_set[route[0]] = true
	sp.stop_set[route[route.size() - 1]] = true

	sp.down_labels = PackedStringArray(d.get("down_labels", [station_name(route[route.size() - 1])]))
	sp.up_labels = PackedStringArray(d.get("up_labels", [station_name(route[0])]))
	sp.dwell_sec = float(d.get("dwell_sec", 30))
	sp.run_factor = float(d.get("run_factor", 1.0))
	sp.first_sec = GameClock.parse_hhmm(d.get("first", "05:30"))
	sp.last_sec = GameClock.parse_hhmm(d.get("last", "23:30"))
	sp.headway_sec = maxf(60.0, float(d.get("headway_min", 10)) * 60.0)
	sp.down_offset_sec = float(d.get("down_offset_min", 0)) * 60.0
	sp.up_offset_sec = float(d.get("up_offset_min", 0)) * 60.0
	sp.loop = bool(d.get("loop", false))
	sp.platforms = d.get("platforms", {})
	sp.track = str(d.get("track", "E" if sp.is_express() else "L"))
	sp.fixed_stops = bool(d.get("fixed_stops", false))
	sp.exact_stops = bool(d.get("exact_stops", false))
	return sp


## 급행 정차역을 무작위로 다시 정한다 (플레이할 때마다 달라짐).
## 시·종착역과 분기역은 항상 서고, 환승역은 서는 편이 많다.
## 급행 정차역: 완행이 서는 역(경로의 모든 역)의 1/2~2/3. 양 끝·갈림역은 항상 서고,
## 나머지는 경로 위에 대체로 고르게(조금씩 흔들어서) 고르며 환승역(고정 패턴이면 원래 정차역)을 먼저 고른다.
## 고정 패턴(fixed_stops) 계통도 개수만 이 범위로 맞춘다.
const EXPRESS_RATIO_MIN := 0.5
const EXPRESS_RATIO_MAX := 0.667

func randomize_express_stops(rng: RandomNumberGenerator, _base_chance: float = 0.4, _transfer_chance: float = 0.65) -> void:
	for sp in services:
		if not sp.is_express() or sp.exact_stops:
			continue
		var prefer := {}
		if sp.fixed_stops:
			prefer = sp.stop_set.duplicate()
		else:
			for sid in sp.route:
				if not transfers(sid).is_empty() or not transfer_targets(sid).is_empty():
					prefer[sid] = true
		sp.stop_set = _pick_express_stops(sp.route, prefer, rng)


func _pick_express_stops(route: PackedStringArray, prefer: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var n := route.size()
	var stops := {}
	for k in n:
		var sid := route[k]
		var degree := next_stations(sid, Train.Dir.DOWN).size() + next_stations(sid, Train.Dir.UP).size()
		if k == 0 or k == n - 1 or degree > 2:
			stops[sid] = true
	var lo := int(ceil(n * EXPRESS_RATIO_MIN))
	var hi := int(floor(n * EXPRESS_RATIO_MAX))
	var target := clampi(rng.randi_range(lo, maxi(lo, hi)), stops.size(), n)
	var fill := target - stops.size()
	if fill <= 0:
		return stops
	# 목표 지점(역 순번 기준으로 고르게 + 흔들기)마다 가장 가까운 역, 선호 역이면 더 끌린다
	var gap := float(n - 1) / float(fill + 1)
	for k in range(1, fill + 1):
		var aim := gap * k + rng.randf_range(-0.3, 0.3) * gap
		var best := -1
		var best_cost := INF
		for i in range(1, n - 1):
			if stops.has(route[i]):
				continue
			var cost := absf(float(i) - aim)
			if prefer.has(route[i]):
				cost -= gap * 0.35
			if cost < best_cost:
				best_cost = cost
				best = i
		if best >= 0:
			stops[route[best]] = true
	return stops


## 이 열차 계통이 서는 역들 (경로 순서)
func service_stops(sp: ServicePattern) -> PackedStringArray:
	var out := PackedStringArray()
	for sid in sp.route:
		if sp.stops_at(sid):
			out.append(sid)
	return out


func find_service(service_id: String) -> ServicePattern:
	for sp in services:
		if sp.id == service_id:
			return sp
	return null
