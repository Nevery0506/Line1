class_name RoutePlanner
extends RefCounted
## 시간표 기반 최단 도착 경로 탐색 (시간 의존 다익스트라).
## 용도: 미션 난이도 검증, 자동 플레이 테스트, 게임 내 힌트 기능.

const SWITCH_PLATFORM_SEC := GameSession.PLATFORM_SWITCH_SEC
const SAME_DIR_SEC := GameSession.PLATFORM_SAME_DIR_SEC
const BOARD_MARGIN_SEC := 15.0   ## 환승·갈아타기 뒤 열차에 오르는 데 드는 최소 시간 (출발하는 그 순간에 닿으면 못 탄다)

var scheduler: TrainScheduler
## station_id -> { "계통id|방향" -> Array[[Train, index]] (출발 순서) }
## 같은 계통·같은 방향 열차는 서로 앞지르지 않으므로, 역마다 계통·방향별로 '처음 탈 수 있는 열차'만 보면 된다.
var _by_station: Dictionary = {}


## allow_limited: 탈 수 있는 특급 열차 id들 (표를 산 열차). 표 없는 특급은 경로 계산에서 뺀다
func _init(sch: TrainScheduler, allow_limited: Dictionary = {}) -> void:
	scheduler = sch
	for tr in sch.trains:
		if tr.is_limited() and not allow_limited.has(tr.id):
			continue
		for i in tr.stops.size():
			if not tr.stops_at_index(i) or i == tr.last_index():
				continue
			var sid := tr.station_at(i)
			if not _by_station.has(sid):
				_by_station[sid] = {}
			var key := "%s|%d" % [tr.service.id, tr.direction]
			var groups: Dictionary = _by_station[sid]
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append([tr, i])
	for sid: String in _by_station:
		for key: String in _by_station[sid]:
			(_by_station[sid][key] as Array).sort_custom(func(a: Array, b: Array) -> bool:
				return (a[0] as Train).dep0(a[1]) < (b[0] as Train).dep0(b[1]))


## 출발 순서로 정렬된 목록에서 earliest 이후 처음 출발하는 항목 (이분 탐색)
static func _first_after(list: Array, earliest: float) -> Array:
	var lo := 0
	var hi := list.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		var e: Array = list[mid]
		if not _valid(e) or (e[0] as Train).dep(e[1]) < earliest:
			lo = mid + 1
		else:
			hi = mid
	# 지연으로 순서가 조금 바뀌었을 수 있어 몇 개 더 살펴본다
	# 지연으로 순서가 조금 바뀌었을 수 있고, 짧아진·운휴된 열차는 건너뛰며 끝까지 찾는다
	for k in range(maxi(0, lo - 2), list.size()):
		var e: Array = list[k]
		if _valid(e) and (e[0] as Train).dep(e[1]) >= earliest:
			return e
	return []


## 행선지 변경으로 짧아졌거나 운휴된 열차의 항목은 건너뛴다
static func _valid(e: Array) -> bool:
	var tr: Train = e[0]
	return not tr.cancelled and int(e[1]) < tr.last_index()


