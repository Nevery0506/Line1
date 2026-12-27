extends Node
## 전역 싱글턴(Autoload "Game"). 데이터 로딩과 현재 미션 세션을 관리한다.

const STATIONS_PATH := "res://data/stations.json"
const SERVICES_PATH := "res://data/services.json"
const VILLAINS_PATH := "res://data/villains.json"
const MISSIONS_PATH := "res://data/missions.json"
const INCIDENTS_PATH := "res://data/incidents.json"
const SETTINGS_PATH := "user://settings.cfg"
const ITEMS_PATH := "res://data/items.json"
const BOSSES_PATH := "res://data/bosses.json"

## 화면 모드. 게임은 640×360으로 그려서 정수배로 키운다 (1920×1080 = 정확히 3배라 도트가 선명하다)
const DISPLAY_MODES := {
	"window_720": { "name": "창 1280×720", "size": Vector2i(1280, 720) },
	"window_1080": { "name": "창 1920×1080", "size": Vector2i(1920, 1080) },
	"fullscreen": { "name": "전체화면", "size": Vector2i.ZERO },
}

var network: RailNetwork
var villains: VillainDirector
var incidents: IncidentDirector
var difficulty: String = "normal"
var display_mode: String = "window_720"
var missions: Array[Dictionary] = []
var session: GameSession
var mission_index: int = -1      ## -1이면 가상 노선(무작위) 미션
var mission_seed: int = 0
var profile := Profile.new()
var career: bool = false         ## 출근 준비 화면에서 시작한 출근인지 (결과가 경력에 반영된다)
var today: Dictionary = {}
var from_lab: bool = false       ## 실험 모드에서 시작한 판 (끝나면 실험 모드 화면으로 돌아간다)
var custom_mission: Dictionary = {}
var boss_data: Dictionary = {}
var pending_boss: String = ""    ## 실험 모드: 플레이 화면이 뜨자마자 붙을 보스
var moved_in_rank: int = -1    ## 방금 승진한 직급 (출근 준비 화면에서 이사 축하를 한 번 보여 준다)
var lab_rank: int = 3            ## 실험 모드에서 쓸 직급 (기술 해금)


func _ready() -> void:
	_load_settings()
	apply_display_mode(display_mode, false)
	network = RailNetwork.load_from_files(STATIONS_PATH, SERVICES_PATH)
	for e in network.errors:
		push_error("[노선 데이터] " + e)
	villains = VillainDirector.load_from_file(VILLAINS_PATH)
	incidents = IncidentDirector.load_from_file(INCIDENTS_PATH)
	profile.load_items(ITEMS_PATH)
	boss_data = BossBattle.load_data(BOSSES_PATH)
	profile.load_file()
	var data: Variant = JsonUtil.read(MISSIONS_PATH)
	if typeof(data) == TYPE_DICTIONARY:
		for m: Dictionary in data.get("missions", []):
			missions.append(m)


## F11 / Alt+Enter: 전체화면 켜고 끄기 (어느 화면에서나)
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_F11 or (k.keycode == KEY_ENTER and k.alt_pressed):
			apply_display_mode("window_720" if display_mode == "fullscreen" else "fullscreen")
			get_viewport().set_input_as_handled()


func apply_display_mode(mode: String, save := true) -> void:
	if not DISPLAY_MODES.has(mode):
		mode = "window_720"
	display_mode = mode
	if DisplayServer.get_name() == "headless":
		return
	if mode == "fullscreen":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var want: Vector2i = DISPLAY_MODES[mode]["size"]
		var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		# 화면보다 크면 들어가는 만큼만 (작업 표시줄 등)
		var fit := Vector2i(mini(want.x, screen.size.x), mini(want.y, screen.size.y))
		DisplayServer.window_set_size(fit)
		DisplayServer.window_set_position(screen.position + (screen.size - fit) / 2)
	if save:
		_save_settings()


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		display_mode = str(cfg.get_value("display", "mode", display_mode))
		difficulty = str(cfg.get_value("game", "difficulty", difficulty))


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "mode", display_mode)
	cfg.set_value("game", "difficulty", difficulty)
	cfg.save(SETTINGS_PATH)


func _process(delta: float) -> void:
	if session != null:
		session.tick(delta)


## 실제 1호선 미션. 급행 정차역은 플레이할 때마다 무작위로 바뀐다.
func start_mission(index: int, seed_value: int = -1) -> GameSession:
	career = false
	from_lab = false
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
	career = false
	from_lab = false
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
	session.boss_data = boss_data
	pending_boss = ""
	return session


