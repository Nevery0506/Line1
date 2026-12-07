class_name TrainScheduler
extends RefCounted
## 운행계통으로부터 열차를 만들고, 하루 운행을 "사건 순서대로" 시뮬레이션해 각 열차의 도착/출발 시각을 정한다.
##
## 운행 규칙
##  1. 한 역(방향·들어오는 선로별)에는 한 열차만 선다. 뒤 열차는 앞 열차가 떠난 뒤 FOLLOW_GAP_SEC이 지나야
##     들어온다. 역과 역 사이에서도 먼저 들어간 열차가 먼저 나온다 → 완행끼리 추월·추돌하지 않는다.
##  2. 급행이 "통과하는 역"에 선 완행을 따라잡으면 옆 선로로 먼저 지나가고, 완행은 급행이 완전히 지나갈 때까지
##     기다린다 (hold = "express"). 지연으로 순서가 섞여도 급행이 먼저 간다.
##     급행이 "서는 역"에 완행이 서 있으면 급행은 어쩔 수 없이 완행이 떠난 뒤에 들어온다.
##     10분 이상 늦은 완행은 바로 뒤에 급행이 오고 있으면, 급행이 통과하는 역에서 미리 기다려 급행을 먼저 보낸다.
##  3. 운행 장애(block_station)·열차 지연(delay_train)은 "그 시각 이후"에만 영향을 주는 입력으로 기록하고
##     하루를 다시 시뮬레이션한다. 사건 순서대로 처리하므로 이미 지난 일은 바뀌지 않는다.
##  4. 30분 이상 늦어질 열차는 3~5 정거장 앞에서 운행을 끝내고(행선지 변경) 반대 방향으로 돌아간다.
##  5. 종착역에서는 Train.TERMINUS_SEC 동안 문을 열고 서 있다가, 회차 열차로 다시 출발하거나 차고지로 들어간다.
##     도착이 늦어 회차할 시간이 없으면 다음 열차는 예비 차량으로 제시간에 출발한다.

signal train_arrived(train: Train, index: int)
signal train_departed(train: Train, index: int)
signal train_short_turned(train: Train, index: int)   ## 지연으로 행선지가 바뀜

const FOLLOW_GAP_SEC := 60.0       ## 앞 열차가 역을 떠난 뒤 다음 열차가 들어오기까지
const ENTRY_GAP_SEC := 30.0        ## 같은 구간에 잇달아 들어가는 최소 간격
const OVERTAKE_GAP_SEC := 30.0     ## 급행이 떠난 뒤 대피한 완행이 출발하기까지
const SETTLE_SEC := 10.0           ## 앞 열차가 역에 완전히 선 뒤 뒤 열차(급행)가 옆 선로로 들어오기까지
const POLL_SEC := 15.0             ## 기다리는 열차가 다시 확인하는 간격
const TURNAROUND_MIN_SEC := 180.0  ## 종착 후 반대 방향으로 다시 출발하기까지 최소 시간
const TURNAROUND_MAX_SEC := 2700.0
const TURNAROUND_CHANCE := 0.6     ## 종착 후 회차할 확률 (나머지는 차고지로)
const SHORT_TURN_DELAY_SEC := 1800.0
const YIELD_WINDOW_SEC := 240.0    ## 급행 통과역에 선 완행: 바로 뒤 급행이 이 시간 안에 닿으면 먼저 보낸다
const YIELD_MAX_WAIT_SEC := 300.0  ## 대피하며 급행을 기다리는 최대 시간 (급행이 다른 일로 묶이면 그냥 출발)

const EV_READY := 0    ## 역에서 출발 준비 끝 (출발 시도)
const EV_ARRIVE := 1   ## 다음 역 도착 시도

var network: RailNetwork
var closures: Array[Dictionary] = []   ## 열차 사고 구간 통제 { stations, edges, from, until, cause }
var trains: Array[Train] = []
var rng := RandomNumberGenerator.new()
var blocks: Array[Dictionary] = []  ## 운행 장애: { station, dirs, from, until, cause }
var _next_id: int = 1

var _heap: Array = []
var last_event_count := 0   ## 마지막 시뮬레이션의 사건 수 (성능 점검용)
var deadlocks: int = 0   ## 시뮬레이션이 끝나지 않은 횟수 (시험용)
var _limited: Dictionary = {}   ## "역|방향" -> 특급이 그 역에 닿는 시각들
var _limited_stop: Dictionary = {}   ## "역|방향" -> 특급이 서는 역
const LIMITED_RECOVER := 0.7    ## 늦은 특급은 다음 구간을 이 비율까지 빨리 달려 지연을 만회한다
const BLOCK_POLL_SEC := 8.0      ## 앞 구간이 비었는지 다시 보는 간격
const LIMITED_YIELD_SEC := 60.0   ## 다음 역에 특급이 이 안에 닿으면 출발하지 않고 기다린다
const LIMITED_AFTER_SEC := 20.0   ## 특급이 지나간 뒤 출발까지
var _counter := 0
var _stations: Dictionary = {}   ## "역|방향|들어온역" -> { "present": Array[Train], "last_dep": float }
var _segments: Dictionary = {}   ## "a|b|방향" -> { "queue": Array[Train], "last_entry": float }


func _init(net: RailNetwork) -> void:
	network = net


# ── 열차 만들기 ────────────────────────────────────────────

## [from_sec, to_sec] 사이에 출발하는 모든 열차를 만들고 하루를 시뮬레이션한다.
## random이 있으면 일부 열차가 시발역에서 늦게 출발한다(그날의 무작위 지연).
## active_from: 이 시각 전에 이미 종착하는 열차는 만들지 않는다 (게임 시작 전에 끝난 열차는 볼 일이 없다)
func build(from_sec: float, to_sec: float, random: RandomNumberGenerator = null,
		random_delay_chance: float = 0.25, random_delay_max: float = 180.0, active_from: float = -INF) -> void:
	trains.clear()
	blocks.clear()
	_key_cache.clear()
	_idx_ok = false
	if random != null:
		rng.seed = random.randi()
	for sp in network.services:
		for dir: int in [Train.Dir.DOWN, Train.Dir.UP]:
			var offset: float = sp.down_offset_sec if dir == Train.Dir.DOWN else sp.up_offset_sec
			var t: float = sp.first_sec + offset
			var seq := 0
			while t <= sp.last_sec + offset:
				if t >= from_sec and t <= to_sec:
					var tr := _make_trip(sp, dir, sp.route_for(dir), t, sp.label_for(dir, seq))
					tr.seq = seq
					if tr.arr(tr.last_index()) + 1800.0 >= active_from:
						trains.append(tr)
				t += sp.headway_sec
				seq += 1
	trains.sort_custom(func(a: Train, b: Train) -> bool: return a.base_dep < b.base_dep)
	_link_turnarounds()
	_link_continuations()
	# 무작위 지연 없이 돌린 결과(합류·급행 대피 포함)가 공식 시간표
	simulate()
	for tr in trains:
		_freeze_plan(tr)
	if random != null:
		for tr in trains:
			if random.randf() < random_delay_chance and not tr.is_limited():   # 특급은 늦지 않는다
				tr.base_dep += random.randf_range(30.0, random_delay_max)
		simulate()