## from_id 승강장(direction 방향)에 시각 t에 있을 때 to_id까지 가장 빨리 도착하는 방법.
## 반환: { "arrival": float(도달 불가면 INF), "legs": [{ "train", "from_index", "to_index" } 또는 { "transfer": true, "from_station", "to_station", "sec" }] }
## 다른 호선 환승은 걸어서 network.transfer_time()만큼 걸리고, 도착하면 어느 방향 승강장이든 고를 수 있다.
## platform: 지금 서 있는 승강장 번호 (승강장이 나뉜 역에서 다른 승강장으로 옮기는 시간을 따진다)
func plan(from_id: String, direction: int, t: float, to_id: String, platform: int = 1) -> Dictionary:
	var best: Dictionary = { from_id: t }
	var arrive_dir: Dictionary = { from_id: direction }
	var arrive_plat: Dictionary = { from_id: platform }
	var via: Dictionary = {}
	var done: Dictionary = {}
	var to_name := scheduler.network.station_name(to_id)
	var goal := ""
	var heap: Array = [[t, from_id]]   # [시각, 역] 최소 힙
	while not heap.is_empty():
		var top: Array = _heap_pop(heap)
		var u: String = top[1]
		var u_time: float = top[0]
		if done.has(u) or u_time > float(best.get(u, INF)):
			continue
		if u == to_id or scheduler.network.station_name(u) == to_name:
			goal = u   # 같은 이름 역(다른 호선 승강장)에 닿아도 도착
			break
		done[u] = true
		var net := scheduler.network
		for v: String in net.transfer_targets(u):
			var tv := u_time + net.transfer_time(u, v)
			if tv < best.get(v, INF):
				best[v] = tv
				_heap_push(heap, [tv, v])
				arrive_dir[v] = -1
				arrive_plat[v] = 1
				via[v] = { "transfer": true, "from_station": u, "to_station": v, "sec": net.transfer_time(u, v) }
		var groups: Dictionary = _by_station.get(u, {})
		for key: String in groups:
			var list: Array = groups[key]
			var first_tr: Train = list[0][0]
			var gdir: int = first_tr.direction
			var gplat := first_tr.platform_at(int(list[0][1]))
			var buffer := 0.0
			if arrive_dir[u] == -1:
				# 환승해 오면 1번 승강장에 선다
				if scheduler.network.platform_count(u) > 1 and gplat != 1:
					buffer = SAME_DIR_SEC
			else:
				if gdir != arrive_dir[u]:
					buffer = SWITCH_PLATFORM_SEC
				elif scheduler.network.platform_count(u) > 1 and gplat != int(arrive_plat.get(u, 1)):
					buffer = SAME_DIR_SEC
			if u != from_id:
				buffer += BOARD_MARGIN_SEC
			var entry := _first_after(list, u_time + buffer)
			if entry.is_empty():
				continue
			var tr: Train = entry[0]
			var i: int = entry[1]
			for j in range(i + 1, tr.stops.size()):
				if not tr.stops_at_index(j):
					continue
				var sj := tr.station_at(j)
				var a := tr.arr(j)
				if a < best.get(sj, INF):
					best[sj] = a
					_heap_push(heap, [a, sj])
					arrive_dir[sj] = tr.direction
					arrive_plat[sj] = tr.platform_at(j)
					via[sj] = { "train": tr, "from_index": i, "to_index": j, "from_station": u }
			# 순환선: 종착역에서 같은 차량이 다음 구간으로 이어 달리면 그대로 타고 간다
			var prev := tr
			var c := tr.continuation
			var depth := 0
			while c != null and not c.cancelled and depth < 6:
				var cs := prev.station_at(prev.last_index())
				for j in range(1, c.stops.size()):
					if not c.stops_at_index(j):
						continue
					var sj := c.station_at(j)
					var a := c.arr(j)
					if a < best.get(sj, INF):
						best[sj] = a
						_heap_push(heap, [a, sj])
						arrive_dir[sj] = c.direction
						arrive_plat[sj] = c.platform_at(j)
						via[sj] = { "train": c, "from_index": 0, "to_index": j, "from_station": cs }
				prev = c
				c = c.continuation
				depth += 1

	if goal.is_empty():
		return { "arrival": INF, "legs": [] }
	var legs: Array[Dictionary] = []
	var node := goal
	while via.has(node):
		var leg: Dictionary = via[node]
		legs.push_front(leg)
		node = leg["from_station"]
	return { "arrival": best[goal], "legs": legs }


static func _heap_push(h: Array, e: Array) -> void:
	h.append(e)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if float(h[p][0]) <= float(e[0]):
			break
		h[i] = h[p]
		i = p
	h[i] = e


static func _heap_pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if h.is_empty():
		return top
	var i := 0
	var n := h.size()
	while true:
		var c := i * 2 + 1
		if c >= n:
			break
		if c + 1 < n and float(h[c + 1][0]) < float(h[c][0]):
			c += 1
		if float(h[c][0]) >= float(last[0]):
			break
		h[i] = h[c]
		i = c
	h[i] = last
	return top