## 실험 모드: 출발역·방향·목적지·출발 시각·난이도를 직접 골라 실제 노선(1~9호선)에서 시작
func start_custom(start_id: String, direction: int, dest_id: String, start_time: String, difficulty_id: String,
		seed_value: int = -1) -> GameSession:
	var net := RailNetwork.load_from_files(STATIONS_PATH, SERVICES_PATH)
	mission_index = -2
	career = false
	from_lab = true
	difficulty = difficulty_id
	mission_seed = seed_value if seed_value >= 0 else randi()
	var rng := RandomNumberGenerator.new()
	rng.seed = mission_seed
	net.randomize_express_stops(rng)
	custom_mission = {
		"id": "lab", "title": "실험",
		"description": "%s → %s (실험 모드)" % [net.station_name(start_id), net.station_name(dest_id)],
		"start": start_id, "start_direction": "up" if direction == Train.Dir.UP else "down",
		"destination": dest_id, "start_time": start_time, "time_limit_min": 120,
	}
	return _begin(net, custom_mission, rng.randi())


## 실험 모드: 보스를 골라 바로 진상 대전 (영등포 → 강남 출근길에서, 플레이 화면이 뜨면 시작)
func start_lab_boss(boss_id: String, rank_value: int) -> GameSession:
	var s := start_custom("yeongdeungpo", Train.Dir.DOWN, "l2_gangnam", "08:00", "normal")
	s.boss_rank = rank_value
	s.boss_allies = profile.allies.duplicate()
	lab_rank = rank_value
	pending_boss = boss_id
	return s


## 실험 모드의 하드코어: 처음 보는 가상 노선, 무작위 출발/도착, 어려움
func start_hardcore() -> GameSession:
	difficulty = "hard"
	var s := start_random_mission()
	from_lab = true
	return s


## 같은 미션을 다시: 가상 노선은 같은 노선·같은 출발/도착으로, 실제 노선은 새 급행 정차역으로
func restart_mission() -> GameSession:
	if mission_index == -2:
		var dir := Train.Dir.UP if custom_mission.get("start_direction", "down") == "up" else Train.Dir.DOWN
		return start_custom(custom_mission["start"], dir, custom_mission["destination"], custom_mission["start_time"], difficulty)
	if mission_index < 0:
		var lab := from_lab
		var s := start_random_mission(mission_seed)
		from_lab = lab
		return s
	return start_mission(mission_index)


## 오늘의 출근 (출근 준비 화면 → 출근하기): 직급에 맞는 출근길 + 오늘의 변수 + 챙긴 아이템
func start_today() -> GameSession:
	today = profile.today(missions.size())
	difficulty = today["difficulty"]
	var s: GameSession
	if int(today["mission_index"]) >= 0:
		s = start_mission(int(today["mission_index"]), int(today["seed"]))
	else:
		s = start_random_mission(int(today["seed"]))
	career = true
	_prepare_career_session(s)
	return s


func _prepare_career_session(s: GameSession) -> void:
	var mod: Dictionary = today.get("mod", {})
	s.mods = mod
	s.mental = clampf(100.0 + float(mod.get("mental", 0.0)), 0.0, 100.0)
	s.equip_items(profile.slots, profile.items)
	s.boss_chance = profile.boss_chance()   # 직급이 오를수록 진상 대전이 자주
	s.boss_rank = profile.rank
	s.boss_allies = profile.allies.duplicate()
	s.wallet = profile.coins   # 특급 승차권은 코인으로 산다


## 출근 결과를 경력에 반영하고 저장한다. 돌려주는 값은 Profile.apply_result 참고
func finish_career(s: GameSession) -> Dictionary:
	if not career:
		return {}
	career = false
	var r := profile.apply_result(s.success, s.time_left(), s.mental, s.items_used)
	if s.coins_spent > 0:
		profile.coins = maxi(0, profile.coins - s.coins_spent)   # 특급 승차권 값
		r["ticket_spent"] = s.coins_spent
	if s.bonus_coins != 0:
		profile.coins = maxi(0, profile.coins + s.bonus_coins)   # 출근길 선택으로 얻거나 쓴 코인
		r["event_coins"] = s.bonus_coins
	profile.save()
	return r


func end_session() -> void:
	if session != null:
		session.dispose()
	session = null
