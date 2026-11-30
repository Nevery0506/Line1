class_name TrainScheduler
extends RefCounted
## 운행계통으로부터 열차를 만들고, 시간이 흐름에 따라 도착/출발 신호를 낸다.

signal train_arrived(train: Train, index: int)
signal train_departed(train: Train, index: int)

var network: RailNetwork
var trains: Array[Train] = []
var _next_id: int = 1


func _init(net: RailNetwork) -> void:
	network = net


## [from_sec, to_sec] 사이에 출발하는 모든 열차를 생성한다.
## rng가 있으면 일부 열차에 무작위 지연을 준다.
func build(from_sec: float, to_sec: float, rng: RandomNumberGenerator = null,
		random_delay_chance: float = 0.25, random_delay_max: float = 180.0) -> void:
	trains.clear()
	for sp in network.services:
		for dir: int in [Train.Dir.DOWN, Train.Dir.UP]:
			var offset: float = sp.down_offset_sec if dir == Train.Dir.DOWN else sp.up_offset_sec
			var t: float = sp.first_sec + offset
			var seq := 0
			while t <= sp.last_sec + offset:
				if t >= from_sec and t <= to_sec:
					var tr := _make_train(sp, dir, t, seq)
					if rng != null and rng.randf() < random_delay_chance:
						tr.delay_from(-INF, rng.randf_range(30.0, random_delay_max))
					trains.append(tr)
				t += sp.headway_sec
				seq += 1
	trains.sort_custom(func(a: Train, b: Train) -> bool: return a.dep(0) < b.dep(0))


func _make_train(sp: ServicePattern, dir: int, start_sec: float, seq: int) -> Train:
	var tr := Train.new()
	tr.id = _next_id
	_next_id += 1
	tr.service = sp
	tr.direction = dir
	tr.dest_label = sp.label_for(dir, seq)
	var route := sp.route_for(dir)
	var t := start_sec - sp.dwell_sec  # 시발역에서 정차 시간만큼 미리 들어와 대기
	for i in route.size():
		var sid := route[i]
		var is_stop := sp.stops_at(sid)
		if i > 0:
			t += network.run_time(route[i - 1], sid) * sp.run_factor
		var arr_t := t
		var dep_t := t
		if is_stop and i < route.size() - 1:
			dep_t = t + sp.dwell_sec
		tr.add_stop(sid, arr_t, dep_t, is_stop)
		t = dep_t
	return tr


## 신호 없이 시각 t까지의 이벤트를 소화한다 (게임 시작 시 사용).
func sync_to(t: float) -> void:
	for tr in trains:
		tr.event_cursor = 0
		_advance(tr, t, false)


## prev_t → now 사이에 일어난 도착/출발을 신호로 알린다.
func update(_prev_t: float, now: float) -> void:
	for tr in trains:
		_advance(tr, now, true)


func _advance(tr: Train, now: float, emit_signals: bool) -> void:
	var n := tr.stops.size()
	while tr.event_cursor < n * 2:
		var k := tr.event_cursor
		var i := k >> 1
		var is_dep := (k & 1) == 1
		var t := tr.dep(i) if is_dep else tr.arr(i)
		if t > now:
			break
		tr.event_cursor += 1
		if not emit_signals or not tr.stops_at_index(i):
			continue
		if is_dep:
			if i < n - 1:
				train_departed.emit(tr, i)
		else:
			train_arrived.emit(tr, i)


## 시각 t에 station_id 승강장(direction 방향)에 서 있어 탈 수 있는 열차들.
func trains_dwelling_at(station_id: String, direction: int, t: float) -> Array[Train]:
	var out: Array[Train] = []
	for tr in trains:
		if tr.direction != direction:
			continue
		var i := tr.index_of(station_id)
		if i < 0 or i == tr.last_index() or not tr.stops_at_index(i):
			continue
		if tr.arr(i) <= t and t <= tr.dep(i):
			out.append(tr)
	return out


## 전광판용: station_id 승강장(direction 방향)에 정차할 다음 열차들.
## 반환: [{ "train": Train, "eta": 도착까지 남은 초(음수면 이미 도착), "dwelling": bool }]
func upcoming(station_id: String, direction: int, t: float, limit: int = 3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for tr in trains:
		if tr.direction != direction:
			continue
		var i := tr.index_of(station_id)
		if i < 0 or i == tr.last_index() or not tr.stops_at_index(i):
			continue
		if tr.dep(i) < t:
			continue
		out.append({ "train": tr, "eta": tr.arr(i) - t, "dwelling": tr.arr(i) <= t })
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["eta"] < b["eta"])
	return out.slice(0, limit)


func delay_train(tr: Train, t: float, sec: float) -> void:
	tr.delay_from(t, sec)