var _route_cache: Dictionary = {}   ## "계통|방향" -> [주행시간 배열, 정차 여부 배열] (같은 계통 열차끼리 공유)
var _key_cache: Dictionary = {}     ## 열차 id -> [역 점유 키 배열, 구간 키 배열] (시뮬레이션할 때마다 다시 만들지 않는다)


func _make_trip(sp: ServicePattern, dir: int, route: PackedStringArray, start_sec: float, label: String) -> Train:
	var tr := Train.new()
	tr.id = _next_id
	_next_id += 1
	tr.service = sp
	tr.direction = dir
	tr.dest_label = label
	tr.base_dep = start_sec
	tr.dwell_sec = sp.dwell_sec
	var t := start_sec - sp.dwell_sec
	var ck := "%s|%d|%d" % [sp.id, dir, route.size()]
	if not _route_cache.has(ck):
		var runs: Array = [0.0]
		var stops_v: Array = []
		for i in route.size():
			stops_v.append(sp.stops_at(route[i]) or i == 0 or i == route.size() - 1)
			if i > 0:
				runs.append(network.run_time(route[i - 1], route[i]) * sp.run_factor)
		_route_cache[ck] = [runs, stops_v]
	var cached: Array = _route_cache[ck]
	for i in route.size():
		var sid := route[i]
		var is_stop: bool = cached[1][i]
		if i > 0:
			var r: float = cached[0][i]
			tr.run_sec.append(r)
			t += r
		var dep_t := t
		if is_stop:
			dep_t = t + (sp.dwell_sec if i < route.size() - 1 else Train.TERMINUS_SEC)
		tr.add_stop(sid, t, dep_t, is_stop)
		t = dep_t
	return tr


func _freeze_plan(tr: Train) -> void:
	for st in tr.stops:
		st["arr0"] = st["arr"]
		st["dep0"] = st["dep"]
	tr.planned = true


## 종착한 열차가 같은 계통의 반대 방향 열차로 다시 출발하도록 짝을 짓는다 (나머지는 차고지로).
func _link_turnarounds() -> void:
	# 계통·방향·출발역별 열차 목록 (모든 열차 쌍을 비교하지 않게)
	var starts: Dictionary = {}
	for other in trains:
		var k := "%s|%d|%s" % [other.service.id, other.direction, other.station_at(0)]
		if not starts.has(k):
			starts[k] = []
		(starts[k] as Array).append(other)
	for tr in trains:
		if tr.service.loop or rng.randf() > TURNAROUND_CHANCE:
			continue   # 순환선은 반대 방향으로 회차하지 않는다
		var end_station := tr.station_at(tr.last_index())
		var end_t := tr.arr(tr.last_index())
		var best: Train = null
		var opp := Train.Dir.UP if tr.direction == Train.Dir.DOWN else Train.Dir.DOWN
		for other: Train in starts.get("%s|%d|%s" % [tr.service.id, opp, end_station], []):
			if other.linked_from != null:
				continue
			var gap := other.base_dep - end_t
			if gap >= TURNAROUND_MIN_SEC and gap <= TURNAROUND_MAX_SEC and (best == null or other.base_dep < best.base_dep):
				best = other
		if best != null:
			tr.turnaround = best
			best.linked_from = tr


## 순환선 구간 열차: 종착역에서 같은 방향으로 출발하는 다음 구간 열차와 이어 준다 (같은 차량이 계속 달린다)
func _link_continuations() -> void:
	var starts: Dictionary = {}
	for tr in trains:
		if not tr.service.loop:
			continue
		var k := "%d|%s" % [tr.direction, tr.station_at(0)]
		if not starts.has(k):
			starts[k] = []
		(starts[k] as Array).append(tr)
	for k: String in starts:
		(starts[k] as Array).sort_custom(func(a: Train, b: Train) -> bool: return a.base_dep < b.base_dep)
	for tr in trains:   # 출발 순서대로 (차량 번호가 앞에서 뒤로 이어지게)
		if not tr.service.loop:
			continue
		var end_t := tr.arr(tr.last_index())
		var best: Train = null
		for o: Train in starts.get("%d|%s" % [tr.direction, tr.station_at(tr.last_index())], []):
			if o.continued_from != null or o.base_dep < end_t - 30.0:
				continue
			if o.base_dep <= end_t + 200.0:
				best = o
			break
		if best != null:
			tr.continuation = best
			best.continued_from = tr
			best.vehicle = tr.vehicle_id()


# ── 운행 시뮬레이션 ────────────────────────────────────────

## 하루 전체를 처음부터 다시 시뮬레이션해 모든 열차의 arr/dep와 hold를 다시 쓴다.
## 호선끼리는 선로를 함께 쓰지 않으므로 호선마다 따로(여러 스레드에서 동시에) 시뮬레이션한다.
var parallel := true
var sim_until := INF   ## 이 시각 뒤의 사건은 시뮬레이션하지 않는다 (게임이 그 뒤를 볼 일이 없다)
var _children: Dictionary = {}   ## 호선 -> 그 호선만 시뮬레이션하는 TrainScheduler


