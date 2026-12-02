class_name RoutePlanner
extends RefCounted
## 시간표 기반 최단 도착 경로 탐색 (시간 의존 다익스트라).
## 용도: 미션 난이도 검증, 자동 플레이 테스트, 게임 내 힌트 기능.

const SWITCH_PLATFORM_SEC := GameSession.PLATFORM_SWITCH_SEC
const SAME_DIR_SEC := GameSession.PLATFORM_SAME_DIR_SEC

var scheduler: TrainScheduler
## station_id -> { "계통id|방향" -> Array[[Train, index]] (출발 순서) }
## 같은 계통·같은 방향 열차는 서로 앞지르지 않으므로, 역마다 계통·방향별로 '처음 탈 수 있는 열차'만 보면 된다.
var _by_station: Dictionary = {}


func _init(sch: TrainScheduler) -> void:
	scheduler = sch
	for tr in sch.trains:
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
	while true:
		var u := ""
		var u_time := INF
		for sid: String in best:
			if not done.has(sid) and best[sid] < u_time:
				u = sid
				u_time = best[sid]
		if u.is_empty():
			break
		if u == to_id or scheduler.network.station_name(u) == to_name:
			goal = u   # 같은 이름 역(다른 호선 승강장)에 닿아도 도착
			break
		done[u] = true
		var net := scheduler.network
		for v: String in net.transfer_targets(u):
			var tv := u_time + net.transfer_time(u, v)
			if tv < best.get(v, INF):
				best[v] = tv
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
					arrive_dir[sj] = tr.direction
					arrive_plat[sj] = tr.platform_at(j)
					via[sj] = { "train": tr, "from_index": i, "to_index": j, "from_station": u }

	if goal.is_empty():
		return { "arrival": INF, "legs": [] }
	var legs: Array[Dictionary] = []
	var node := goal
	while via.has(node):
		var leg: Dictionary = via[node]
		legs.push_front(leg)
		node = leg["from_station"]
	return { "arrival": best[goal], "legs": legs }
