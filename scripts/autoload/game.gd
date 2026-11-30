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
var mission_index: int = -1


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


func start_mission(index: int, seed_value: int = -1) -> GameSession:
	if index < 0 or index >= missions.size():
		push_error("미션 번호가 올바르지 않습니다: %d" % index)
		return null
	mission_index = index
	end_session()
	session = GameSession.new()
	session.setup(network, villains, missions[index], seed_value, difficulty, incidents)
	return session


func restart_mission() -> GameSession:
	return start_mission(mission_index)


func end_session() -> void:
	if session != null:
		session.dispose()
	session = null