## lines: 다시 계산할 호선들 ({"4": true}). 비우면 모든 호선. 지연·장애는 그 호선에만 영향을 주므로
## 게임 중에는 그 호선만 다시 계산해 화면이 멈추지 않게 한다.
func simulate(lines: Dictionary = {}) -> void:
	_idx_ok = false   # 행선지 변경 등으로 역 목록이 바뀌었을 수 있다
	# 특급: 다른 열차는 특급이 지나갈 때 역에서 비켜 준다 (특급 시간표 기준).
	# 특급이 서는 역에서는 비켜 서지 않고 먼저 떠나 승강장을 비워 준다
	_limited.clear()
	_limited_stop.clear()
	for tr in trains:
		if not tr.is_limited():
			continue
		for i in range(1, tr.stops.size()):
			var lk := "%s|%d" % [tr.station_at(i), tr.direction]
			if not _limited.has(lk):
				_limited[lk] = []
			(_limited[lk] as Array).append(tr.arr0(i) if tr.planned else tr.arr(i))
			if tr.stops_at_index(i):
				_limited_stop[lk] = true
	var groups: Dictionary = {}
	for tr in trains:
		var l := network.line_group(tr.station_at(0))
		if not lines.is_empty() and not lines.has(l):
			continue
		if not groups.has(l):
			groups[l] = []
		(groups[l] as Array).append(tr)
	if lines.is_empty() and (not parallel or groups.size() < 2):
		_simulate_local()
		return
	var subs: Array = []
	for l: String in groups:
		var c: TrainScheduler = _children.get(l, null)
		if c == null:
			c = TrainScheduler.new(network)
			c.parallel = false
			_children[l] = c
		c.trains.assign(groups[l])
		c.blocks = blocks
		c.sim_until = sim_until
		c._limited = _limited
		c._limited_stop = _limited_stop
		subs.append(c)
	# 큰 호선부터 맡겨 스레드가 고르게 일하도록
	subs.sort_custom(func(x: TrainScheduler, y: TrainScheduler) -> bool: return x.trains.size() > y.trains.size())
	if subs.size() == 1 or not parallel:
		for c: TrainScheduler in subs:
			c._simulate_local()
	else:
		var task := WorkerThreadPool.add_group_task(func(k: int) -> void: (subs[k] as TrainScheduler)._simulate_local(), subs.size(), -1, true)
		WorkerThreadPool.wait_for_group_task_completion(task)
	last_event_count = 0
	for c: TrainScheduler in subs:
		last_event_count += c.last_event_count


func _simulate_local() -> void:
	_heap.clear()
	_hk.clear()
	_counter = 0
	_stations.clear()
	_segments.clear()
	for tr in trains:
		tr.sim = { "applied": {}, "wait_for": null, "wait_since": 0.0, "yielded": {}, "arr_at": {}, "dep_at": {} }
		for st in tr.stops:
			st["hold"] = ""
			st["hold_cause"] = ""
			st["wait_from"] = -1.0
	for tr in trains:
		if tr.is_return_trip and tr.linked_from != null:
			continue  # 들어오는 열차가 종착할 때 출발 준비를 시작한다 (짝이 없어진 회차 열차는 시간표대로 출발)
		tr.stops[0]["arr"] = tr.base_dep - tr.dwell_sec
		_push(tr.base_dep, EV_READY, tr, 0)
	var guard := 0
	while not _heap.is_empty() and guard < 400000:
		guard += 1
		var ev: Array = _pop()
		if float(ev[0]) > sim_until:
			break
		var tr: Train = ev[3]
		if ev[2] == EV_READY:
			_on_ready(ev[0], tr, ev[4])
		else:
			_on_arrive(ev[0], tr, ev[4])
	if guard >= 400000:
		deadlocks += 1
		push_error("운행 시뮬레이션이 끝나지 않습니다 (교착)")
	last_event_count = guard
	if not _heap.is_empty():
		_settle_tail()
	for tr in trains:
		if not tr.planned:
			_freeze_plan(tr)
		tr.total_delay = maxf(0.0, tr.arr(tr.last_index()) - tr.arr0(tr.last_index()))


func _on_ready(t: float, tr: Train, i: int) -> void:
	if tr.is_limited():
		_limited_ready(t, tr, i)
		return
	var t0 := t
	t = _apply_extra_delays(tr, t)
	if t > t0:
		_push(t, EV_READY, tr, i)   # 지연(문 끼임 등): 그 시각에 다시 출발 준비
		return
	var sid := tr.station_at(i)
	# 회차 열차: 들어오는 열차가 제때 도착했는지 확인
	if i == 0 and tr.linked_from != null and not tr.is_return_trip:
		var inc := tr.linked_from
		var inc_end: float = inc.sim.get("arrived_end", INF)
		if inc_end + TURNAROUND_MIN_SEC <= t:
			tr.stops[0]["arr"] = inc_end
		else:
			inc.sim["no_turnaround"] = true   # 늦어서 차고지로. 이 열차는 예비 차량으로 출발
	# 순환선 이어 달리기: 앞 구간 열차가 이 역에 닿은 뒤 정차 시간만큼 서 있다가 출발한다
	if i == 0 and tr.continued_from != null:
		var inc := tr.continued_from
		var inc_end: float = inc.sim.get("arrived_end", INF)
		if inc_end == INF:
			if not inc.cancelled and t - tr.base_dep < 1800.0 and t < sim_until:
				_mark_hold(tr, i, "gap")
				_push(t + 5.0, EV_READY, tr, i)
				return
		else:
			tr.stops[0]["arr"] = inc_end
			if t < inc_end + tr.dwell_sec:
				_push(inc_end + tr.dwell_sec, EV_READY, tr, i)
				return
	# 특급이 곧 이 역을 지나가면(또는 선다면) 먼저 보낸다 (특급은 절대 늦지 않는다)
	# (특급이 바로 뒤에서 이 역을 서지 않고 지나갈 때만. 특급이 서는 역이면 먼저 떠나 승강장을 비운다)
	if i < tr.last_index() and not _limited.is_empty() and not tr.is_limited() \
			and not _limited_stop.has("%s|%d" % [sid, tr.direction]):
		var lt: Array = _limited.get("%s|%d" % [sid, tr.direction], [])
		for p: float in lt:
			if p >= t and p <= t + LIMITED_YIELD_SEC:
				_mark_hold(tr, i, "limited")
				_push(p + LIMITED_AFTER_SEC, EV_READY, tr, i)
				return
	# 종착: 문 닫고 차고지 또는 회차 (운행이 끝나는 열차는 장애에 묶이지 않는다 → 회차 열차도 제때 준비)
	if i == tr.last_index():
		_depart(t, tr, i, _skey(tr, i))
		var nxt := tr.turnaround
		if nxt != null and nxt.is_return_trip:
			nxt.stops[0]["arr"] = tr.arr(i)
			_push(tr.arr(i) + TURNAROUND_MIN_SEC + nxt.dwell_sec, EV_READY, nxt, 0)
		return
	# 운행 장애로 막힌 역
	var blocked_until := _blocked_until(sid, tr.direction, t)
	if blocked_until > t:
		_mark_hold(tr, i, "incident")
		if tr.stops_at_index(i):
			tr.stops[i]["hold_cause"] = _block_cause(sid, tr.direction, t)
		_push(blocked_until, EV_READY, tr, i)
		return
	# 급행에게 순서를 양보 중
	var wf: Train = tr.sim["wait_for"]
	if wf != null:
		var their_dep: float = (wf.sim["dep_at"] as Dictionary).get(sid, INF)
		var right_behind := i > 0 and (_segment(tr, i - 1)["queue"] as Array).has(wf)   # 급행이 바로 앞 구간까지 왔다
		if their_dep == INF and (t - float(tr.sim["wait_since"]) < YIELD_MAX_WAIT_SEC or right_behind):
			_mark_hold(tr, i, "express")
			_push(t + POLL_SEC, EV_READY, tr, i)
			return
		if their_dep == INF:
			their_dep = -INF   # 급행이 너무 늦다: 더 기다리지 않고 출발
			tr.stops[i]["hold"] = "gap"   # 급행을 먼저 보내지 못했으니 간격 조정으로
		tr.sim["wait_for"] = null
		if their_dep + OVERTAKE_GAP_SEC > t:
			_mark_hold(tr, i, "express")
			_push(their_dep + OVERTAKE_GAP_SEC, EV_READY, tr, i)
			return
	# 급행 통과역에 선 완행: 바로 뒤로 급행이 다가오면 기다렸다가 먼저 보낸다 (역마다 최대 1대)
	if not tr.is_express() and i > 0 and i < tr.last_index() and tr.stops_at_index(i) \
			and not (tr.sim["yielded"] as Dictionary).has(i):
		var e := _express_right_behind(tr, i)
		if e != null and _eta(e, tr.station_at(i - 1), t) - t <= YIELD_WINDOW_SEC:
			(tr.sim["yielded"] as Dictionary)[i] = true
			tr.sim["wait_for"] = e
			tr.sim["wait_since"] = t
			_mark_hold(tr, i, "express")
			_push(t + POLL_SEC, EV_READY, tr, i)
			return
	var st_key := _skey(tr, i)
	# 역과 역 사이에는 한 번에 한 대만: 앞 열차가 그 구간에 있으면 이 역에서 문을 연 채 기다렸다가,
	# 앞 열차가 다음 역에 들어가 구간이 비면 문을 닫고 출발한다 (역 사이에서 기다리는 열차는 최대 1대, 추월 불가)
	var seg := _segment(tr, i)
	if not (seg["queue"] as Array).is_empty():
		_mark_hold(tr, i, "gap")
		_push(t + BLOCK_POLL_SEC, EV_READY, tr, i)
		return
	# 같은 구간에 너무 붙어서 들어가지 않는다
	if seg["last_entry"] > t - ENTRY_GAP_SEC:
		_mark_hold(tr, i, "gap")
		_push(maxf(float(seg["last_entry"]) + ENTRY_GAP_SEC, t + 0.1), EV_READY, tr, i)   # 소수점 반올림으로 같은 시각에 다시 넣으면 끝없이 돈다
		return
	_depart(t, tr, i, st_key)
	(seg["queue"] as Array).append(tr)
	seg["last_entry"] = t
	_push(t + tr.run_sec[i], EV_ARRIVE, tr, i + 1)


