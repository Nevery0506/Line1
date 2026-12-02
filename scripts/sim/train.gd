class_name Train
extends RefCounted
## 운행계통으로부터 만들어진 열차 한 편성.
## stops[i] = { "station", "arr", "dep", "arr0", "dep0", "stop", "hold" }
##  - arr/dep: 지연이 반영된 실제 예정 시각, arr0/dep0: 원래 시간표 시각
##  - stop == false 인 역은 통과(급행)
##  - hold: 그 역에서 오래 서 있는 이유 ("express" 급행 대피, "gap" 간격 조정, "incident" 운행 장애)
##  - 종착역에서는 TERMINUS_SEC 동안 문을 열고 서 있다가 차고지로 들어가거나(turnaround == null)
##    반대 방향 열차(turnaround)로 다시 출발한다.

enum Dir { DOWN, UP }
enum Phase { NOT_STARTED, DWELLING, RUNNING, FINISHED }

const DOOR_SEC := 3.0       ## 출입문이 열리고/닫히는 데 걸리는 게임 시간(초)
const TERMINUS_SEC := 30.0  ## 종착역에서 승객이 내릴 수 있는 시간

var id: int = 0
var service: ServicePattern
var direction: int = Dir.DOWN
var dest_label: String = ""
var stops: Array[Dictionary] = []
var total_delay: float = 0.0
var seq: int = 0                 ## 같은 계통·방향에서 몇 번째 열차인지
var turnaround: Train = null     ## 종착 후 이 열차가 그대로 반대 방향으로 운행할 다음 열차
var short_turned: bool = false   ## 지연으로 운행 구간이 단축되었는지
var continuation: Train = null   ## 순환선: 종착역에서 같은 방향으로 이어 달리는 다음 구간 열차 (같은 차량)
var continued_from: Train = null ## 순환선: 이 열차로 이어 달려 들어오는 앞 구간 열차
var vehicle: int = -1            ## 차량 번호 (이어 달리면 앞 구간 열차와 같다). -1이면 id


func vehicle_id() -> int:
	return id if vehicle < 0 else vehicle

# ── 운행 시뮬레이션 입력 (TrainScheduler가 사용) ──
var base_dep: float = 0.0                 ## 시발역 출발 예정 시각 (무작위 지연 포함)
var run_sec: PackedFloat32Array = []      ## 구간별 주행시간: run_sec[i] = i역 → i+1역
var dwell_sec: float = 30.0
var extra_delays: Array = []              ## [[시각, 초], ...] 그 시각 이후 첫 동작을 그만큼 늦춘다
var linked_from: Train = null             ## 이 열차로 회차해 들어오는 열차
var is_return_trip: bool = false          ## 행선지 변경 후 되돌아가는 열차 (출발은 linked_from 도착에 맞춘다)
var planned: bool = false                 ## arr0/dep0(공식 시간표)가 정해졌는지
var sim: Dictionary = {}                  ## 시뮬레이션 중 상태
var event_cursor: int = 0   ## TrainScheduler 전용: 다음에 처리할 도착/출발 이벤트 위치

var _index: Dictionary = {}  ## station_id -> stops 인덱스


func add_stop(station_id: String, arr_sec: float, dep_sec: float, is_stop: bool) -> void:
	_index[station_id] = stops.size()
	stops.append({ "station": station_id, "arr": arr_sec, "dep": dep_sec,
			"arr0": arr_sec, "dep0": dep_sec, "stop": is_stop, "hold": "" })


func last_index() -> int:
	return stops.size() - 1


func station_at(i: int) -> String:
	return stops[i]["station"]


func arr(i: int) -> float:
	return stops[i]["arr"]


func dep(i: int) -> float:
	return stops[i]["dep"]


## 원래 시간표상 도착 시각
func arr0(i: int) -> float:
	return stops[i]["arr0"]


var cancelled: bool = false   ## 운휴(운행 취소)된 열차


func dep0(i: int) -> float:
	return stops[i].get("dep0", stops[i]["dep"])


## 그 역 도착 기준 지연(초)
func delay_at(i: int) -> float:
	return arr(i) - arr0(i)


func hold_reason(i: int) -> String:
	return stops[i]["hold"]


## 시각 t에 장애나 간격 조정으로 역에 묶여 있으면 그 사유("incident"/"gap"), 아니면 "".
## (평소 정차 시간보다 HELD_EXTRA_SEC 이상 더 서 있는 경우만)
const HELD_EXTRA_SEC := 45.0

func held_at(t: float) -> String:
	var st := status_at(t)
	if st["phase"] != Phase.DWELLING:
		return ""
	var i: int = st["index"]
	var reason := hold_reason(i)
	if reason != "incident" and reason != "gap":
		return ""
	if dep(i) - arr(i) < dwell_sec + HELD_EXTRA_SEC:
		return ""
	return reason


## 묶인 사유를 사람이 읽는 말로: "장애인 이동권 시위", "열차 간격 조정" 등
func held_text(t: float) -> String:
	var reason := held_at(t)
	if reason == "gap":
		return "열차 간격 조정"
	if reason == "incident":
		var i: int = status_at(t)["index"]
		var cause := str(stops[i].get("hold_cause", ""))
		return cause if not cause.is_empty() else "운행 장애"
	return ""


func stops_at_index(i: int) -> bool:
	return stops[i]["stop"]


func index_of(station_id: String) -> int:
	return _index.get(station_id, -1)


## i번째 역에서 서는 승강장 번호
func platform_at(i: int) -> int:
	return service.platform_at(station_at(i))


func is_express() -> bool:
	return service.is_express()


func is_limited() -> bool:
	return service.is_limited()


