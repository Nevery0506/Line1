class_name RoutePlanner
extends RefCounted
## 시간표 기반 최단 도착 경로 탐색 (시간 의존 다익스트라).
## 용도: 미션 난이도 검증, 자동 플레이 테스트, 게임 내 힌트 기능.

const SWITCH_PLATFORM_SEC := GameSession.PLATFORM_SWITCH_SEC

var scheduler: TrainScheduler
var _by_station: Dictionary = {}  ## station_id -> Array[[Train, index]]


func _init(sch: TrainScheduler) -> void:
	scheduler = sch
	for tr in sch.trains:
		for i in tr.stops.size():
			if not tr.stops_at_index(i) or i == tr.last_index():
				continue
			var sid := tr.station_at(i)
			if not _by_station.has(sid):
				_by_station[sid] = []
			(_by_station[sid] as Array).append([tr, i])


## from_id 승강장(direction 방향)에 시각 t에 있을 때 to_id까지 가장 빨리 도착하는 방법.
## 반환: { "arrival": float(도달 불가면 INF), "legs": [{ "train", "from_index", "to_index" }] }
func plan(from_id: String, direction: int, t: float, to_id: String) -> Dictionary:
	var best: Dictionary = { from_id: t }
	var arrive_dir: Dictionary = { from_id: direction }
	var via: Dictionary = {}
	var done: Dictionary = {}
	while true:
		var u := ""
		var u_time := INF
		for sid: String in best:
			if not done.has(sid) and best[sid] < u_time:
				u = sid
				u_time = best[sid]
		if u.is_empty() or u == to_id:
			break
		done[u] = true
		for entry: Array in _by_station.get(u, []):
			var tr: Train = entry[0]
			var i: int = entry[1]
			var buffer := 0.0 if tr.direction == arrive_dir[u] else SWITCH_PLATFORM_SEC
			if tr.dep(i) < u_time + buffer:
				continue
			for j in range(i + 1, tr.stops.size()):
				if not tr.stops_at_index(j):
					continue
				var sj := tr.station_at(j)
				var a := tr.arr(j)
				if a < best.get(sj, INF):
					best[sj] = a
					arrive_dir[sj] = tr.direction
					via[sj] = { "train": tr, "from_index": i, "to_index": j, "from_station": u }

	if not best.has(to_id):
		return { "arrival": INF, "legs": [] }
	var legs: Array[Dictionary] = []
	var node := to_id
	while via.has(node):
		var leg: Dictionary = via[node]
		legs.push_front(leg)
		node = leg["from_station"]
	return { "arrival": best[to_id], "legs": legs }