## 시뮬레이션 끝(sim_until) 뒤의 남은 정차 시각을 앞에서부터 이어 맞춘다 (도착이 출발보다 앞서는 일 없게)
func _settle_tail() -> void:
	for tr in trains:
		if tr.sim.has("arrived_end"):
			continue   # 끝까지 시뮬레이션된 열차는 그대로
		for i in range(1, tr.stops.size()):
			var min_arr := tr.dep(i - 1) + tr.run_sec[i - 1] * (LIMITED_RECOVER if tr.is_limited() else 1.0)
			if tr.arr(i) < min_arr:
				tr.stops[i]["arr"] = min_arr
			var stay := 0.0
			if i == tr.last_index():
				stay = Train.TERMINUS_SEC
			elif tr.stops_at_index(i):
				stay = tr.dwell_sec
			if tr.dep(i) < tr.arr(i) + stay:
				tr.stops[i]["dep"] = tr.arr(i) + stay


func _depart(t: float, tr: Train, i: int, st_key: String) -> void:
	tr.stops[i]["dep"] = maxf(t, tr.arr(i))
	(tr.sim["dep_at"] as Dictionary)[tr.station_at(i)] = tr.dep(i)
	if _stations.has(st_key):
		var st: Dictionary = _stations[st_key]
		(st["present"] as Array).erase(tr)
		st["last_dep"] = maxf(st["last_dep"], tr.dep(i))


## 특급 출발: 장애·지연·대피와 상관없이 떠난다. 늦었으면 다음 구간을 더 빨리 달려 만회한다
func _limited_ready(t: float, tr: Train, i: int) -> void:
	var st_key := _skey(tr, i)
	if i == tr.last_index():
		_depart(t, tr, i, st_key)
		return
	# 특급도 역 사이에 다른 열차가 있으면 들어가지 않는다 (역 사이에서는 누구도 앞지르지 못한다)
	var seg := _segment(tr, i)
	if not (seg["queue"] as Array).is_empty():
		_mark_hold(tr, i, "gap")
		_push(t + BLOCK_POLL_SEC, EV_READY, tr, i)
		return
	_depart(t, tr, i, st_key)
	(seg["queue"] as Array).append(tr)
	seg["last_entry"] = t
	var run: float = tr.run_sec[i]
	if tr.planned:
		var late := t - tr.dep0(i)
		if late > 0.0:
			run = maxf(run * LIMITED_RECOVER, run - late)
	_push(t + run, EV_ARRIVE, tr, i + 1)


## 특급 도착: 서지 않는 역은 그냥 지나가고, 서는 역은 승강장에 다른 열차가 있으면 떠난 뒤 들어간다
func _limited_arrive(t: float, tr: Train, b: int) -> void:
	var sid := tr.station_at(b)
	var q: Array = _segment(tr, b - 1)["queue"]
	if not tr.stops_at_index(b) and b < tr.last_index():
		q.erase(tr)
		tr.stops[b]["arr"] = t
		tr.stops[b]["dep"] = t
		(tr.sim["arr_at"] as Dictionary)[sid] = t
		(tr.sim["dep_at"] as Dictionary)[sid] = t
		_push(t, EV_READY, tr, b)
		return
	var st := _station(_skey(tr, b))
	var present: Array = st["present"]
	if not present.is_empty():
		_mark_hold(tr, b, "gap")
		_push(t + 5.0, EV_ARRIVE, tr, b)
		return
	if float(st["last_dep"]) > t - FOLLOW_GAP_SEC:
		_push(maxf(float(st["last_dep"]) + FOLLOW_GAP_SEC, t + 0.1), EV_ARRIVE, tr, b)   # 소수점 반올림으로 같은 시각에 다시 넣으면 끝없이 돈다
		return
	q.erase(tr)
	tr.stops[b]["arr"] = t
	(tr.sim["arr_at"] as Dictionary)[sid] = t
	present.append(tr)
	if b == tr.last_index():
		tr.sim["arrived_end"] = t
		_push(t + Train.TERMINUS_SEC, EV_READY, tr, b)
		return
	var ready := t + tr.dwell_sec
	if tr.planned:
		ready = maxf(ready, float(tr.stops[b]["dep0"]))
	_push(ready, EV_READY, tr, b)