## "급행 동인천행", "인천행"
func display_name() -> String:
	var k := service.kind_label()
	var dest := dest_label if dest_label.ends_with("순환") else dest_label + "행"   # 2호선: "외선순환", "내선순환"
	if k.is_empty():
		return dest
	return "%s %s" % [k, dest]


## 시각 t에서의 상태. index는 DWELLING이면 정차 중인 역, RUNNING이면 다음에 도착할 지점.
func status_at(t: float) -> Dictionary:
	if stops.is_empty() or t < arr(0):
		return { "phase": Phase.NOT_STARTED, "index": 0 }
	for i in stops.size():
		if t < arr(i):
			return { "phase": Phase.RUNNING, "index": i }
		if t <= dep(i) and stops_at_index(i):
			return { "phase": Phase.DWELLING, "index": i }
	return { "phase": Phase.FINISHED, "index": last_index() }


## 노선도 표시용 위치. 운행 중이 아니면 빈 Dictionary.
## { "a": 출발 쪽 인덱스, "b": 도착 쪽 인덱스, "f": 0~1 진행률 } — a == b 이면 역에 서 있다.
func position_at(t: float) -> Dictionary:
	if stops.is_empty() or t < arr(0) or t > dep(last_index()):
		return {}
	for i in stops.size():
		if t < arr(i):
			var d := dep(i - 1)
			var w := signal_window(i)
			var f := 1.0
			if w != Vector2.ZERO:
				# 역 앞 신호 대기: 85% 지점까지 달려와 멈췄다가 천천히 들어간다
				if t < w.x:
					f = 0.85 * clampf((t - d) / maxf(1.0, w.x - d), 0.0, 1.0)
				elif t <= w.y:
					f = 0.85
				else:
					f = 0.85 + 0.15 * clampf((t - w.y) / maxf(1.0, arr(i) - w.y), 0.0, 1.0)
			else:
				var span := arr(i) - d
				f = clampf((t - d) / span, 0.0, 1.0) if span > 0.0 else 1.0
			return { "a": i - 1, "b": i, "f": f }
		if t <= dep(i):
			return { "a": i, "b": i, "f": 0.0 }
	return {}


## 정차 중 출입문 열림 정도(0=닫힘, 1=완전히 열림). index 역에 서 있지 않으면 0.
func door_open_at(i: int, t: float) -> float:
	if i < 0 or i >= stops.size() or not stops_at_index(i) or t < arr(i):
		return 0.0
	var close_t := dep(i)
	if t > close_t:
		return 0.0
	return clampf((t - arr(i)) / DOOR_SEC, 0.0, 1.0) * clampf((close_t - t) / DOOR_SEC, 0.0, 1.0)


## 차내 화면용 속도(0~1): 출발 후 가속, 도착 전 감속, 정차 중 0.
func speed_at(t: float) -> float:
	var st := status_at(t)
	if st["phase"] != Phase.RUNNING:
		return 0.0
	var i: int = st["index"]
	var nxt := next_stop_index(i)
	var prv := prev_stop_index(i - 1)
	if nxt < 0 or prv < 0:
		return 1.0
	const ACCEL_SEC := 25.0
	const DECEL_SEC := 25.0
	var accel := (t - dep(prv)) / ACCEL_SEC
	var w := signal_window(i)
	if w != Vector2.ZERO:
		if t >= w.x and t <= w.y:
			return 0.0                                    # 신호 대기: 완전히 멈춤
		if t > w.y:
			return 0.35 * clampf(minf((t - w.y) / 8.0, (arr(i) - t) / 8.0), 0.0, 1.0)  # 천천히 진입
		return clampf(minf(accel, (w.x - t) / DECEL_SEC), 0.0, 1.0)                    # 신호 앞에서 감속
	return clampf(minf(accel, (arr(nxt) - t) / DECEL_SEC), 0.0, 1.0)


const SIGNAL_MIN_SEC := 20.0   ## 이보다 짧게 늦어진 건 신호 대기로 보지 않는다
const CREEP_SEC := 20.0        ## 신호가 풀린 뒤 역까지 천천히 들어가는 시간

## i번째 역 앞에서 앞 열차 때문에 멈춰 기다리는 구간 (시작, 끝). 없으면 Vector2.ZERO.
func signal_window(i: int) -> Vector2:
	if i <= 0 or i >= stops.size():
		return Vector2.ZERO
	var wf := float(stops[i].get("wait_from", -1.0))
	if wf < 0.0 or arr(i) - wf < SIGNAL_MIN_SEC + CREEP_SEC:
		return Vector2.ZERO
	return Vector2(maxf(dep(i - 1) + 10.0, wf - 5.0), arr(i) - CREEP_SEC)


## 역과 역 사이에서 신호 대기로 멈춰 있는지
func is_signal_waiting(t: float) -> bool:
	var st := status_at(t)
	if st["phase"] != Phase.RUNNING:
		return false
	var w := signal_window(st["index"])
	return w != Vector2.ZERO and t >= w.x and t <= w.y


## 창밖에 승강장이 보일 만큼 역에 가까운지 (정차 중이거나 정차역에 막 들어오는 중)
func near_station_at(t: float) -> bool:
	var st := status_at(t)
	if st["phase"] == Phase.DWELLING:
		return true
	if st["phase"] != Phase.RUNNING:
		return false
	var i: int = st["index"]
	if not stops_at_index(i) or arr(i) - t > 20.0:
		return false
	var w := signal_window(i)
	return w == Vector2.ZERO or t > w.y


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
	stops[j]["dep"] = stops[j]["arr"] + TERMINUS_SEC
	stops[j]["hold"] = ""
	dest_label = new_dest_label
	short_turned = true
	turnaround = null
	if continuation != null:   # 중간에 끝나면 다음 구간으로 이어 달리지 못한다
		continuation.continued_from = null
		continuation = null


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
