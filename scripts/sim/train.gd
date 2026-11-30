class_name Train
extends RefCounted
## 운행계통으로부터 만들어진 열차 한 편성.
## stops[i] = { "station": String, "arr": float, "dep": float, "stop": bool }
##  - stop == false 인 역은 통과(급행).
##  - 시각은 이미 지연이 반영된 실제 예정 시각.

enum Dir { DOWN, UP }
enum Phase { NOT_STARTED, DWELLING, RUNNING, FINISHED }

const DOOR_SEC := 3.0   ## 출입문이 열리고/닫히는 데 걸리는 게임 시간(초)

var id: int = 0
var service: ServicePattern
var direction: int = Dir.DOWN
var dest_label: String = ""
var stops: Array[Dictionary] = []
var total_delay: float = 0.0
var event_cursor: int = 0   ## TrainScheduler 전용: 다음에 처리할 도착/출발 이벤트 위치

var _index: Dictionary = {}  ## station_id -> stops 인덱스


func add_stop(station_id: String, arr_sec: float, dep_sec: float, is_stop: bool) -> void:
	_index[station_id] = stops.size()
	stops.append({ "station": station_id, "arr": arr_sec, "dep": dep_sec, "stop": is_stop })


func last_index() -> int:
	return stops.size() - 1


func station_at(i: int) -> String:
	return stops[i]["station"]


func arr(i: int) -> float:
	return stops[i]["arr"]


func dep(i: int) -> float:
	return stops[i]["dep"]


func stops_at_index(i: int) -> bool:
	return stops[i]["stop"]


func index_of(station_id: String) -> int:
	return _index.get(station_id, -1)


func is_express() -> bool:
	return service.is_express()


## "급행 동인천행", "인천행"
func display_name() -> String:
	var k := service.kind_label()
	if k.is_empty():
		return "%s행" % dest_label
	return "%s %s행" % [k, dest_label]


## 시각 t에서의 상태. index는 DWELLING이면 정차 중인 역, RUNNING이면 다음에 도착할 지점.
func status_at(t: float) -> Dictionary:
	if stops.is_empty() or t < arr(0):
		return { "phase": Phase.NOT_STARTED, "index": 0 }
	for i in stops.size():
		if t < arr(i):
			return { "phase": Phase.RUNNING, "index": i }
		if t <= dep(i) and stops_at_index(i) and i < last_index():
			return { "phase": Phase.DWELLING, "index": i }
	return { "phase": Phase.FINISHED, "index": last_index() }


## 노선도 표시용 위치. 운행 중이 아니면 빈 Dictionary.
## { "a": 출발 쪽 인덱스, "b": 도착 쪽 인덱스, "f": 0~1 진행률 } — a == b 이면 역에 서 있다.
func position_at(t: float) -> Dictionary:
	if stops.is_empty() or t < arr(0) or t > arr(last_index()):
		return {}
	for i in stops.size():
		if t < arr(i):
			var d := dep(i - 1)
			var span := arr(i) - d
			var f := clampf((t - d) / span, 0.0, 1.0) if span > 0.0 else 1.0
			return { "a": i - 1, "b": i, "f": f }
		if t <= dep(i):
			return { "a": i, "b": i, "f": 0.0 }
	return {}


## 정차 중 출입문 열림 정도(0=닫힘, 1=완전히 열림). index 역에 서 있지 않으면 0.
func door_open_at(i: int, t: float) -> float:
	if i < 0 or i >= stops.size() or not stops_at_index(i) or t < arr(i):
		return 0.0
	var close_t := dep(i) if i < last_index() else arr(i) + 60.0
	if t > close_t:
		return 0.0
	return clampf((t - arr(i)) / DOOR_SEC, 0.0, 1.0) * clampf((close_t - t) / DOOR_SEC, 0.0, 1.0)


## 차내 화면용 속도(0~1): 출발 후 가속, 도착 전 감속, 정차 중 0.
func speed_at(t: float) -> float:
	var st := status_at(t)
	if st["phase"] != Phase.RUNNING:
		return 0.0
	var nxt := next_stop_index(st["index"])
	var prv := prev_stop_index(int(st["index"]) - 1)
	if nxt < 0 or prv < 0:
		return 1.0
	const ACCEL_SEC := 25.0
	const DECEL_SEC := 25.0
	return clampf(minf((t - dep(prv)) / ACCEL_SEC, (arr(nxt) - t) / DECEL_SEC), 0.0, 1.0)


## from_i 이전(포함) 마지막 정차역 인덱스. 없으면 -1.
func prev_stop_index(from_i: int) -> int:
	for i in range(mini(from_i, last_index()), -1, -1):
		if stops_at_index(i):
			return i
	return -1


## 운행 단축(행선지 변경): j번째 역을 종착역으로 만든다.
func truncate_at(j: int, new_dest_label: String) -> void:
	if j < 0 or j >= last_index():
		return
	for k in range(j + 1, stops.size()):
		_index.erase(station_at(k))
	stops.resize(j + 1)
	stops[j]["stop"] = true
	stops[j]["dep"] = stops[j]["arr"]
	dest_label = new_dest_label


## from_i 이후(포함) 첫 정차역 인덱스. 없으면 -1.
func next_stop_index(from_i: int) -> int:
	for i in range(maxi(from_i, 0), stops.size()):
		if stops_at_index(i):
			return i
	return -1


## 시각 t 이후의 모든 도착/출발을 sec만큼 늦춘다. 이미 지난 이벤트는 건드리지 않는다.
func delay_from(t: float, sec: float) -> void:
	for s: Dictionary in stops:
		if s["arr"] > t:
			s["arr"] += sec
		if s["dep"] > t:
			s["dep"] += sec
	total_delay += sec