func _on_arrive(t: float, tr: Train, b: int) -> void:
	if tr.is_limited():
		_limited_arrive(t, tr, b)
		return
	# 처음 역에 닿으려던 시각: 이후 들어가지 못하고 기다린 시간은 역 앞 신호 대기(차내 풍경도 멈춘다)
	if float(tr.stops[b].get("wait_from", -1.0)) < 0.0:
		tr.stops[b]["wait_from"] = t
	var t0 := t
	t = _apply_extra_delays(tr, t)
	if t > t0:
		_push(t, EV_ARRIVE, tr, b)   # 역 사이에서 늦어졌다: 그 시각에 다시 도착 시도 (그동안 구간은 이 열차가 차지)
		return
	var sid := tr.station_at(b)
	var seg := _segment(tr, b - 1)
	var q: Array = seg["queue"]
	# 역 사이에서는 먼저 들어간 열차가 먼저 나온다
	if not q.is_empty() and q[0] != tr:
		var ahead: Train = q[0]
		var ahead_arr: float = (ahead.sim["arr_at"] as Dictionary).get(sid, INF)
		_push(maxf(t + 1.0, ahead_arr + SETTLE_SEC) if ahead_arr < INF else t + POLL_SEC, EV_ARRIVE, tr, b)
		return
	var st := _station(_skey(tr, b))
	var present: Array = st["present"]
	var occupied: bool = not present.is_empty() or float(st["last_dep"]) > t - FOLLOW_GAP_SEC
	if occupied:
		if tr.is_express() and not tr.stops_at_index(b) and not present.is_empty() and _all_local(present):
			# 급행 추월(급행이 통과하는 역에서만): 완행이 완전히 선 뒤 옆 선로로 지나가고, 완행은 그동안 기다린다
			var settled := -INF
			var can := true
			for p: Train in present:
				var pi := p.index_of(sid)
				if pi < 0 or pi == p.last_index():
					can = false
				elif (p.sim["yielded"] as Dictionary).has(pi) and p.sim["wait_for"] != tr:
					if p.sim["wait_for"] != null:
						p.sim["wait_for"] = tr   # 기다리던 급행보다 이 급행이 먼저 바로 뒤에 왔다: 이 급행을 먼저 보낸다
						settled = maxf(settled, p.arr(pi) + SETTLE_SEC)
					else:
						can = false   # 이 역에서는 이미 급행 1대를 먼저 보냈다 (역마다 최대 1대)
				else:
					settled = maxf(settled, p.arr(pi) + SETTLE_SEC)
			if can and t < settled:
				_push(settled, EV_ARRIVE, tr, b)
				return
			if can:
				for p: Train in present:
					if p.sim["wait_for"] != tr:
						p.sim["wait_since"] = t
					p.sim["wait_for"] = tr
					(p.sim["yielded"] as Dictionary)[p.index_of(sid)] = true
			else:
				_push(t + POLL_SEC, EV_ARRIVE, tr, b)
				return
		elif present.is_empty():
			_push(maxf(float(st["last_dep"]) + FOLLOW_GAP_SEC, t + 0.1), EV_ARRIVE, tr, b)   # 소수점 반올림으로 같은 시각에 다시 넣으면 끝없이 돈다
			return
		else:
			_push(t + POLL_SEC, EV_ARRIVE, tr, b)
			return
	# 도착
	q.pop_front()
	tr.stops[b]["arr"] = t
	(tr.sim["arr_at"] as Dictionary)[sid] = t
	present.append(tr)
	if b == tr.last_index():
		tr.sim["arrived_end"] = t
		_push(t + Train.TERMINUS_SEC, EV_READY, tr, b)
	elif tr.stops_at_index(b):
		var ready := t + tr.dwell_sec
		if tr.planned:
			ready = maxf(ready, float(tr.stops[b]["dep0"]))   # 시간표보다 일찍 떠나지 않는다
		_push(ready, EV_READY, tr, b)
	else:
		_push(t, EV_READY, tr, b)   # 통과


## tr이 i역에 서 있을 때 "바로 뒤" 열차가 i역을 통과하는 급행이면 그 급행 (사이에 다른 열차가 있으면 null)
func _express_right_behind(tr: Train, i: int) -> Train:
	var sid := tr.station_at(i)
	var prev := tr.station_at(i - 1)
	var seg_key := _seg_key(prev, sid, tr.direction, tr.service.track)
	var e: Train = null
	if _segments.has(seg_key) and not (_segments[seg_key]["queue"] as Array).is_empty():
		e = _segments[seg_key]["queue"][0]          # 앞 구간을 달려오는 첫 열차
	else:
		var prefix := "%s|%d|" % [prev, tr.direction]
		var anyone := false
		for plat in ["1", "2", "3", "TL", "TE"]:
			var k: String = prefix + plat
			if _stations.has(k):
				var present: Array = _stations[k]["present"]
				if not present.is_empty():
					anyone = true
				if present.size() == 1 and e == null:
					e = present[0]                      # 앞 역에 서 있는 열차 (하나뿐일 때)
		if not anyone and i >= 2:
			# 앞 역이 비어 있으면 그 앞 구간을 달려오는 첫 열차 (앞 역 직전까지 다가온 급행)
			var k2 := _seg_key(tr.station_at(i - 2), prev, tr.direction, tr.service.track)
			if _segments.has(k2) and not (_segments[k2]["queue"] as Array).is_empty():
				e = _segments[k2]["queue"][0]
	if e == null or not e.is_express():
		return null
	var k := e.index_of(sid)
	if k <= 0 or e.station_at(k - 1) != prev or e.stops_at_index(k):
		return null
	return e


## 급행 e가 prev(바로 앞 역) 다음 역에 닿을 예상 시각 (시뮬레이션 진행 중 추정)
func _eta(e: Train, prev: String, t: float) -> float:
	var k := e.index_of(prev)
	if k < 0 or k >= e.last_index():
		return INF
	var dep_prev: float = (e.sim["dep_at"] as Dictionary).get(prev, INF)
	if dep_prev == INF:
		# 아직 앞 역에 있거나 오는 중: 그 역을 떠날 시각을 시간표 기준으로 어림
		var arr_prev: float = (e.sim["arr_at"] as Dictionary).get(prev, maxf(t, e.arr(k)))
		dep_prev = maxf(t, arr_prev + (e.dwell_sec if e.stops_at_index(k) else 0.0))
	return dep_prev + e.run_sec[k]


