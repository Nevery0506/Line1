extends Node
## 전역 싱글턴(Autoload "Game"). 데이터 로딩과 현재 미션 세션을 관리한다.

const STATIONS_PATH := "res://data/stations.json"
const SERVICES_PATH := "res://data/services.json"
const VILLAINS_PATH := "res://data/villains.json"
const MISSIONS_PATH := "res://data/missions.json"
const INCIDENTS_PATH := "res://data/incidents.json"

var network: RailNetwork
var villains: VillainDirector
var incidents: IncidentDirector
var difficulty: String = "normal"
var missions: Array[Dictionary] = []
var session: GameSession
var mission_index: int = -1      ## -1이면 가상 노선(무작위) 미션
var mission_seed: int = 0


func _ready() -> void:
	network = RailNetwork.load_from_files(STATIONS_PATH, SERVICES_PATH)
	for e in network.errors:
		push_error("[노선 데이터] " + e)
	villains = VillainDirector.load_from_file(VILLAINS_PATH)
	incidents = IncidentDirector.load_from_file(INCIDENTS_PATH)
	var data: Variant = JsonUtil.read(MISSIONS_PATH)
	if typeof(data) == TYPE_DICTIONARY:
		for m: Dictionary in data.get("missions", []):
			missions.append(m)


func _process(delta: float) -> void:
	if session != null:
		session.tick(delta)


## 실제 1호선 미션. 급행 정차역은 플레이할 때마다 무작위로 바뀐다.
func start_mission(index: int, seed_value: int = -1) -> GameSession:
	if index < 0 or index >= missions.size():
		push_error("미션 번호가 올바르지 않습니다: %d" % index)
		return null
	mission_index = index
	mission_seed = seed_value if seed_value >= 0 else randi()
	var rng := RandomNumberGenerator.new()
	rng.seed = mission_seed
	var net := RailNetwork.load_from_files(STATIONS_PATH, SERVICES_PATH)   # 세션마다 따로 (급행 정차역을 바꾸므로)
	net.randomize_express_stops(rng)
	return _begin(net, missions[index], rng.randi())


## 어려움 모드: 지어낸 역 이름의 가상 노선을 새로 만들고, 출발역·목적지도 무작위로 정한다.
func start_random_mission(seed_value: int = -1) -> GameSession:
	mission_index = -1
	mission_seed = seed_value if seed_value >= 0 else randi()
	var rng := RandomNumberGenerator.new()
	rng.seed = mission_seed
	var data := NetworkGenerator.generate(rng)
	var net := RailNetwork.from_data(data["stations"], data["services"])
	for e in net.errors:
		push_error("[가상 노선] " + e)
	net.randomize_express_stops(rng)
	var mission := NetworkGenerator.make_mission(net, rng)
	return _begin(net, mission, rng.randi())


func _begin(net: RailNetwork, mission: Dictionary, session_seed: int) -> GameSession:
	end_session()
	session = GameSession.new()
	session.setup(net, villains, mission, session_seed, difficulty, incidents)
	return session


## 같은 미션을 다시: 가상 노선은 같은 노선·같은 출발/도착으로, 실제 노선은 새 급행 정차역으로
func restart_mission() -> GameSession:
	if mission_index < 0:
		return start_random_mission(mission_seed)
	return start_mission(mission_index)


func end_session() -> void:
	if session != null:
		session.dispose()
	session = null
