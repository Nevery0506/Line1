class_name Train
extends RefCounted
## 운행계통으로부터 만들어진 열차 한 편성.
## stops[i] = { "station": String, "arr": float, "dep": float, "stop": bool }
##  - stop == false 인 역은 통과(급행).
##  - 시각은 이미 지연이 반영된 실제 예정 시각.

enum Dir { DOWN, UP }
enum Phase { NOT_STARTED, DWELLING, RUNNING, FINISHED }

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