func _all_local(present: Array) -> bool:
	for p: Train in present:
		if p.is_express():
			return false
	return true


func _apply_extra_delays(tr: Train, t: float) -> float:
	var applied: Dictionary = tr.sim["applied"]
	for k in tr.extra_delays.size():
		var d: Array = tr.extra_delays[k]
		if not applied.has(k) and t >= float(d[0]):
			applied[k] = true
			t += float(d[1])
	return t


func _blocked_until(station_id: String, direction: int, t: float) -> float:
	var until := -INF
	for b in blocks:
		if b["station"] == station_id and (b["dirs"] as Array).has(direction) and t >= b["from"] and t < b["until"]:
			until = maxf(until, b["until"])
	return until


func _block_cause(station_id: String, direction: int, t: float) -> String:
	for b in blocks:
		if b["station"] == station_id and (b["dirs"] as Array).has(direction) and t >= b["from"] and t < b["until"]:
			return str(b.get("cause", ""))
	return ""


func _mark_hold(tr: Train, i: int, reason: String) -> void:
	if tr.stops_at_index(i) and (tr.hold_reason(i).is_empty() or reason != "gap"):
		tr.stops[i]["hold"] = reason


## 역 점유 키: 역·방향·승강장. 승강장이 하나뿐인 역은 어느 쪽에서 들어오든 한 번에 한 대만 선다.
## 복복선에서 서지 않고 지나가는 열차는 통과선(급행선)을 쓴다 (추월 가능).
func _station_key(tr: Train, i: int) -> String:
	var from := tr.station_at(i - 1) if i > 0 else "-"
	var plat := str(tr.platform_at(i))
	if i > 0 and not tr.stops_at_index(i) and network.is_quad(from, tr.station_at(i)):
		plat = "T" + tr.service.track
	return "%s|%d|%s" % [tr.station_at(i), tr.direction, plat]


## 구간 키: 복복선이면 급행선·완행선이 따로
func _seg_key(a: String, b: String, dir: int, track: String) -> String:
	var key := "%s|%s|%d" % [a, b, dir]
	if network.is_quad(a, b):
		key += "|" + track
	return key


func _station(key: String) -> Dictionary:
	if not _stations.has(key):
		_stations[key] = { "present": [], "last_dep": -INF }
	return _stations[key]


## 열차별로 한 번만 만든 키 (행선지 변경으로 역 수가 바뀌면 다시 만든다)
func _keys_of(tr: Train) -> Array:
	var c: Array = _key_cache.get(tr.id, [])
	if c.is_empty() or (c[0] as PackedStringArray).size() != tr.stops.size():
		var sk := PackedStringArray()
		var gk := PackedStringArray()
		for i in tr.stops.size():
			sk.append(_station_key(tr, i))
			gk.append(_seg_key(tr.station_at(i), tr.station_at(i + 1), tr.direction, tr.service.track) if i < tr.stops.size() - 1 else "")
		c = [sk, gk]
		_key_cache[tr.id] = c
	return c


func _skey(tr: Train, i: int) -> String:
	return (_keys_of(tr)[0] as PackedStringArray)[i]


func _segment(tr: Train, i: int) -> Dictionary:
	var key: String = (_keys_of(tr)[1] as PackedStringArray)[i]
	if not _segments.has(key):
		_segments[key] = { "queue": [], "last_entry": -INF }
	return _segments[key]


## 사건 힙: 우선순위(시각을 ms로 + 넣은 순서)는 숫자 배열에, 사건 내용은 따로 둔다 (비교가 빨라야 한다)
var _hk := PackedFloat64Array()


func _push(t: float, kind: int, tr: Train, i: int) -> void:
	_counter += 1
	var key := roundf(t * 1000.0) * 1048576.0 + float(_counter)
	var ev: Array = [t, _counter, kind, tr, i]
	_hk.append(key)
	_heap.append(ev)
	var c := _hk.size() - 1
	while c > 0:
		var parent := (c - 1) >> 1
		if _hk[parent] <= key:
			break
		_hk[c] = _hk[parent]
		_heap[c] = _heap[parent]
		c = parent
	_hk[c] = key
	_heap[c] = ev


func _pop() -> Array:
	var top: Array = _heap[0]
	var n := _hk.size() - 1
	var key := _hk[n]
	var ev: Array = _heap[n]
	_hk.resize(n)
	_heap.resize(n)
	if n == 0:
		return top
	var c := 0
	while true:
		var l := c * 2 + 1
		if l >= n:
			break
		var r := l + 1
		if r < n and _hk[r] < _hk[l]:
			l = r
		if _hk[l] >= key:
			break
		_hk[c] = _hk[l]
		_heap[c] = _heap[l]
		c = l
	_hk[c] = key
	_heap[c] = ev
	return top


# ── 지연 입력 ──────────────────────────────────────────────

## station_id에서 운행 장애: [t, until] 동안 그 역에서 directions 방향 열차가 출발하지 못한다.
## 뒤따르는 열차는 운행 규칙에 따라 앞 역들에서 줄줄이 기다리고, 30분 이상 늦어지면 행선지를 바꾼다.
func block_station(station_id: String, directions: Array, t: float, until: float, cause: String = "운행 장애") -> void:
	blocks.append({ "station": station_id, "dirs": directions.duplicate(), "from": t, "until": until, "cause": cause })
	var ls := { network.line_group(station_id): true }
	simulate(ls)
	_settle_short_turns(t, ls)


## 열차 tr이 시각 t 이후 sec만큼 늦어진다 (급정거, 문 끼임 등).
func delay_train(tr: Train, t: float, sec: float) -> void:
	if tr.is_limited():
		return   # 특급은 늦지 않는다
	tr.extra_delays.append([t, sec])
	var ls := { network.line_group(tr.station_at(0)): true }
	simulate(ls)
	_settle_short_turns(t, ls)


## station_id 승강장(direction 방향)으로 오는 열차가 sec 동안 묶인다.
func delay_trains_to(station_id: String, direction: int, t: float, sec: float) -> void:
	block_station(station_id, [direction], t, t + sec)


func _settle_short_turns(t: float, lines: Dictionary = {}) -> void:
	for _round in 3:
		if apply_short_turns(t, lines) == 0:
			return
		simulate(lines)


## SHORT_TURN_DELAY_SEC 이상 늦게 떠나게 될 열차는 3~5 정거장 앞에서 운행을 끝내고 반대 방향으로 돌아간다.
## 오래 붙잡히는 역 앞에서 끊어 그 대기에 빠지지 않게 한다. 단축한 열차 수를 돌려준다. (다시 시뮬레이션은 하지 않음)
func apply_short_turns(t: float, lines: Dictionary = {}) -> int:
	var count := 0
	for tr: Train in trains.duplicate():
		if tr.short_turned or tr.dep(tr.last_index()) <= t or tr.is_limited():
			continue
		if not lines.is_empty() and not lines.has(network.line_group(tr.station_at(0))):
			continue   # 다시 계산하지 않은 호선은 건드리지 않는다
		var st := tr.status_at(t)
		var cur: int = st["index"]
		var hold_at := -1
		for i in range(cur, tr.stops.size()):
			if tr.dep(i) > t and tr.dep(i) - float(tr.stops[i]["dep0"]) >= SHORT_TURN_DELAY_SEC:
				hold_at = i
				break
		if hold_at < 0:
			continue
		# 정차 중이면 다음 역부터, 달리는 중이면 지금 향하는 역부터 센다
		var base: int = cur if st["phase"] == Train.Phase.DWELLING else cur - 1
		var limit := hold_at if hold_at > base else tr.last_index() - 1
		var steps := rng.randi_range(3, 5)
		var j := base
		var stepped := 0
		while stepped < steps:
			var nx := tr.next_stop_index(j + 1)
			if nx < 0 or nx > limit:
				break
			j = nx
			stepped += 1
		if j <= 0 or j <= base or j >= tr.last_index() or tr.arr(j) <= t:
			continue
		short_turn(tr, j)
		count += 1
	return count


## tr을 j번째 역에서 끝내고(행선지 변경), 같은 차량이 반대 방향으로 시발역까지 돌아가는 열차를 만든다.
## 다시 시뮬레이션하지는 않는다 (호출한 쪽에서 simulate()).
func short_turn(tr: Train, j: int) -> Train:
	var back_route := PackedStringArray()
	for k in range(j, -1, -1):
		back_route.append(tr.station_at(k))
	if tr.turnaround != null:
		tr.turnaround.linked_from = null
	tr.truncate_at(j, network.station_name(tr.station_at(j)))
	var opp := Train.Dir.UP if tr.direction == Train.Dir.DOWN else Train.Dir.DOWN
	var ret: Train = null
	if back_route.size() >= 2:
		ret = _make_trip(tr.service, opp, back_route, tr.arr(j) + TURNAROUND_MIN_SEC + tr.service.dwell_sec,
				tr.service.label_for(opp, tr.seq))
		ret.seq = tr.seq
		ret.is_return_trip = true
		ret.linked_from = tr
		tr.turnaround = ret
		trains.append(ret)
		_idx_ok = false
	train_short_turned.emit(tr, j)
	return ret


## 열차 사고 구간 통제: stations(한 노선 위 연속된 역들) 사이로는 [t, until] 동안 열차가 다니지 않는다.
## - 통제 구간에 들어가려던 열차는 구간 바로 앞 역에서 운행을 끝내고 되돌아간다 (행선지 변경)
## - 구간 안 역에서 출발하려던 열차는 운휴, 이미 구간 안에 있던 열차는 통제가 풀릴 때까지 묶인다
func close_section(stations: PackedStringArray, t: float, until: float, cause: String = "열차 사고") -> Dictionary:
	var edges := {}
	for k in stations.size() - 1:
		edges[stations[k] + "|" + stations[k + 1]] = true
		edges[stations[k + 1] + "|" + stations[k]] = true
	var c := { "stations": stations, "edges": edges, "from": t, "until": until, "cause": cause }
	closures.append(c)
	_apply_closure(c, t)
	var ls := { network.line_group(stations[0]): true }
	simulate(ls)
	_settle_short_turns(t, ls)
	return c


## 통제 구간을 지나려는 열차 처리
## - 구간에 들어가기 전: 구간 입구 역에서 운행 종료 (구간 입구에서 출발하는 열차는 운휴)
## - 이미 구간 안에 있던 열차(사고 열차 포함): 다음 역에서 운행 종료
## - 어느 경우든 구간 건너편 끝 역부터 남은 구간은 원래 시각대로 따로 운행한다
func _apply_closure(c: Dictionary, t: float) -> void:
	var edges: Dictionary = c["edges"]
	var until: float = c["until"]
	var stations: PackedStringArray = c["stations"]
	var ends := { stations[0]: true, stations[stations.size() - 1]: true }
	for tr: Train in trains.duplicate():
		if tr.dep(tr.last_index()) <= t or tr.is_limited():
			continue   # 특급은 통제 구간도 시간표대로 (절대 늦지 않는다)
		var i := -1
		for k in range(tr.stops.size() - 1):
			if edges.has(tr.station_at(k) + "|" + tr.station_at(k + 1)) and tr.arr(k + 1) > t:
				i = k
				break
		if i < 0 or tr.dep(i) > until:
			continue   # 통제 구간을 지나지 않거나, 통제가 풀린 뒤에 지나간다
		# 건너편 끝 역 (구간을 빠져나오는 역)
		var e := i
		while e < tr.last_index() and edges.has(tr.station_at(e) + "|" + tr.station_at(e + 1)):
			e += 1
		if e < tr.last_index() and ends.has(tr.station_at(e)):
			var rest := PackedStringArray()
			for k in range(e, tr.stops.size()):
				rest.append(tr.station_at(k))
			var part := _make_trip(tr.service, tr.direction, rest, maxf(tr.dep(e), t + 120.0), tr.dest_label)
			part.seq = tr.seq
			trains.append(part)
			_idx_ok = false
		# 끝낼 역: 아직 구간 입구를 떠나지 않았으면 입구, 이미 구간 안이면 다음 역
		var stop_at := i
		if tr.dep(i) < t:
			stop_at = i + 1
			while stop_at < tr.last_index() and tr.arr(stop_at) <= t:
				stop_at += 1
		if stop_at <= 0:
			_cancel(tr)
		elif stop_at < tr.last_index():
			if tr.turnaround != null:
				tr.turnaround.linked_from = null
			tr.truncate_at(stop_at, network.station_name(tr.station_at(stop_at)))
			train_short_turned.emit(tr, stop_at)


func _cancel(tr: Train) -> void:
	if tr.continuation != null:
		tr.continuation.continued_from = null
		tr.continuation = null
	if tr.continued_from != null:
		tr.continued_from.continuation = null
		tr.continued_from = null
	if tr.linked_from != null:
		tr.linked_from.turnaround = null
	var ret := tr.turnaround
	if ret != null:
		ret.linked_from = null
		if ret.is_return_trip and trains.has(ret):
			_cancel(ret)   # 같은 차량이 되돌아오는 열차도 운행하지 않는다
	tr.cancelled = true
	trains.erase(tr)
	_idx_ok = false


## 시각 t에 통제 중인 구간들
func active_closures(t: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in closures:
		if float(c["from"]) <= t and t < float(c["until"]):
			out.append(c)
	return out


## 플레이어 이벤트 등으로 열차를 바로 단축할 때 (다시 시뮬레이션까지)
func short_turn_now(tr: Train, j: int, t: float) -> void:
	short_turn(tr, j)
	var ls := { network.line_group(tr.station_at(0)): true }
	simulate(ls)
	_settle_short_turns(t, ls)


## 파업 등으로 아직 출발하지 않은 열차 일부를 운휴시킨다. 운휴한 열차 수를 돌려준다.
func cancel_trains(direction: int, t: float, ratio: float) -> int:
	var removed := 0
	for tr: Train in trains.duplicate():
		if direction >= 0 and tr.direction != direction:
			continue
		if tr.arr(0) <= t or tr.is_return_trip or tr.is_limited() or rng.randf() >= ratio:
			continue
		_cancel(tr)
		removed += 1
	if removed > 0:
		simulate()
	return removed


## 종착 후 이 열차가 실제로 회차하는 열차 (늦게 도착했거나 짝이 없으면 null → 차고지)
func turns_around(tr: Train) -> Train:
	if tr.turnaround == null or tr.sim.get("no_turnaround", false):
		return null
	return tr.turnaround


## 열차끼리 서로 가리키는 참조를 끊는다 (세션이 끝날 때 메모리 해제)
func dispose() -> void:
	for c: TrainScheduler in _children.values():
		c.trains.clear()
		c.blocks = []
	_children.clear()
	for tr in trains:
		tr.turnaround = null
		tr.linked_from = null
		tr.continuation = null
		tr.continued_from = null
		tr.sim = {}
	trains.clear()


# ── 시간 진행 ──────────────────────────────────────────────

## 신호 없이 시각 t까지의 이벤트를 소화한다 (게임 시작 시 사용).
func sync_to(t: float) -> void:
	for tr in trains:
		tr.event_cursor = 0
		_advance(tr, t, false)


## prev_t → now 사이에 일어난 도착/출발을 신호로 알린다.
func update(_prev_t: float, now: float) -> void:
	for tr: Train in trains.duplicate():
		_advance(tr, now, true)


func _advance(tr: Train, now: float, emit_signals: bool) -> void:
	while tr.event_cursor < tr.stops.size() * 2:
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
			train_departed.emit(tr, i)
		else:
			train_arrived.emit(tr, i)


# ── 조회 ───────────────────────────────────────────────────

var _idx: Dictionary = {}   ## 역 -> [[열차, 그 역의 순번], ...] (조회를 빠르게)
var _idx_ok := false


func _trains_at(station_id: String) -> Array:
	if not _idx_ok:
		_idx.clear()
		for tr in trains:
			var seen := {}
			for i in tr.stops.size():
				var sid := tr.station_at(i)
				if seen.has(sid):
					continue   # index_of와 같게 처음 나오는 순번만
				seen[sid] = true
				if not _idx.has(sid):
					_idx[sid] = []
				(_idx[sid] as Array).append([tr, i])
		_idx_ok = true
	return _idx.get(station_id, [])


## 시각 t에 station_id 승강장(direction 방향)에 서 있어 탈 수 있는 열차들 (종착 열차 제외).
## platform >= 1 이면 그 승강장에 서는 열차만
func trains_dwelling_at(station_id: String, direction: int, t: float, platform: int = -1) -> Array[Train]:
	var out: Array[Train] = []
	for e: Array in _trains_at(station_id):
		var tr: Train = e[0]
		if tr.direction != direction:
			continue
		var i: int = e[1]
		if platform >= 1 and i >= 0 and tr.platform_at(i) != platform:
			continue
		if i < 0 or i == tr.last_index() or not tr.stops_at_index(i):
			continue
		if tr.arr(i) <= t and t <= tr.dep(i):
			out.append(tr)
	return out


## 전광판용: station_id 승강장(direction 방향)에 정차할 다음 열차들.
## 반환: [{ "train": Train, "eta": 도착까지 남은 초(음수면 이미 도착), "dwelling": bool }]
func upcoming(station_id: String, direction: int, t: float, limit: int = 3, platform: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Array in _trains_at(station_id):
		var tr: Train = e[0]
		if tr.direction != direction:
			continue
		var i: int = e[1]
		if platform >= 1 and i >= 0 and tr.platform_at(i) != platform:
			continue
		if i < 0 or i == tr.last_index() or not tr.stops_at_index(i):
			continue
		if tr.dep(i) < t:
			continue
		out.append({ "train": tr, "eta": tr.arr(i) - t, "dwelling": tr.arr(i) <= t })
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["eta"] < b["eta"])
	return out.slice(0, limit)


## 승강장 화면용: station_id를 서지 않고 지나가는 열차 (지나가는 시각 앞뒤 before~after 초 안). 없으면 빈 Dictionary.
## 반환: { "train": Train, "index": int, "pass_t": 지나가는 시각 }
func train_passing(station_id: String, direction: int, t: float, before: float, after: float) -> Dictionary:
	for e: Array in _trains_at(station_id):
		var tr: Train = e[0]
		if tr.direction != direction:
			continue
		var i: int = e[1]
		if i <= 0 or i >= tr.last_index() or tr.stops_at_index(i):
			continue
		var pt := tr.arr(i)
		if t >= pt - before and t <= pt + after:
			return { "train": tr, "index": i, "pass_t": pt }
	return {}


## 승강장 화면용: station_id(direction 방향)에 접근 중·정차 중·막 출발한 열차.
## 반환: { "train": Train, "index": int } 또는 빈 Dictionary
func train_near_platform(station_id: String, direction: int, t: float, approach_sec: float, depart_sec: float, platform: int = -1) -> Dictionary:
	var best: Dictionary = {}
	var best_score := INF
	for e: Array in _trains_at(station_id):
		var tr: Train = e[0]
		if tr.direction != direction:
			continue
		var i: int = e[1]
		if platform >= 1 and i >= 0 and tr.platform_at(i) != platform:
			continue
		if i < 0 or not tr.stops_at_index(i):
			continue
		var leave := tr.dep(i)
		if t < tr.arr(i) - approach_sec or t > leave + depart_sec:
			continue
		# 정차 중인 열차 > 접근 중 > 출발 중 순으로 우선
		var score := 0.0
		if t < tr.arr(i):
			score = tr.arr(i) - t
		elif t > leave:
			score = 1000.0 + t - leave
		if score < best_score:
			best_score = score
			best = { "train": tr, "index": i }
	return best
