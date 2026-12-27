class_name GameSession
extends RefCounted
## 미션 한 판의 상태와 규칙. UI와 무관하게 동작하므로 헤드리스 테스트가 가능하다.
## UI는 신호를 받아 화면을 갱신하고, board()/alight()/switch_platform()/choose_option()으로 입력을 전달한다.

signal announcement(text: String)               ## 자막 안내방송 (LED 안내기에 흐름)
signal notice(text: String)                     ## 일반 알림 (로그)
signal state_changed                            ## 위치/탑승 가능 열차 등이 바뀜 → 버튼 갱신
signal event_started(event: Dictionary)         ## 빌런/돌발 이벤트 시작 (시계 정지)
signal event_finished(result_text: String)
signal mission_finished(success: bool, reason: String)
signal incident_started(info: Dictionary)       ## 운행 장애 발생 (휴대전화 지연 안내)
signal phone_alert(text: String)                ## 휴대전화 푸시 알림 (묶인 열차 등)
signal fell_asleep                              ## 잠들었다 (화면을 검게 가린 뒤 깰 때로 건너뛴다)
signal item_used(id: String)                    ## 아이템 사용 (화면 연출용)
signal boss_started(battle: BossBattle)         ## 진상 대전 시작
signal boss_finished(result: Dictionary)        ## 진상 대전 끝
signal ambient_shown(info: Dictionary)          ## 시간을 멈추지 않는 가벼운 장면: { kind(chat|msg|self|river), text, who }
signal minigame_changed                         ## 낑겨타기·자리 차지하기·졸음 미니게임 시작/끝

enum PlayerState { ON_PLATFORM, ON_TRAIN, FINISHED, TRANSFER }

const PLATFORM_SWITCH_SEC := 60.0   ## 반대편 승강장으로 건너가는 시간
const PLATFORM_SAME_DIR_SEC := 30.0 ## 같은 방향의 다른 승강장으로 옮기는 시간
const START_MARGIN_SEC := 20.0      ## 제한시간 계산: 출발 직후 이 안에 떠나는 열차는 못 탄다고 본다
const APPROACH_NOTICE_SEC := 60.0   ## 열차 접근 안내 시점
const PLATFORM_EVENT_INTERVAL := 60.0  ## 승강장 이벤트를 굴리는 간격(게임 초)
const DEPOT_PENALTY_SEC := 1500.0      ## 종착역에서 못 내리고 차고지로 끌려갔을 때 잃는 시간
## 난이도별 제한시간 여유: 그날 시간표의 가장 빠른 경로 + 여유
const SLACK_SEC := { "easy": 900.0, "normal": 480.0, "hard": 240.0 }   ## 제한시간 기본 여유
const SLACK_RATIO := { "easy": 0.3, "normal": 0.2, "hard": 0.1 }        ## 오래 걸리는 길일수록 더 주는 여유 (가장 빠른 길 소요시간의 비율)
const VILLAIN_MULT := { "easy": 0.7, "normal": 1.0, "hard": 1.3 }
const DIFFICULTY_NAMES := { "easy": "쉬움", "normal": "보통", "hard": "어려움" }

# ── 서서 가기 / 앉아 가기 (게임 초당) ──
const STAND_DRAIN_BASE := 0.003      ## 서 있으면 멘탈 감소 (+ 혼잡도 비례): 가장 붐빌 때 70분 서서 가면 약 -45
const STAND_DRAIN_CROWD := 0.008
const SIT_RECOVER := 0.03            ## 앉아 있으면 멘탈 회복
const DROWSY_GAIN := 0.22            ## 앉아 있으면 졸음 증가 (이른 아침·밤에는 1.4배)
const DROWSY_FADE := 0.6             ## 서 있으면 졸음 감소
const DROWSY_ALERT := 55.0           ## 이 이상이면 졸음 이겨내기 시작
const SEAT_EXIT_SEC := 6.0           ## 앉아 있다 내리려면 문 닫히기 전 이만큼(× 혼잡) 남아 있어야 한다

# ── 미니게임 ──
const SQUEEZE_CROWD := 0.55          ## 이 혼잡도 이상이면 탈 때 낑겨타기
const SQUEEZE_PUSH := 10.0           ## E 한 번에 들어가는 정도
const DROWSY_KEYS := ["W", "A", "S", "D"]
## 앉아 있을 때 방해 요소: 멘탈이 서서히 줄어든다. 일어서면(R) 끝난다 (째려보는 어르신에게는 양보한 셈)
const SEAT_ANNOY_CHECK := 30.0       ## 이 간격(게임 초)마다 굴린다
const SEAT_ANNOYANCES := [
	{ "id": "grandma", "name": "째려보는 할머니", "text": "앞에 선 할머니가 아까부터 나를 째려본다…", "drain": 0.09, "yield": 6.0, "actor": "front", "elder": true, "weight": 3 },
	{ "id": "ajumma", "name": "장바구니 아주머니", "text": "아주머니가 장바구니를 무릎 앞에 들이밀며 째려본다", "drain": 0.08, "yield": 4.0, "actor": "front", "weight": 3 },
	{ "id": "leaner", "name": "어깨 베개", "text": "옆 사람이 내 어깨에 기대어 잠들었다. 무겁다…", "drain": 0.06, "actor": "side", "act": "lean_sleep", "weight": 2 },
	{ "id": "spreader", "name": "쩍벌 옆자리", "text": "옆 사람이 다리를 쩍 벌려 내 자리를 파고든다", "drain": 0.05, "actor": "side", "act": "spread", "weight": 2 },
	{ "id": "loud", "name": "소리 켠 영상", "text": "옆 사람이 이어폰 없이 영상을 크게 틀었다", "drain": 0.05, "actor": "side", "act": "game", "weight": 2 },
]
const EVENT_COOLDOWN := 75.0
const EVENT_MENTAL_SCALE := 1.3      ## 진상 이벤트 선택지의 멘탈 증감 배율
## 열차 사고 구간 통제 (어려움 모드에서만)
const CLOSURE_CHANCE := 0.8          ## 한 판에 일어날 확률
const CLOSURE_MIN_SEC := 45.0 * 60.0
const CLOSURE_MAX_SEC := 120.0 * 60.0
const CLOSURE_MAX_DETOUR_SEC := 25.0 * 60.0   ## 갈 길 위에서 막을 때 우회가 이보다 오래 걸리면 고르지 않는다         ## 진상 이벤트 사이 최소 간격(게임 초)

var network: RailNetwork
var scheduler: TrainScheduler
var villains: VillainDirector
var incidents: IncidentDirector
var difficulty: String = "normal"
var clock := GameClock.new()
var rng := RandomNumberGenerator.new()

var mission: Dictionary = {}
var destination_id: String = ""
var start_sec: float = 0.0
var deadline_sec: float = 0.0
var time_limit_min: int = 0
var best_plan: Dictionary = {}          ## 시작 시점에 계산한 가장 빠른 경로 (제한시간 기준)
var incident_log: Array[Dictionary] = []  ## 휴대전화 지연 안내용

var player_state: int = PlayerState.ON_PLATFORM
var station_id: String = ""            ## 승강장에 있으면 현재 역, 열차 안이면 마지막 정차역
var direction: int = Train.Dir.DOWN    ## 승강장 방향(하행/상행)
var platform: int = 1                  ## 승강장 번호 (승강장이 나뉜 역에서만 의미가 있다)
var train: Train = null
var mental: float = 100.0
var block_next_alight: bool = false
var block_next_board: bool = false     ## 다음에 들어오는 열차는 너무 붐벼서 못 탐
var active_event: Dictionary = {}
var success: bool = false
var finish_reason: String = ""

var seated: bool = false
var priority_seat: bool = false       ## 교통약자 배려석에 앉았는지
var drowsiness: float = 0.0           ## 0~100
var asleep: bool = false
var _sleep_until: float = 0.0
var _slept_at: float = 0.0
var squeeze: Dictionary = {}          ## 낑겨타기: { train, progress, decay }
var seat_annoy: Dictionary = {}       ## 앉아 있을 때 방해: { id, name, text, drain, yield, actor, act, until }
var _annoy_wait: float = 0.0
var drowsy_prompt: Dictionary = {}    ## 졸음 이겨내기: { key, until, window }
var _next_prompt_at: float = 0.0
var _last_event_t: float = -INF

var _announced_approach: Dictionary = {}  ## train.id -> true
var _announced_door: Dictionary = {}      ## "열차id:역인덱스" -> true
var _blocked_trains: Dictionary = {}      ## 못 타는 열차 id -> true
var _platform_wait: float = 0.0
var _incident_wait: float = 0.0
var _held_check_wait: float = 0.0
var _held_notified: Dictionary = {}   ## "열차id:역" -> true
var _pending_depot: bool = false
## 선택이 출근길에 남기는 결과
var bonus_coins: int = 0                ## 이벤트로 얻거나 쓴 코인 (출근이 끝나면 경력에 더한다)
var _alight_next: bool = false          ## 다음 정차역에서 내린다 (여행객 안내, 지갑 맡기기 등)
var _alight_busy: float = 0.0           ## 내린 뒤 역에서 붙잡혀 있는 시간 (게임 초)
var _pending_busy: float = 0.0
var _seat_next: bool = false            ## 다음 정차역에서 앞자리가 난다
var _followups: Array[Dictionary] = []  ## 나중에 돌아오는 결과: { at, text, mental, coins }
## 가벼운 장면 (시간을 멈추지 않는다)
var ambient: Dictionary = {}            ## 지금 보이는 장면 { kind, text, who, until }
var ambience: AmbientDirector = null
var _ambient_next: float = 25.0
var _ambient_used: Dictionary = {}
var _river_shown: Dictionary = {}       ## "열차id:구간" -> true
## 출근 준비에서 챙겨 온 아이템과 오늘의 변수
var item_slots: Array[String] = []     ## 슬롯별 아이템 id ("" = 빈칸, 쓰면 비워진다)
var item_defs: Dictionary = {}         ## id -> items.json 항목
var passives: Dictionary = {}          ## 챙겨 온 passive 아이템 id -> true
var items_used: Array[String] = []     ## 이번 출근에서 소모한 아이템 (가방에서 뺀다)
var mods: Dictionary = {}              ## villain / incident / drain 배율
var _skip_squeeze_once: bool = false
## 다른 호선으로 환승 중 (통로를 걸으며 인파에 떠밀린다)
var transfer_to: String = ""
var transfer_dir: int = Train.Dir.DOWN
var transfer_from_t: float = 0.0
var transfer_until: float = 0.0
var _boarded_at: String = ""
var _closure_at: float = -1.0           ## 구간 통제가 일어날 시각 (-1이면 없음)
## 진상 대전
var boss_battle: BossBattle = null
var boss_data: Dictionary = {}          ## bosses.json (없으면 진상 대전 없음)
var boss_chance: float = 0.0            ## 이번 출근에 진상 대전이 일어날 확률 (출근 모드에서 직급에 따라)
var boss_rank: int = 0                  ## 기술 해금 직급
var boss_allies: Array = []
var _boss_done: bool = false            ## 한 판에 한 번
var last_boss_result: Dictionary = {}
var paused: bool = false                ## 일시정지 (Esc 메뉴): 게임 시간이 멈춘다          ## "열차id:역인덱스": 탄 역에서는 내리지 못한다


func setup(net: RailNetwork, villain_director: VillainDirector, mission_data: Dictionary, seed_value: int = -1,
		difficulty_id: String = "normal", incident_director: IncidentDirector = null) -> void:
	network = net
	villains = villain_director
	incidents = incident_director
	mission = mission_data
	difficulty = difficulty_id if SLACK_SEC.has(difficulty_id) else "normal"
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()

	start_sec = GameClock.parse_hhmm(mission.get("start_time", "08:00"))
	clock.time_sec = start_sec
	station_id = mission.get("start", "")
	destination_id = mission.get("destination", "")
	direction = Train.Dir.UP if mission.get("start_direction", "down") == "up" else Train.Dir.DOWN
	platform = int(mission.get("start_platform", 1))

	network.randomize_transfers(rng)   # 환승 소요시간: 판마다 2~5분
	if difficulty == "hard":
		_setup_limited()   # 어려움·하드코어: 표를 사야 타는 특급
	scheduler = TrainScheduler.new(network)
	scheduler.sim_until = start_sec + 3.0 * 3600.0   # 그 뒤는 볼 일이 없으니 시뮬레이션하지 않는다 (빠르게)
	scheduler.build(start_sec - 3.0 * 3600.0, start_sec + 2.5 * 3600.0, rng, 0.25, 180.0, start_sec)
	scheduler.sync_to(start_sec)
	scheduler.train_arrived.connect(_on_train_arrived)
	scheduler.train_departed.connect(_on_train_departed)
	scheduler.train_short_turned.connect(_on_train_short_turned)

	# 제한시간: 그날 시간표로 가장 빨리 가는 방법 + 난이도별 여유 → 난이도마다 반드시 갈 수 있는 길이 있다
	# 출발하자마자 문이 닫히는 열차는 탈 수 없으니(낑겨타기 시간) 20초 뒤부터 탈 수 있다고 보고 계산
	best_plan = RoutePlanner.new(scheduler).plan(station_id, direction, start_sec + START_MARGIN_SEC, destination_id, platform)
	var limit_sec := float(mission.get("time_limit_min", 40)) * 60.0
	if float(best_plan["arrival"]) < INF:
		var travel := float(best_plan["arrival"]) - start_sec
		limit_sec = travel + float(SLACK_SEC[difficulty]) + travel * float(SLACK_RATIO[difficulty])
	time_limit_min = int(ceil(limit_sec / 60.0))
	deadline_sec = start_sec + time_limit_min * 60.0
	if difficulty == "hard" and rng.randf() < CLOSURE_CHANCE:
		_closure_at = start_sec + rng.randf_range(6.0 * 60.0, maxf(8.0 * 60.0, limit_sec * 0.45))


# ── 특급 (어려움·하드코어) ─────────────────────────────────

const LIMITED_HEADWAY_MIN := 20.0
const LIMITED_RUN_FACTOR := 0.4   ## 급행(0.78)의 약 2배 빠르기

var limited: ServicePattern = null   ## 이 판의 특급 계통 (없으면 null)
var tickets: Array[Dictionary] = []  ## 산 승차권 { train_id, from, to, seat, price, dep, arr, name }
var wallet: int = -1                 ## 쓸 수 있는 코인 (-1이면 무료: 실험 모드 등)
var coins_spent: int = 0


func _on_limited() -> bool:
	if train != null and player_state == PlayerState.ON_TRAIN and train.is_limited():
		return true
	return _ticket_train_near()


## 승강장에서 예매한 특급이 곧(5분 안) 오거나 서 있다: 진상·보스가 탑승을 막지 않게
func _ticket_train_near() -> bool:
	if player_state != PlayerState.ON_PLATFORM or tickets.is_empty():
		return false
	var t := clock.time_sec
	for tk in tickets:
		if bool(tk.get("used", false)) or str(tk["from"]) != station_id:
			continue
		if float(tk["dep"]) - t < 300.0 and float(tk["dep"]) + 1200.0 > t:
			return true
	return false


## 특급 계통을 만든다: 실제 노선은 1호선 끝에서 끝까지(소요산↔신창 또는 소요산↔인천), 가상 노선은 본선 끝에서 갈래 끝까지.
## 미션 출발역·목적지를 지나는 쪽을 고른다. 정차역은 급행 정차역의 약 1/3 (양 끝·환승역 먼저).
func _setup_limited() -> void:
	# 같은 노선망을 다음 판에서도 쓸 수 있으니, 전에 남은 특급 계통은 먼저 뺀다
	for sp in network.services.duplicate():
		if sp.kind == ServicePattern.Kind.SPECIAL:
			network.services.erase(sp)
	var cands: Array = []
	if network.has_station("soyosan") and network.has_station("sinchang"):
		cands = [["soyosan", "seoul", "guro", "sinchang"], ["soyosan", "seoul", "guro", "incheon"]]
	else:
		for sp in network.services:
			if sp.kind == ServicePattern.Kind.EXPRESS and network.line_of(sp.route[0]) == "1":
				cands.append([sp.route[0], sp.route[sp.route.size() - 1]])
	if cands.is_empty():
		return
	var best: Array = []
	var best_score := -1
	for c: Array in cands:
		var path := PackedStringArray()
		for k in c.size() - 1:
			var seg := network.find_path(c[k], c[k + 1])
			path.append_array(seg if path.is_empty() else seg.slice(1))
		var score := (2 if path.has(station_id) else 0) + (2 if path.has(destination_id) else 0) + rng.randi_range(0, 1)
		if score > best_score:
			best_score = score
			best = [c, path]
	var path: PackedStringArray = best[1]
	# 급행 정차역 (이 경로 위)
	var ex := {}
	var ex_plat := {}
	for sp in network.services:
		if sp.kind != ServicePattern.Kind.EXPRESS:
			continue
		for sid in sp.route:
			if path.has(sid) and sp.stops_at(sid):
				ex[sid] = true
				ex_plat[sid] = sp.platform_at(sid)
	# 정차역: 급행 정차역의 약 1/3을 경로 위에 대체로 고르게 (구간 주행시간 기준 목표 지점마다 가까운 급행 정차역,
	# 목표 지점은 조금씩 흔들고, 비슷한 거리면 환승역을 고른다)
	var cum := { path[0]: 0.0 }
	var acc := 0.0
	for k in range(1, path.size()):
		acc += network.run_time(path[k - 1], path[k])
		cum[path[k]] = acc
	var total := acc
	var n_mid := maxi(2, int(round(ex.size() / 3.0)) - 2)   # 직통(양 끝·직결역만)보다는 많이 선다
	var picked := { path[0]: true, path[path.size() - 1]: true }
	var gap := total / float(n_mid + 1)
	for k in range(1, n_mid + 1):
		var aim := gap * k + rng.randf_range(-0.22, 0.22) * gap
		var best_sid := ""
		var best_cost := INF
		for sid: String in ex:
			if picked.has(sid):
				continue
			var cost := absf(float(cum[sid]) - aim)
			if not network.transfer_targets(sid).is_empty() or network.is_branch(sid):
				cost -= gap * 0.25   # 환승역이면 조금 더 끌린다
			if cost < best_cost:
				best_cost = cost
				best_sid = sid
		if not best_sid.is_empty():
			picked[best_sid] = true
	var stops: Array = []
	for sid in path:
		if picked.has(sid):
			stops.append(sid)
	var plats := {}
	for sid in stops:
		if ex_plat.has(sid) and int(ex_plat[sid]) != 1:
			plats[sid] = ex_plat[sid]
	var headway := LIMITED_HEADWAY_MIN
	for sp in network.services:
		if sp.kind == ServicePattern.Kind.DIRECT:
			headway = 30.0   # 직통도 다니는 노선(하드코어 직결)은 선로가 붐비니 30분 간격
	var off := rng.randf_range(0.0, headway)
	limited = network.add_service({
		"id": "LTD", "kind": "special", "route": best[0], "stops": stops,
		"down_labels": [network.station_name(path[path.size() - 1])], "up_labels": [network.station_name(path[0])],
		"first": "05:50", "last": "23:00", "headway_min": headway,
		"down_offset_min": off, "up_offset_min": fmod(off + 10.0, headway),
		"dwell_sec": 40, "run_factor": LIMITED_RUN_FACTOR,
	})
	if limited != null:
		limited.platforms = plats
		for sp in network.services:
			if sp.is_express() and sp.track == "E":
				limited.track = "E"   # 복복선(하드코어)에서는 급행선으로 달린다
				break


## 표를 사야 타는 계통들 (특급 먼저, 그다음 직통)
func ticket_services() -> Array[ServicePattern]:
	var out: Array[ServicePattern] = []
	if limited != null:
		out.append(limited)
	for sp in network.services:
		if sp.is_limited() and sp != limited:
			out.append(sp)
	return out


## 표가 필요한 계통의 정차역 (하행 순서). sp를 안 주면 특급
func limited_stops(sp: ServicePattern = null) -> PackedStringArray:
	var out := PackedStringArray()
	if sp == null:
		sp = limited
	if sp == null:
		return out
	for sid in sp.route:
		if sp.stops_at(sid):
			out.append(sid)
	return out


## from → to 로 가는 승차권 후보 (지금부터 출발하는 열차 n편): [{ train, dep, arr, price }]. sp를 안 주면 특급
func ticket_options(from_id: String, to_id: String, n: int = 4, sp: ServicePattern = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if sp == null:
		sp = limited
	if sp == null or from_id == to_id:
		return out
	var t := clock.time_sec
	for tr in scheduler.trains:
		if tr.service != sp:
			continue
		var i := tr.index_of(from_id)
		var j := tr.index_of(to_id)
		if i < 0 or j <= i or not tr.stops_at_index(i) or not tr.stops_at_index(j):
			continue
		if tr.dep(i) < t + 60.0:
			continue   # 출발 1분 전부터는 예매 마감
		out.append({ "train": tr, "dep": tr.dep(i), "arr": tr.arr(j), "price": ticket_price(tr.arr(j) - tr.dep(i), sp.kind) })
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dep"]) < float(b["dep"]))
	return out.slice(0, n)


## 승차권 값: 기본 30코인 + 1분에 2코인 (직통은 1.5배: 가장 빠른 대신 비싸다)
static func ticket_price(ride_sec: float, kind: int = ServicePattern.Kind.SPECIAL) -> int:
	var base := 30.0 + ride_sec / 60.0 * 2.0
	if kind == ServicePattern.Kind.DIRECT:
		base *= 1.5
	return int(round(base / 5.0)) * 5


## 승차권 사기. 성공하면 "", 아니면 이유
func buy_ticket(tr: Train, from_id: String, to_id: String) -> String:
	if tr == null or not tr.is_limited():
		return "승차권이 필요한 열차(특급·직통)가 아닙니다."
	for tk in tickets:
		if int(tk["train_id"]) == tr.id:
			return "이미 이 열차 승차권이 있습니다."
	var i := tr.index_of(from_id)
	var j := tr.index_of(to_id)
	if i < 0 or j <= i:
		return "이 열차는 그 구간을 가지 않습니다."
	if tr.dep(i) < clock.time_sec + 60.0:
		return "예매가 마감되었습니다."
	var price := ticket_price(tr.arr(j) - tr.dep(i), tr.service.kind)
	if wallet >= 0 and wallet < price:
		return "코인이 부족합니다 (%d코인 필요)." % price
	if wallet >= 0:
		wallet -= price
		coins_spent += price
	var seat := "%d호차 %d%s" % [rng.randi_range(1, 6), rng.randi_range(1, 16), "ABCD"[rng.randi_range(0, 3)]]
	tickets.append({ "train_id": tr.id, "from": from_id, "to": to_id, "seat": seat, "price": price,
			"dep": tr.dep(i), "arr": tr.arr(j), "name": tr.display_name() })
	notice.emit(tr.service.kind_label() + " 승차권을 샀다 (예매한 열차만 탈 수 있다): %s %s → %s, %s (%s)" % [GameClock.format_hhmm(tr.dep(i)), network.station_name(from_id),
			network.station_name(to_id), seat, "무료" if wallet < 0 else "%d코인" % price])
	state_changed.emit()
	return ""


## 이 열차를 from_id에서 타는 승차권 (없으면 빈 Dictionary). 승차권은 예매한 그 열차에만 쓸 수 있다 (놓치면 끝)
func ticket_for(tr: Train, from_id: String) -> Dictionary:
	if not tr.is_limited():
		return {}
	for tk in tickets:
		if int(tk["train_id"]) == tr.id and str(tk["from"]) == from_id and not bool(tk.get("used", false)):
			return tk
	return {}


## 직결 운행·쾌속 안내 (i역에 섰을 때 덧붙이는 말, 없으면 "")
## - 다음 역부터 다른 호선이면: "이 열차는 2호선으로 직결 운행합니다…"
## - 쾌속이 각역 정차 ↔ 급행 운행으로 바뀌는 역이면 그 안내
func through_notice(tr: Train, i: int) -> String:
	if i >= tr.last_index():
		return ""
	var out := ""
	var here := network.line_of(tr.station_at(i))
	var nxt := network.line_of(tr.station_at(i + 1))
	if here != nxt:
		out += " 이 열차는 %s호선으로 직결 운행합니다. %s호선으로 가시는 고객께서는 갈아타지 않고 그대로 타고 계시면 됩니다." % [nxt, nxt]
	if tr.service.kind == ServicePattern.Kind.RAPID:
		# 시발역부터 모든 역에 서는 구간의 끝 → 여기부터 급행 / 끝까지 모든 역에 서는 구간의 시작 → 여기부터 각역
		var n := tr.stops.size()
		var head := 0
		while head + 1 < n and tr.stops_at_index(head + 1):
			head += 1
		var tail := n - 1
		while tail - 1 >= 0 and tr.stops_at_index(tail - 1):
			tail -= 1
		if i == head and head >= 3 and head < n - 1:
			out += " 이 쾌속 열차는 이 역부터 급행으로 운행합니다. 다음 정차역은 %s입니다." % network.station_call(tr.station_at(tr.next_stop_index(i + 1)))
		elif i == tail and tail > head and n - 1 - tail >= 3:
			out += " 이 쾌속 열차는 이 역부터 각 역에 정차합니다."
	return out


## 세션이 끝날 때 메모리 정리
func dispose() -> void:
	if limited != null and network != null:
		network.services.erase(limited)   # 노선망을 다음 판에서 다시 써도 특급이 남지 않게
	if scheduler != null:
		scheduler.dispose()
	train = null


# ── 진행 ───────────────────────────────────────────────────

## 매 프레임 호출. 이벤트 선택 중이거나 끝났으면 시간이 멈춘다.
func tick(real_delta: float) -> void:
	if is_finished() or has_active_event() or boss_battle != null or paused:
		return   # 진상 대전은 턴마다만 시간이 흐른다
	# 배속은 플레이어가 끌 때까지 그대로. 다만 손으로 해야 하는 순간(밀고 타기·졸음 버티기·자리 상황)에는 잠시 보통 속도로
	clock.hold = not squeeze.is_empty() or not drowsy_prompt.is_empty() or not seat_annoy.is_empty()
	advance_game_time(clock.step(real_delta))
	skip_sleep()


## 잠들면 깰 때까지 시간을 한 번에 건너뛴다 (화면은 검게 가려져 어디를 지났는지 알 수 없다).
func skip_sleep() -> void:
	var guard := 0
	while asleep and not is_finished() and not has_active_event() and guard < 400:
		advance_game_time(5.0)
		guard += 1


func advance_game_time(game_sec: float) -> void:
	var prev := clock.time_sec
	clock.time_sec += game_sec
	scheduler.update(prev, clock.time_sec)
	if is_finished():
		return
	if _pending_depot:
		_pending_depot = false
		advance_game_time(DEPOT_PENALTY_SEC)
		state_changed.emit()
		return
	if _pending_busy > 0.0:
		var busy := _pending_busy
		_pending_busy = 0.0
		advance_game_time(busy)
		state_changed.emit()
		return
	_tick_comfort(game_sec)
	if is_finished():
		return
	_tick_followups()
	if is_finished():
		return
	_tick_ambient(game_sec)
	_tick_transfer(game_sec)
	if _closure_at > 0.0 and clock.time_sec >= _closure_at:
		_closure_at = -1.0
		trigger_section_closure()
		if is_finished():
			return
	_check_approach()
	_check_door_close()
	_tick_platform_events(game_sec)
	_tick_incidents(game_sec)
	_held_check_wait += game_sec
	if _held_check_wait >= 3.0:
		_held_check_wait = 0.0
		_check_held_trains()
	if clock.time_sec >= deadline_sec:
		_finish(false, "제한시간 초과! 지각입니다.")


func is_finished() -> bool:
	return player_state == PlayerState.FINISHED


func has_active_event() -> bool:
	return not active_event.is_empty()


func time_left() -> float:
	return deadline_sec - clock.time_sec


## 현재 위치의 혼잡도(0~1)
func crowd_level() -> float:
	if train != null and player_state == PlayerState.ON_TRAIN and train.is_limited():
		return 0.15   # 특급: 지정석만 팔아서 한산하다
	return CrowdModel.level(clock.time_sec, network, station_id)


# ── 플레이어 행동 ──────────────────────────────────────────

func boardable_trains() -> Array[Train]:
	if player_state != PlayerState.ON_PLATFORM:
		return []
	var out: Array[Train] = []
	# 예매한 특급은 어느 승강장에 있든 반드시 탈 수 있다 (맨 앞에)
	for d: int in [Train.Dir.DOWN, Train.Dir.UP]:
		for tr in scheduler.trains_dwelling_at(station_id, d, clock.time_sec):
			if tr.is_limited() and not ticket_for(tr, station_id).is_empty() and not out.has(tr):
				out.append(tr)
	for tr in scheduler.trains_dwelling_at(station_id, direction, clock.time_sec, platform_filter()):
		if tr.is_limited():
			continue   # 특급은 이 역에서 타는 표가 있어야 탈 수 있다 (위에서 넣었다)
		if not _blocked_trains.has(tr.id):
			out.append(tr)
	return out


## 지금 승강장에 서 있지만 표가 없어 못 타는 특급 (안내용)
func limited_without_ticket() -> Train:
	if player_state != PlayerState.ON_PLATFORM:
		return null
	for tr in scheduler.trains_dwelling_at(station_id, direction, clock.time_sec, platform_filter()):
		if tr.is_limited() and ticket_for(tr, station_id).is_empty():
			return tr
	return null


## 너무 붐벼서 탈 수 없는 열차인지 (화면 표시용)
func is_train_blocked(tr: Train) -> bool:
	return _blocked_trains.has(tr.id)


## 혼잡하면 바로 타지 못하고 낑겨타기가 시작된다 (squeeze_press()로 밀고 들어가기)
func board(tr: Train) -> void:
	if not boardable_trains().has(tr) or (not squeeze.is_empty() and not tr.is_limited()):
		return
	if tr.is_limited():
		squeeze = {}
		_board_now(tr)   # 지정석이라 밀고 탈 필요가 없다
		return
	var crowd := crowd_level()
	if crowd >= SQUEEZE_CROWD and _skip_squeeze_once:
		_skip_squeeze_once = false
		notice.emit("비둘기 덕분에 맨 앞에서 여유롭게 탔다!")
		_board_now(tr)
		return
	if crowd >= SQUEEZE_CROWD and passives.has("shoulder_pad"):
		mental = maxf(0.0, mental - 5.0)
		notice.emit("어깨패드로 밀고 들어갔다! 따가운 시선… (멘탈 -5)")
		_board_now(tr)
		return
	if crowd >= SQUEEZE_CROWD:
		squeeze = { "train": tr, "progress": 0.0, "decay": lerpf(1.5, 4.0, inverse_lerp(SQUEEZE_CROWD, 1.0, crowd)) }
		notice.emit("사람이 꽉 찼다! E를 연타해서 밀고 들어가자")
		minigame_changed.emit()
		return
	_board_now(tr)


func _board_now(tr: Train) -> void:
	train = tr
	player_state = PlayerState.ON_TRAIN
	seated = false
	_boarded_at = "%d:%d" % [tr.id, tr.index_of(station_id)]
	if tr.is_limited():
		var tk := ticket_for(tr, station_id)
		tk["used"] = true
		direction = tr.direction
		platform = tr.platform_at(tr.index_of(station_id))
		seated = true
		notice.emit("%s 열차 %s 지정석에 앉았다. 아무도 눈치 주지 않는다~" % [tr.display_name(), str(tk.get("seat", ""))])
		state_changed.emit()
		return
	notice.emit("%s 열차에 탔다. (←/→: 이동, 빈자리 앞에 가면 앉는다)" % tr.display_name())
	state_changed.emit()


func can_alight() -> bool:
	if player_state != PlayerState.ON_TRAIN or train == null or block_next_alight or asleep:
		return false
	var st := train.status_at(clock.time_sec)
	if st["phase"] != Train.Phase.DWELLING:
		return false
	# 방금 탄 역에서는 바로 내릴 수 없다 (E 연타로 밀고 타다가 그대로 내려 버리는 사고 방지)
	if "%d:%d" % [train.id, st["index"]] == _boarded_at:
		return false
	if seated:
		# 앉아 있으면 문까지 나가는 시간이 필요하다 (붐빌수록 오래)
		return train.dep(st["index"]) - clock.time_sec >= SEAT_EXIT_SEC * (0.5 + crowd_level())
	return true


func alight() -> void:
	if can_alight():
		_alight()


## 승강장이 나뉜 역이면 지금 승강장 번호, 아니면 -1 (전부)
func platform_filter() -> int:
	return platform if network.platform_count(station_id) > 1 else -1


## 이 역에서 옮겨 갈 수 있는 승강장들 (지금 승강장 제외): [{ dir, plat, sec, label, summary }]
func platform_options() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n := network.platform_count(station_id)
	for dir: int in [Train.Dir.DOWN, Train.Dir.UP]:
		if network.next_stations(station_id, dir).is_empty():
			continue
		for p in range(1, n + 1):
			if dir == direction and (p == platform or n == 1):
				continue
			var label := network.direction_label(station_id, dir)
			var summary := ""
			if n > 1:
				summary = network.platform_summary(station_id, dir, p)
				if summary == "서는 열차 없음":
					continue   # 이 방향으로는 쓰지 않는 승강장
				label = "%s %d번" % ["하행" if dir == Train.Dir.DOWN else "상행", p]
			out.append({ "dir": dir, "plat": p, "sec": PLATFORM_SAME_DIR_SEC if dir == direction else PLATFORM_SWITCH_SEC,
				"label": label, "summary": summary })
	return out


## 다른 승강장으로 (같은 방향 30초, 반대 방향 60초)
func move_platform(dir: int, plat: int) -> void:
	if player_state != PlayerState.ON_PLATFORM or has_active_event() or not squeeze.is_empty():
		return
	var n := network.platform_count(station_id)
	plat = clampi(plat, 1, n)
	if dir == direction and (plat == platform or n == 1):
		return
	var sec := PLATFORM_SAME_DIR_SEC if dir == direction else PLATFORM_SWITCH_SEC
	direction = dir
	platform = plat
	if n > 1:
		notice.emit("%d번 승강장(%s)으로 옮겼다." % [platform, network.direction_label(station_id, direction)])
	else:
		notice.emit("반대편 승강장(%s)으로 건너갔다." % network.direction_label(station_id, direction))
	advance_game_time(sec)
	state_changed.emit()


## 예전 방식: 반대 방향 승강장으로 (승강장 번호는 1번)
func switch_platform() -> void:
	move_platform(Train.Dir.UP if direction == Train.Dir.DOWN else Train.Dir.DOWN, 1)


func choose_option(index: int) -> void:
	if not has_active_event():
		return
	var outcome := villains.resolve(active_event, index, rng)
	active_event = {}
	var dm := float(outcome["mental"]) * EVENT_MENTAL_SCALE   # 고른 대응에 따라 멘탈이 크게 달라진다
	if dm < 0.0 and passives.has("earphone"):
		dm *= 0.7
	mental = clampf(mental + dm, 0.0, 100.0)
	if absf(dm) >= 0.5:
		outcome["text"] = "%s (멘탈 %+d)" % [outcome["text"], int(round(dm))]
	if outcome["block_next_alight"]:
		block_next_alight = true
	if outcome["block_next_board"]:
		block_next_board = true
	if outcome["train_delay"] > 0.0 and train != null:
		scheduler.delay_train(train, clock.time_sec, outcome["train_delay"])
	if outcome["line_delay"] > 0.0 and player_state == PlayerState.ON_PLATFORM:
		scheduler.delay_trains_to(station_id, direction, clock.time_sec, outcome["line_delay"])
	if outcome["terminate_next_stop"] and train != null:
		_short_turn_train()
	if outcome.get("stand_up", false):
		_stand_up(false)
	outcome["text"] = _apply_consequences(outcome)
	event_finished.emit(outcome["text"])
	if mental <= 0.0:
		_finish(false, "멘탈이 바닥났다. 오늘은 그냥 집에 가겠습니다…")
		return
	state_changed.emit()


## 선택이 출근길에 남기는 결과 (코인, 다음 역 하차, 자리, 마감, 나중에 돌아오는 일). 결과 문구에 덧붙여 돌려준다.
func _apply_consequences(outcome: Dictionary) -> String:
	var text: String = outcome["text"]
	var tags: Array[String] = []
	var c := int(outcome.get("coins", 0))
	if c != 0:
		_add_coins(c)
		tags.append("코인 %+d" % c)
	if bool(outcome.get("take_seat", false)) and train != null and not seated:
		seated = true
		priority_seat = false
		minigame_changed.emit()
	if bool(outcome.get("seat_next", false)) and train != null and not seated:
		_seat_next = true
	if bool(outcome.get("alight_next", false)) and train != null:
		_alight_next = true
		_alight_busy = float(outcome.get("busy_sec", 0.0))
		tags.append("다음 역에서 내린다")
	var dl := float(outcome.get("deadline", 0.0))
	if dl != 0.0:
		deadline_sec += dl
		tags.append("마감 %+d분" % int(round(dl / 60.0)))
	var fu: Dictionary = outcome.get("followup", {})
	if not fu.is_empty():
		var ok := rng.randf() < float(fu.get("chance", 1.0))
		var f := {
			"at": clock.time_sec + float(fu.get("after", 180.0)),
			"text": str(fu.get("text", "")) if ok else str(fu.get("fail_text", "")),
			"mental": float(fu.get("mental", 0.0)) if ok else float(fu.get("fail_mental", 0.0)),
			"coins": int(fu.get("coins", 0)) if ok else int(fu.get("fail_coins", 0)),
		}
		if not str(f["text"]).is_empty():
			_followups.append(f)
	if not tags.is_empty():
		text += " [%s]" % ", ".join(tags)
	return text


func _add_coins(c: int) -> void:
	bonus_coins += c
	if wallet >= 0:
		wallet = maxi(0, wallet + c)


## 아까 한 선택이 돌아온다 (문자, 사례 등)
func _tick_followups() -> void:
	if _followups.is_empty() or has_active_event():
		return
	for f in _followups.duplicate():
		if clock.time_sec < float(f["at"]):
			continue
		_followups.erase(f)
		var text: String = f["text"]
		var dm := float(f["mental"])
		if dm != 0.0:
			mental = clampf(mental + dm, 0.0, 100.0)
			text += " (멘탈 %+d)" % int(round(dm))
		var c := int(f["coins"])
		if c != 0:
			_add_coins(c)
			text += " (코인 %+d)" % c
		phone_alert.emit(text)
		if mental <= 0.0:
			_finish(false, "멘탈이 바닥났다. 오늘은 그냥 집에 가겠습니다…")
			return


## 가벼운 장면: 옆 사람 대화, 휴대전화 메시지, 혼잣말, 한강 창밖. 시간은 멈추지 않는다.
func _tick_ambient(game_sec: float) -> void:
	if not ambient.is_empty() and clock.time_sec >= float(ambient["until"]):
		ambient = {}
	if player_state != PlayerState.ON_TRAIN or train == null or asleep or has_active_event() or boss_battle != null:
		return
	if ambience == null:
		ambience = AmbientDirector.shared()
	var hour := fmod(clock.time_sec / 3600.0, 24.0)
	# 한강 다리 위: 창밖 풍경 (구간마다 한 번)
	var pos := train.position_at(clock.time_sec)
	if not pos.is_empty() and int(pos["a"]) != int(pos["b"]) and float(pos["f"]) > 0.15:
		var a := train.station_at(int(pos["a"]))
		var b := train.station_at(int(pos["b"]))
		var key := "%d:%s-%s" % [train.id, a, b]
		if ambience.is_river(a, b) and not _river_shown.has(key):
			_river_shown[key] = true
			var line := ambience.river_line(hour, rng)
			if not line.is_empty():
				_show_ambient({ "kind": "river", "text": line }, 7.0)
				mental = clampf(mental + 2.0, 0.0, 100.0)
				return
	_ambient_next -= game_sec
	if _ambient_next > 0.0 or not ambient.is_empty():
		return
	_ambient_next = ambience.next_gap(rng)
	if _on_limited():
		return
	var sc := ambience.pick({
		"hour": hour, "crowd": crowd_level(), "left": time_left(), "late_sec": 600.0,
		"seated": seated, "used": _ambient_used,
	}, rng)
	if sc.is_empty():
		return
	_ambient_used[str(sc.get("id", ""))] = true
	var dm := float(sc.get("mental", 0.0))
	if dm != 0.0:
		mental = clampf(mental + dm, 0.0, 100.0)
	_show_ambient(sc, 6.0 if str(sc.get("kind", "")) != "msg" else 5.0)


func _show_ambient(sc: Dictionary, sec: float) -> void:
	var text := str(sc.get("text", ""))
	var who := str(sc.get("who", ""))
	ambient = { "kind": str(sc.get("kind", "chat")), "text": text, "who": who, "until": clock.time_sec + sec }
	if ambient["kind"] == "msg":
		phone_alert.emit("%s: %s" % [who, text] if not who.is_empty() else text)
	ambient_shown.emit(ambient)


# ── 내부 ───────────────────────────────────────────────────

func _alight() -> void:
	var tr := train
	var ai: int = tr.status_at(clock.time_sec)["index"]
	station_id = tr.station_at(ai)
	direction = tr.direction
	platform = tr.platform_at(ai)
	train = null
	block_next_alight = false
	_alight_next = false
	_seat_next = false
	ambient = {}
	_stand_up(false)
	_end_minigames()
	player_state = PlayerState.ON_PLATFORM
	notice.emit("%s에서 내렸다." % network.station_call(station_id))
	if is_destination(station_id):
		_finish(true, "%s 도착! 남은 시간 %s" % [network.station_call(station_id), GameClock.format_duration(time_left())])
		return
	state_changed.emit()


## 목적지 역인가 (다른 호선의 같은 이름 역도 같은 역)
func is_destination(sid: String) -> bool:
	return sid == destination_id or network.station_name(sid) == network.station_name(destination_id)


func _finish(is_success: bool, reason: String) -> void:
	if is_finished():
		return
	player_state = PlayerState.FINISHED
	success = is_success
	finish_reason = reason
	mission_finished.emit(is_success, reason)


func _on_train_arrived(tr: Train, i: int) -> void:
	if is_finished():
		return
	var sid := tr.station_at(i)
	if player_state == PlayerState.ON_TRAIN and tr == train:
		station_id = sid
		if i == tr.last_index() and tr.service.loop and tr.continuation != null and not tr.continuation.cancelled:
			train = tr.continuation   # 순환선: 같은 차량이 다음 구간으로 그대로 이어 달린다 (내리지 않아도 된다)
			state_changed.emit()
			return
		if i == tr.last_index() and tr.service.loop:
			announcement.emit("이 열차는 %s까지 운행합니다. 계속 가실 고객께서는 다음 %s 열차를 이용해 주시기 바랍니다." % [network.station_call(sid), tr.dest_label])
			state_changed.emit()
			return
		if i == tr.last_index():
			announcement.emit("이 역은 종착역인 %s입니다. %d초 안에 한 분도 빠짐없이 내려 주시기 바랍니다." % [network.station_call(sid), int(Train.TERMINUS_SEC)])
			notice.emit("종착역이다! %d초 안에 내려야 한다." % int(Train.TERMINUS_SEC))
			state_changed.emit()
			return
		var text := "%s, %s입니다." % [network.station_name(sid), network.station_call(sid)]
		match tr.hold_reason(i):
			"express":
				text += " 급행열차를 먼저 보내기 위해 이 역에서 잠시 정차하겠습니다."
			"incident":
				text += " 운행 장애로 이 역에서 잠시 정차하겠습니다. 바쁘신 고객 여러분께 양해 말씀 드립니다."
			"gap":
				if tr.dep(i) - tr.arr(i) > tr.dwell_sec + 60.0:
					text += " 앞 열차와의 간격 조정을 위해 잠시 정차하겠습니다."
		text += through_notice(tr, i)
		announcement.emit(text)
		_on_my_train_stopped(i)
		if block_next_alight:
			notice.emit("문 앞이 꽉 막혀 내릴 수가 없다!")
		if _seat_next:
			_seat_next = false
			if not seated and not asleep:
				notice.emit("앞사람이 내리며 자리가 났다. 바로 앉았다!")
				sit_down()
		if _alight_next and not block_next_alight and active_event.is_empty():
			_alight_next = false
			var busy := _alight_busy
			_alight()
			if busy > 0.0 and not is_finished():
				_pending_busy = busy
			return
		state_changed.emit()
	elif player_state == PlayerState.ON_PLATFORM and sid == station_id and tr.is_limited() and not ticket_for(tr, sid).is_empty():
		if tr.direction != direction or (network.platform_count(sid) > 1 and tr.platform_at(i) != platform):
			direction = tr.direction   # 특급 타는 곳으로 안내받아 옮겨 간다
			platform = tr.platform_at(i)
		announcement.emit("예매하신 %s 열차가 들어왔습니다. 지정석으로 탑승해 주시기 바랍니다." % tr.display_name())
		notice.emit("예매한 %s 열차가 도착했다! E로 탑승" % tr.display_name())
		state_changed.emit()
	elif player_state == PlayerState.ON_PLATFORM and sid == station_id and tr.direction == direction \
			and (platform_filter() < 1 or tr.platform_at(i) == platform):
		if i < tr.last_index():
			if tr.is_limited():
				state_changed.emit()
				return

			if block_next_board:
				block_next_board = false
				_blocked_trains[tr.id] = true
				notice.emit("%s 열차는 사람이 너무 많아 탈 수가 없다!" % tr.display_name())
			else:
				notice.emit("%s 열차가 도착했다." % tr.display_name())
		state_changed.emit()


func _on_train_departed(tr: Train, i: int) -> void:
	if is_finished():
		return
	if player_state == PlayerState.ON_TRAIN and tr == train and i == tr.last_index():
		_left_on_terminus(tr, i)
		return
	if player_state == PlayerState.ON_TRAIN and tr == train:
		block_next_alight = false
		var j := tr.next_stop_index(i + 1)
		if j >= 0:
			announcement.emit(_next_stop_announcement(tr, j))
		state_changed.emit()
		_maybe_start_boss("train")
		_maybe_start_event()
	elif player_state == PlayerState.ON_PLATFORM and tr.station_at(i) == station_id and tr.direction == direction:
		state_changed.emit()


## 종착역에서 30초 안에 못 내렸다: 회차하는 열차면 그대로 반대 방향으로, 아니면 차고지로 끌려간다.
func _left_on_terminus(tr: Train, i: int) -> void:
	var end_station := tr.station_at(i)
	block_next_alight = false
	if tr.service.loop:
		# 순환선 열차가 운행을 마쳤다: 같은 방향 승강장에 내려 다음 열차를 기다린다 (차고지로 끌려가지 않는다)
		train = null
		_stand_up(false)
		_end_minigames()
		player_state = PlayerState.ON_PLATFORM
		station_id = end_station
		direction = tr.direction
		platform = tr.platform_at(i)
		notice.emit("열차가 %s에서 운행을 마쳤다. 다음 %s 열차를 기다리자." % [network.station_call(end_station), tr.dest_label])
		if is_destination(station_id):
			_finish(true, "%s 도착! 남은 시간 %s" % [network.station_call(station_id), GameClock.format_duration(time_left())])
			return
		state_changed.emit()
		return
	var nxt := scheduler.turns_around(tr)
	if nxt != null:
		train = nxt
		station_id = end_station
		mental = clampf(mental - 5.0, 0.0, 100.0)
		notice.emit("내리지 못했다! 열차가 그대로 반대 방향으로 돌아간다.")
		announcement.emit("이 열차는 %s에서 회차하여 %s 열차로 운행합니다." % [network.station_call(end_station), nxt.display_name()])
		state_changed.emit()
		return
	# 차고지
	train = null
	_stand_up(false)
	_end_minigames()
	asleep = false
	player_state = PlayerState.ON_PLATFORM
	station_id = end_station
	direction = Train.Dir.UP if tr.direction == Train.Dir.DOWN else Train.Dir.DOWN
	platform = 1
	mental = clampf(mental - 15.0, 0.0, 100.0)
	notice.emit("차고지로 끌려갔다! 직원에게 발견되어 %s로 돌아오기까지 %d분이 걸렸다." % [network.station_call(end_station), int(DEPOT_PENALTY_SEC / 60.0)])
	_pending_depot = true


func _on_train_short_turned(tr: Train, j: int) -> void:
	if tr == train and player_state == PlayerState.ON_TRAIN:
		var dest := network.station_name(tr.station_at(j))
		announcement.emit("열차 지연으로 이 열차는 %s행으로 변경되었습니다. %s에서 모두 내려 주시기 바랍니다." % [dest, network.station_call(tr.station_at(j))])
		notice.emit("타고 있는 열차의 행선지가 %s(으)로 바뀌었다!" % dest)


func _next_stop_announcement(tr: Train, j: int) -> String:
	var sid := tr.station_at(j)
	var text := "이번 역은 %s입니다." % network.station_call(sid)
	var tf := network.transfers(sid)
	if not tf.is_empty():
		text += " %s으로 갈아타실 수 있습니다." % ", ".join(PackedStringArray(tf))
	if j == tr.last_index() and tr.service.loop and tr.continuation != null:
		# 순환선 구간 끝: 같은 차량이 계속 달리므로 종착 안내를 하지 않는다
		var nx := tr.continuation
		text += " 이 열차는 %s 열차입니다." % nx.display_name()
		if nx.stops.size() > 1:
			text += _branch_notice(sid, nx.direction, nx.station_at(1))
	elif j == tr.last_index():
		text += " 이 역은 종착역입니다."
	else:
		text += " 이 열차는 %s 열차입니다." % tr.display_name()
		text += _branch_notice(sid, tr.direction, tr.station_at(j + 1))
	return text


## 노선이 갈라지는 역: 이 열차가 가지 않는 갈래로 갈 손님은 갈아타라고 안내
func _branch_notice(sid: String, dir: int, next_id: String) -> String:
	var parts: PackedStringArray = []
	for b: Array in network.branch_destinations(sid, dir, next_id):
		var labs: Array = b[1]
		parts.append("·".join(PackedStringArray(labs.slice(0, 3))))
	if parts.is_empty():
		return ""
	return " %s 방면으로 가실 고객께서는 이번 역에서 내리셔서 열차를 갈아타 주시기 바랍니다." % ", ".join(parts)


func _maybe_start_event(where: String = "train") -> void:
	if _on_limited():
		return   # 특급 지정석: 진상이 없다
	if villains == null or asleep or has_active_event() or is_minigame_active() or boss_battle != null:
		return
	if clock.time_sec - _last_event_t < EVENT_COOLDOWN:
		return
	var ev := villains.roll(clock.time_sec, rng, where, crowd_level() * float(VILLAIN_MULT[difficulty]) * float(mods.get("villain", 1.0)))
	if ev.is_empty():
		return
	if bool(ev.get("standing", false)) and (seated or where != "train"):
		return   # 서 있을 때만 생기는 일 (앞자리가 곧 난다 등)
	ev = _localize_event(ev)
	active_event = ev
	ambient = {}
	_last_event_t = clock.time_sec
	event_started.emit(ev)


## 진상·사건 문구의 {line}을 지금 있는 호선 이름("4호선")으로 바꾼다
func _localize_event(ev: Dictionary) -> Dictionary:
	var here := station_id
	if train != null:
		here = train.station_at(train.status_at(clock.time_sec)["index"])
	var ln := "%s호선" % network.line_of(here)
	var out: Dictionary = ev.duplicate(true)
	for k in ["text", "name"]:
		if out.has(k):
			out[k] = str(out[k]).replace("{line}", ln)
	for c: Dictionary in out.get("choices", []):
		for k in ["label", "result"]:
			if c.has(k):
				c[k] = str(c[k]).replace("{line}", ln)
	return out


func _tick_platform_events(game_sec: float) -> void:
	if player_state != PlayerState.ON_PLATFORM:
		_platform_wait = 0.0
		return
	_platform_wait += game_sec
	while _platform_wait >= PLATFORM_EVENT_INTERVAL:
		_platform_wait -= PLATFORM_EVENT_INTERVAL
		_maybe_start_boss("platform")
		_maybe_start_event("platform")


## 타고 있는 열차가 다음 정차역에서 운행을 끝내도록 바꾼다 (차량 고장 등).
func _short_turn_train() -> void:
	var st := train.status_at(clock.time_sec)
	var j := train.next_stop_index(st["index"])
	if j < 0 or j >= train.last_index():
		return
	scheduler.short_turn_now(train, j, clock.time_sec)


# ── 서서 가기 / 앉아 가기, 미니게임 ────────────────────────
## 서 있으면: 졸음 없음, 멘탈 서서히 감소(혼잡할수록). 앉아 있으면: 멘탈 회복, 졸음 증가.
## 미니게임은 시간이 계속 흐르는 가운데 진행된다 (시작하면 배속은 풀린다).

func _tick_comfort(dt: float) -> void:
	var t := clock.time_sec
	if boss_battle != null:
		return   # 진상 대전 중에는 멘탈·졸음을 대전이 다룬다
	_tick_squeeze(dt)
	if player_state != PlayerState.ON_TRAIN:
		drowsiness = maxf(0.0, drowsiness - DROWSY_FADE * dt)
		return
	var crowd := crowd_level()
	if asleep:
		mental = minf(100.0, mental + SIT_RECOVER * dt)
		drowsiness = maxf(30.0, drowsiness - 0.25 * dt)
		if t >= _sleep_until:
			asleep = false
			drowsiness = 30.0
			notice.emit("헉! 깜빡 잠들었다… 여기가 어디지? %d분쯤 지난 것 같다." % int(round((t - _slept_at) / 60.0)))
			minigame_changed.emit()
			state_changed.emit()
		return
	if seated:
		mental = minf(100.0, mental + SIT_RECOVER * dt)
		_tick_seat_annoy(t, dt)
		var hour := fmod(t / 3600.0, 24.0)
		var gain := DROWSY_GAIN * (1.4 if hour < 7.0 or hour >= 21.0 else 1.0)
		drowsiness = minf(100.0, drowsiness + gain * dt)
	else:
		mental = maxf(0.0, mental - (STAND_DRAIN_BASE + STAND_DRAIN_CROWD * crowd) * float(mods.get("drain", 1.0)) * dt)
		drowsiness = maxf(0.0, drowsiness - DROWSY_FADE * dt)
	_tick_drowsy(t)
	if mental <= 0.0:
		_finish(false, "멘탈이 바닥났다. 오늘은 그냥 집에 가겠습니다…")


## 환승역(다른 노선이 있거나 노선이 갈라지는 역): 승객이 한꺼번에 내리고 탄다
func is_transfer_station(sid: String) -> bool:
	if not network.transfers(sid).is_empty() or not network.transfer_targets(sid).is_empty():
		return true
	return network.next_stations(sid, Train.Dir.DOWN).size() + network.next_stations(sid, Train.Dir.UP).size() > 2


func is_minigame_active() -> bool:
	return not squeeze.is_empty() or not drowsy_prompt.is_empty()


func _end_minigames() -> void:
	var had := is_minigame_active()
	squeeze = {}
	drowsy_prompt = {}
	seat_annoy = {}
	if had:
		minigame_changed.emit()


# 낑겨타기 ────────────────────────────────

func squeeze_press() -> void:
	if squeeze.is_empty():
		return
	squeeze["progress"] = float(squeeze["progress"]) + SQUEEZE_PUSH
	if squeeze["progress"] >= 100.0:
		var tr: Train = squeeze["train"]
		squeeze = {}
		mental = maxf(0.0, mental - 3.0)
		minigame_changed.emit()
		_board_now(tr)
		notice.emit("간신히 밀고 탔다! (멘탈 -3)")


func _tick_squeeze(dt: float) -> void:
	if squeeze.is_empty():
		return
	var tr: Train = squeeze["train"]
	squeeze["progress"] = maxf(0.0, float(squeeze["progress"]) - float(squeeze["decay"]) * dt)
	var i := tr.index_of(station_id)
	if i < 0 or clock.time_sec >= tr.dep(i) or player_state != PlayerState.ON_PLATFORM:
		squeeze = {}
		mental = maxf(0.0, mental - 4.0)
		notice.emit("문이 닫혔다… 밀려나고 말았다. (멘탈 -4)")
		minigame_changed.emit()
		state_changed.emit()


## 남은 시간(게임 초): 문이 닫힐 때까지
func squeeze_time_left() -> float:
	if squeeze.is_empty():
		return 0.0
	var tr: Train = squeeze["train"]
	return maxf(0.0, tr.dep(tr.index_of(station_id)) - clock.time_sec)


# 자리 차지하기 ───────────────────────────

func _on_my_train_stopped(_i: int) -> void:
	if seated:
		# 교통약자 배려석: 가끔 양보해야 할 승객이 탄다
		if priority_seat and not asleep and active_event.is_empty() and rng.randf() < 0.3:
			active_event = {
				"name": "교통약자 배려석", "text": "지팡이를 짚은 어르신이 타서 내 앞에 섰다. 나는 배려석에 앉아 있다.",
				"choices": [
					{ "label": "일어나서 자리를 양보한다", "mental": 6, "stand_up": true, "result": "\"고마워요, 젊은이.\" 마음이 따뜻해졌다." },
					{ "label": "못 본 척 눈을 감는다", "mental": -10, "result": "주변 시선이 따갑다…" },
				],
			}
			event_started.emit(active_event)
		return


## 차내 화면에서 플레이어가 빈자리 앞까지 걸어가면 앉는다 (경쟁 승객보다 먼저 닿아야 한다).
func sit_down(is_priority: bool = false) -> void:
	if seated or player_state != PlayerState.ON_TRAIN or asleep:
		return
	seated = true
	priority_seat = is_priority
	notice.emit("앉았다! 멘탈이 회복되지만 졸음이 올 수 있다. (R: 일어서기)" + (" [교통약자 배려석]" if priority_seat else ""))
	minigame_changed.emit()
	state_changed.emit()


## 서서 자리를 옮길 수 있는지 (차내 화면 이동)
func can_move() -> bool:
	return player_state == PlayerState.ON_TRAIN and not seated and not asleep and not has_active_event()


func stand_up() -> void:
	_stand_up(true)


func _stand_up(announce: bool) -> void:
	if not seated:
		return
	if not seat_annoy.is_empty():
		var y := float(seat_annoy.get("yield", 0.0))
		if announce and y > 0.0:
			mental = minf(100.0, mental + y)
			notice.emit("자리를 양보했다. \"아이고, 고마워요.\" (멘탈 +%d)" % int(y))
			announce = false
		seat_annoy = {}
	seated = false
	priority_seat = false
	drowsy_prompt = {}
	if announce:
		notice.emit("자리에서 일어났다.")
	minigame_changed.emit()
	state_changed.emit()


# 앉아 있을 때 방해 ────────────────────

func _tick_seat_annoy(t: float, dt: float) -> void:
	if not seat_annoy.is_empty():
		mental = maxf(0.0, mental - float(seat_annoy["drain"]) * dt)
		if t >= float(seat_annoy["until"]):
			notice.emit("%s이(가) 사라졌다. 휴…" % seat_annoy["name"])
			seat_annoy = {}
			minigame_changed.emit()
		return
	_annoy_wait += dt
	if _annoy_wait < SEAT_ANNOY_CHECK:
		return
	_annoy_wait = 0.0
	if asleep or rng.randf() > 0.12 + 0.18 * crowd_level():
		return
	start_seat_annoy()


## 방해 요소를 시작한다 (id를 주면 그것, 아니면 무게에 따라 무작위)
func start_seat_annoy(id: String = "") -> void:
	if not seated or not seat_annoy.is_empty() or _on_limited():
		return
	var pick: Dictionary = {}
	if not id.is_empty():
		for a: Dictionary in SEAT_ANNOYANCES:
			if a["id"] == id:
				pick = a
	else:
		var total := 0.0
		for a: Dictionary in SEAT_ANNOYANCES:
			total += float(a["weight"])
		var r := rng.randf() * total
		for a: Dictionary in SEAT_ANNOYANCES:
			r -= float(a["weight"])
			if r <= 0.0:
				pick = a
				break
	if pick.is_empty():
		return
	seat_annoy = pick.duplicate()
	seat_annoy["until"] = clock.time_sec + rng.randf_range(90.0, 240.0)
	notice.emit(str(pick["text"]))
	minigame_changed.emit()


# 졸음 이겨내기 ──────────────────────────

func drowsy_press(key: String) -> void:
	if drowsy_prompt.is_empty():
		return
	if key == drowsy_prompt["key"]:
		drowsiness = maxf(0.0, drowsiness - 22.0)
	else:
		drowsiness = minf(100.0, drowsiness + 12.0)
	drowsy_prompt = {}
	_next_prompt_at = clock.time_sec + rng.randf_range(5.0, 9.0)
	minigame_changed.emit()


func _tick_drowsy(t: float) -> void:
	if not seated:
		return
	if not drowsy_prompt.is_empty() and t >= float(drowsy_prompt["until"]):
		drowsiness = minf(100.0, drowsiness + 12.0)   # 놓쳤다
		drowsy_prompt = {}
		_next_prompt_at = t + rng.randf_range(4.0, 8.0)
		minigame_changed.emit()
	if drowsiness >= 100.0:
		if passives.has("zap"):
			drowsiness = 0.0
			drowsy_prompt = {}
			mental = maxf(0.0, mental - 5.0)
			notice.emit("찌릿! 전기 팔찌가 잠을 깨웠다. (멘탈 -5)")
			item_used.emit("zap")
			minigame_changed.emit()
			return
		_fall_asleep(t)
		return
	if drowsy_prompt.is_empty() and drowsiness >= DROWSY_ALERT and t >= _next_prompt_at:
		var level := clampf((drowsiness - DROWSY_ALERT) / (100.0 - DROWSY_ALERT), 0.0, 1.0)
		var window := lerpf(9.0, 5.0, level)   # 게임 초 (보통 속도에서 1.5초 → 0.8초)
		drowsy_prompt = { "key": DROWSY_KEYS[rng.randi_range(0, DROWSY_KEYS.size() - 1)], "until": t + window, "window": window }
		minigame_changed.emit()


func _fall_asleep(t: float) -> void:
	asleep = true
	drowsy_prompt = {}
	_slept_at = t
	_sleep_until = t + rng.randf_range(150.0, 360.0)
	fell_asleep.emit()
	notice.emit("스르르… 잠들어 버렸다.")
	minigame_changed.emit()
	state_changed.emit()


# ── 진상 대전 ──────────────────────────────────────────────

## 보스를 골라 진상 대전을 시작한다 (실험 모드·출근 모드). boss_id가 비면 직급에 맞게 무작위.
func start_boss(boss_id: String = "") -> BossBattle:
	if boss_data.is_empty() or boss_battle != null or is_finished():
		return null
	if boss_id.is_empty():
		boss_id = pick_boss()
	if boss_id.is_empty():
		return null
	_boss_done = true
	_end_minigames()
	active_event = {}
	boss_battle = BossBattle.new(boss_data, boss_id, self, rng.randi(), boss_rank, boss_allies)
	boss_started.emit(boss_battle)
	return boss_battle


## 직급에 맞는 보스: 최종 보스는 차장(5) 이상, 줄 서기 무법자는 승강장에서
func pick_boss() -> String:
	var pool: Array[String] = []
	for b: Dictionary in boss_data.get("bosses", []):
		if b.get("final", false) and boss_rank < 5:
			continue
		if b["id"] == "line_cutter" and player_state != PlayerState.ON_PLATFORM:
			continue
		if b["id"] != "line_cutter" and player_state == PlayerState.ON_PLATFORM:
			continue
		if b["id"] == "door_totem" and train == null:
			continue
		pool.append(b["id"])
	if pool.is_empty():
		return ""
	return pool[rng.randi_range(0, pool.size() - 1)]


## 대전이 끝나면 화면이 부른다 (결과 반영)
func end_boss() -> Dictionary:
	if boss_battle == null:
		return {}
	var r := boss_battle.result
	boss_battle = null
	last_boss_result = r
	if r.get("lost", "") == "door":
		block_next_alight = true
		mental = maxf(0.0, mental - 10.0)
		notice.emit("문 앞 장승 때문에 내릴 역을 지나쳤다… (멘탈 -10)")
	elif r.get("lost", "") == "mental":
		_finish(false, "진상 대전에서 멘탈이 바닥났다. 오늘은 그냥 집에 가겠습니다…")
	elif r.get("won", false):
		notice.emit("진상 대전 승리! 등급 %s" % r.get("grade", "C"))
	boss_finished.emit(r)
	state_changed.emit()
	return r


func _maybe_start_boss(where: String) -> void:
	if _on_limited():
		return
	if _boss_done or boss_chance <= 0.0 or boss_data.is_empty() or has_active_event() or is_minigame_active():
		return
	if rng.randf() < boss_chance * (0.35 if where == "train" else 0.12):
		start_boss()


# ── 다른 호선 환승 ───────────────────────────────────────

## 이 승강장에서 걸어서 갈아탈 수 있는 곳들: [{ to, dir, label, sec }]
func transfer_options() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if player_state != PlayerState.ON_PLATFORM:
		return out
	for to: String in network.transfer_targets(station_id):
		for dir: int in [Train.Dir.DOWN, Train.Dir.UP]:
			if network.next_stations(to, dir).is_empty():
				continue
			out.append({ "to": to, "dir": dir, "sec": network.transfer_time(station_id, to),
				"label": "%s호선 %s" % [network.line_of(to), network.direction_label(to, dir)] })
	return out


func start_transfer(to: String, dir: int) -> bool:
	if player_state != PlayerState.ON_PLATFORM or has_active_event() or not squeeze.is_empty():
		return false
	if not network.transfer_targets(station_id).has(to):
		return false
	var sec := network.transfer_time(station_id, to)
	player_state = PlayerState.TRANSFER
	transfer_to = to
	transfer_dir = dir
	transfer_from_t = clock.time_sec
	transfer_until = clock.time_sec + sec
	notice.emit("%s호선 갈아타는 곳으로… 사람들에 떠밀려 간다 (약 %d분)" % [network.line_of(to), int(round(sec / 60.0))])
	state_changed.emit()
	return true


## 환승 진행률 (0~1)
func transfer_progress() -> float:
	if player_state != PlayerState.TRANSFER:
		return 0.0
	return clampf((clock.time_sec - transfer_from_t) / maxf(1.0, transfer_until - transfer_from_t), 0.0, 1.0)


func _tick_transfer(dt: float) -> void:
	if player_state != PlayerState.TRANSFER:
		return
	mental = maxf(0.0, mental - 0.012 * dt)   # 인파에 떠밀리는 피로
	if clock.time_sec < transfer_until:
		return
	player_state = PlayerState.ON_PLATFORM
	station_id = transfer_to
	direction = transfer_dir
	platform = 1
	notice.emit("%s %s 승강장에 도착했다. (%s)" % [network.line_badge(station_id), network.station_name(station_id), network.direction_label(station_id, direction)])
	state_changed.emit()


# ── 아이템 ─────────────────────────────────────────────────

## 출근 준비에서 챙긴 아이템을 넣는다. passive는 출근을 시작하면서 소모된다.
func equip_items(slots: Array, defs: Array) -> void:
	item_defs.clear()
	for d: Dictionary in defs:
		item_defs[d["id"]] = d
	item_slots.clear()
	passives.clear()
	for id: String in slots:
		var d: Dictionary = item_defs.get(id, {})
		if d.is_empty():
			item_slots.append("")
		elif d.get("use", "") == "passive":
			if not passives.has(id):
				passives[id] = true
				items_used.append(id)
			item_slots.append(id)   # 슬롯에는 '착용 중'으로 남는다
		else:
			item_slots.append(id)


func item_name(id: String) -> String:
	return str(item_defs.get(id, {}).get("name", id))


func is_passive(id: String) -> bool:
	return item_defs.get(id, {}).get("use", "") == "passive"


## 지금 이 슬롯의 아이템을 쓸 수 있으면 "" 아니면 이유
func item_block_reason(slot: int) -> String:
	if slot < 0 or slot >= item_slots.size() or item_slots[slot].is_empty():
		return "빈 슬롯"
	var id := item_slots[slot]
	if is_passive(id):
		return "챙겨 온 것만으로 효과가 있다"
	if is_finished() or has_active_event() or asleep:
		return "지금은 쓸 수 없다"
	match str(item_defs[id].get("where", "any")):
		"train":
			if player_state != PlayerState.ON_TRAIN:
				return "열차 안에서만 쓸 수 있다"
		"platform":
			if player_state != PlayerState.ON_PLATFORM:
				return "승강장에서만 쓸 수 있다"
		"dwelling":
			if player_state != PlayerState.ON_TRAIN or train.status_at(clock.time_sec)["phase"] != Train.Phase.DWELLING:
				return "열차가 역에 서 있을 때만 쓸 수 있다"
	return ""


func use_item(slot: int) -> bool:
	var why := item_block_reason(slot)
	if not why.is_empty():
		notice.emit("%s: %s" % [item_name(item_slots[slot]) if slot >= 0 and slot < item_slots.size() and not item_slots[slot].is_empty() else "아이템", why])
		return false
	var id := item_slots[slot]
	item_slots[slot] = ""
	items_used.append(id)
	match id:
		"coffee":
			drowsiness = maxf(0.0, drowsiness - 50.0)
			drowsy_prompt = {}
			notice.emit("아이스 아메리카노 원샷! 정신이 번쩍 든다. (졸음 -50)")
		"gimbap":
			mental = minf(100.0, mental + 15.0)
			notice.emit("삼각김밥을 먹었다. 살 것 같다. (멘탈 +15)")
		"garlic":
			mental = maxf(0.0, mental - 3.0)
			notice.emit("마늘 도시락 뚜껑을 열었다… 주변 사람들이 슬금슬금 물러난다. (멘탈 -3)")
		"recorder":
			announcement.emit("이 역은 종착역입니다. 한 분도 빠짐없이 내려 주시기 바랍니다.")
			if rng.randf() < 0.2 and not seated:
				notice.emit("녹음기 소리에 나도 모르게 따라 내려 버렸다!")
				item_used.emit(id)
				_alight()
				return true
			notice.emit("승객들이 우르르 내린다! 자리가 텅 비었다.")
		"whistle":
			_skip_squeeze_once = true
			notice.emit("삐익! 비둘기 떼가 날아들어 사람들이 흩어졌다. 줄 맨 앞이다!")
	item_used.emit(id)
	minigame_changed.emit()
	state_changed.emit()
	return true


# ── 운행 장애 ──────────────────────────────────────────────

func _tick_incidents(game_sec: float) -> void:
	if incidents == null or clock.time_sec - start_sec < incidents.start_grace_sec:
		return
	_incident_wait += game_sec
	while _incident_wait >= incidents.check_interval_sec:
		_incident_wait -= incidents.check_interval_sec
		var rush := villains != null and villains.is_rush_hour(clock.time_sec)
		var r := incidents.roll(clock.time_sec, rng, difficulty, rush)
		var extra := float(mods.get("incident", 1.0)) - 1.0
		if r.is_empty() and extra > 0.0 and rng.randf() < extra:
			r = incidents.roll(clock.time_sec, rng, difficulty, rush)
		if not r.is_empty():
			trigger_incident(r["cause"], r["delay_sec"])


## 운행 장애를 일으킨다. 70%는 내가 갈 길 위, 나머지는 노선 어딘가에서.
func trigger_incident(cause: Dictionary, delay_sec: float, at_station: String = "") -> Dictionary:
	var t := clock.time_sec
	var here := station_id
	var path := network.find_path(here, destination_id, true)
	var sid := at_station
	if sid.is_empty():
		if path.size() > 1 and rng.randf() < 0.7:
			sid = path[rng.randi_range(0, path.size() - 2)]
		else:
			var keys := network.stations.keys()
			sid = keys[rng.randi_range(0, keys.size() - 1)]
	# 영향을 받는 방향: 내 경로의 진행 방향 (경로 밖이면 무작위)
	var dir := Train.Dir.DOWN if rng.randf() < 0.5 else Train.Dir.UP
	var k := path.find(sid)
	if k >= 0 and k < path.size() - 1:
		dir = Train.Dir.DOWN if network.next_stations(sid, Train.Dir.DOWN).has(path[k + 1]) else Train.Dir.UP
	var dirs: Array = [Train.Dir.DOWN, Train.Dir.UP] if cause.get("both_directions", false) else [dir]
	var dir_text := "상·하행" if dirs.size() == 2 else ("하행" if dir == Train.Dir.DOWN else "상행")
	scheduler.block_station(sid, dirs, t, t + delay_sec, str(cause.get("name", "운행 장애")))
	var cancelled := 0
	if float(cause.get("cancel_ratio", 0.0)) > 0.0:
		cancelled = scheduler.cancel_trains(-1, t, float(cause["cancel_ratio"]))
	var info := {
		"time": t, "until": t + delay_sec, "cause_id": cause.get("id", ""), "name": cause.get("name", ""),
		"station": sid, "station_name": network.station_name(sid), "dir_text": dir_text,
		"delay_min": int(round(delay_sec / 60.0)), "cancelled": cancelled,
		"text": IncidentDirector.describe(cause, network.station_name(sid), dir_text),
	}
	incident_log.append(info)
	announcement.emit(info["text"])
	notice.emit("[운행 지연] %s · %s역 %s · 약 %d분" % [info["name"], info["station_name"], dir_text, info["delay_min"]])
	incident_started.emit(info)
	state_changed.emit()
	return info


## 열차 사고로 노선 일부 구간을 통제한다 (그 사이로는 열차가 다니지 않는다).
## 될 수 있으면 플레이어가 갈 길 위에서 고르되, 목적지까지 갈 수 있는 길은 반드시 하나 이상 남긴다.
## 그런 구간이 없으면 갈 길 밖에서 고른다. stations를 주면 그 구간을 통제한다 (테스트용).
func trigger_section_closure(stations: PackedStringArray = PackedStringArray()) -> Dictionary:
	var t := clock.time_sec
	_closure_at = -1.0   # 한 판에 한 번만
	if stations.is_empty():
		stations = _pick_closure()
	if stations.size() < 2:
		return {}
	var dur := roundf(rng.randf_range(CLOSURE_MIN_SEC, CLOSURE_MAX_SEC) / 300.0) * 300.0
	scheduler.close_section(stations, t, t + dur, "열차 사고")
	var a := network.station_name(stations[0])
	var b := network.station_name(stations[stations.size() - 1])
	var line := network.line_of(stations[0])
	var info := {
		"time": t, "until": t + dur, "cause_id": "closure", "name": "열차 사고 · 구간 통제", "closure": true,
		"stations": stations, "station": stations[0], "station_name": "%s~%s" % [a, b], "dir_text": "상·하행 운행 중단",
		"delay_min": int(round(dur / 60.0)), "cancelled": 0,
		"text": "%s호선 %s~%s 구간에서 열차 사고가 발생하여 이 구간의 열차 운행을 중단합니다. 다른 노선을 이용해 주시기 바랍니다." % [line, a, b],
	}
	incident_log.append(info)
	announcement.emit(info["text"])
	phone_alert.emit("[열차 사고] %s호선 %s~%s 구간 운행 통제 (약 %d분). 노선도에서 빨간 구간을 확인하세요" % [line, a, b, info["delay_min"]])
	incident_started.emit(info)
	_extend_deadline_for_closure()
	state_changed.emit()
	return info


## 통제 구간 고르기: 지금 위치 → 목적지 길 위의 같은 노선 연속 2~3구간 중, 막아도 목적지까지 다른 길이 있는 곳
func _pick_closure() -> PackedStringArray:
	var here := station_id
	if train != null:
		var st := train.status_at(clock.time_sec)
		var j := train.next_stop_index(st["index"])
		here = train.station_at(j if j >= 0 else st["index"])
	var path := network.find_path(here, destination_id, true)
	var base_time := network.travel_time(here, destination_id, _closed_edges())
	var candidates: Array[PackedStringArray] = []
	for s in range(1, path.size() - 2):
		for k: int in [3, 2]:
			if s + k >= path.size():
				continue
			var seg := path.slice(s, s + k + 1)
			if _valid_closure(seg, here) and network.travel_time(here, destination_id, _closed_edges(seg)) <= base_time + CLOSURE_MAX_DETOUR_SEC:
				candidates.append(seg)
	if not candidates.is_empty():
		return candidates[rng.randi_range(0, candidates.size() - 1)]   # 판의 시드로 고른다 (같은 판이면 같은 결과)
	# 갈 길 위에서는 막을 수 없다 (우회로가 없음): 갈 길과 겹치지 않는 다른 곳에서
	var tries := 0
	while tries < 60:
		tries += 1
		var c: Dictionary = network.chains[rng.randi_range(0, network.chains.size() - 1)]
		var ids: Array = c["stations"]
		if ids.size() < 4:
			continue
		var s0 := rng.randi_range(0, ids.size() - 4)
		var seg := PackedStringArray(ids.slice(s0, s0 + 4))
		var touches := false
		for sid in seg:
			if path.has(sid) or sid == here:
				touches = true
		if not touches and _valid_closure(seg, here):
			return seg
	return PackedStringArray()


func _valid_closure(seg: PackedStringArray, here: String) -> bool:
	var line := network.line_of(seg[0])
	for k in seg.size():
		if network.line_of(seg[k]) != line:
			return false   # 환승 통로는 막지 않는다
		if k > 0 and network.run_time(seg[k - 1], seg[k]) < 0.0:
			return false
		if k > 0 and k < seg.size() - 1 and (seg[k] == destination_id or seg[k] == here):
			return false   # 목적지·현재 위치가 통제 구간 안쪽이면 안 된다
	return not network.find_path(here, destination_id, true, _closed_edges(seg)).is_empty()


## 지금 통제 중인 구간 + seg 구간을 막은 것으로 친 { "a|b": true }
func _closed_edges(seg: PackedStringArray = PackedStringArray()) -> Dictionary:
	var blocked := {}
	for c: Dictionary in scheduler.active_closures(clock.time_sec):
		blocked.merge(c["edges"])
	for k in seg.size() - 1:
		blocked[seg[k] + "|" + seg[k + 1]] = true
		blocked[seg[k + 1] + "|" + seg[k]] = true
	return blocked


## 통제 때문에 시간 안에 갈 길이 없어지면 그만큼 제한시간을 늘려 준다 (지연 증명서)
func _extend_deadline_for_closure() -> void:
	var here := station_id
	var dir := direction
	if train != null:
		var st := train.status_at(clock.time_sec)
		var j := train.next_stop_index(st["index"])
		here = train.station_at(j if j >= 0 else st["index"])
		dir = train.direction
	var plat := platform
	if train != null:
		var tj := train.index_of(here)
		plat = train.platform_at(tj) if tj >= 0 else 1
	var plan := RoutePlanner.new(scheduler).plan(here, dir, clock.time_sec, destination_id, plat)
	var arrival: float = plan["arrival"]
	if arrival == INF:
		return
	var need := arrival + float(SLACK_SEC[difficulty]) + 300.0   # 갑자기 우회해야 하니 5분 더
	if need > deadline_sec:
		var add := int(ceil((need - deadline_sec) / 60.0))
		deadline_sec += add * 60.0
		time_limit_min += add
		notice.emit("열차 사고 지연 증명서가 나왔다! 제한시간 +%d분" % add)


## 내가 탄 열차, 또는 내 역으로 오는 같은 방향 열차가 장애·간격 조정으로 역에 묶이면 휴대전화로 알린다.
func _check_held_trains() -> void:
	var t := clock.time_sec
	# 내가 탄 열차가 역과 역 사이에서 앞 열차 때문에 멈췄다
	if train != null and train.is_signal_waiting(t):
		var i: int = train.status_at(t)["index"]
		var skey := "signal:%d:%d" % [train.id, i]
		if not _held_notified.has(skey):
			_held_notified[skey] = true
			announcement.emit("앞 열차와의 간격 조정을 위해 잠시 정차하겠습니다. 바쁘신 고객 여러분께 양해 말씀 드립니다.")
			phone_alert.emit("타고 있는 열차가 %s 앞에서 열차 간격 조정 때문에 멈췄다 (약 %d분)" % [network.station_call(train.station_at(i)), maxi(1, int(round((train.signal_window(i).y - t) / 60.0)))])
	var dir := train.direction if train != null else direction
	for tr in scheduler.trains:
		var mine := tr == train
		if not mine:
			if tr.direction != dir:
				continue
			var k := tr.index_of(station_id)
			if k < 0 or tr.arr(k) < t or tr.arr(k) - t > 900.0 or not tr.stops_at_index(k):
				continue   # 이미 지나갔거나 15분 넘게 남은 열차는 알리지 않는다
		var why := tr.held_text(t)
		if why.is_empty():
			continue
		var i: int = tr.status_at(t)["index"]
		var key := "%d:%d" % [tr.id, i]
		if _held_notified.has(key):
			continue
		_held_notified[key] = true
		var where := network.station_call(tr.station_at(i))
		var wait_min := maxi(1, int(round((tr.dep(i) - t) / 60.0)))
		if mine:
			phone_alert.emit("타고 있는 열차가 %s에서 %s 때문에 정차 중 (약 %d분)" % [where, why, wait_min])
		else:
			var eta_min := maxi(1, int(round((tr.arr(tr.index_of(station_id)) - t) / 60.0)))
			phone_alert.emit("%s 열차가 %s에서 %s 때문에 정차 중 · %s 도착 약 %d분 후" % [tr.display_name(), where, why, network.station_name(station_id), eta_min])


func _check_door_close() -> void:
	var tr: Train = null
	var i := -1
	if player_state == PlayerState.ON_TRAIN:
		tr = train
		var st := tr.status_at(clock.time_sec)
		if st["phase"] != Train.Phase.DWELLING:
			return
		i = st["index"]
	else:
		return
	var key := "%d:%d" % [tr.id, i]
	if tr.dep(i) - clock.time_sec <= Train.DOOR_SEC + 2.0 and not _announced_door.has(key):
		_announced_door[key] = true
		announcement.emit("출입문 닫습니다.")


func _check_approach() -> void:
	if player_state != PlayerState.ON_PLATFORM:
		return
	# 서지 않고 지나가는 열차 (급행 통과)
	var pass_info := scheduler.train_passing(station_id, direction, clock.time_sec, 40.0, 0.0)
	if not pass_info.is_empty() and not _announced_approach.has(-(pass_info["train"] as Train).id - 1):
		_announced_approach[-(pass_info["train"] as Train).id - 1] = true
		announcement.emit("지금 이 역을 통과하는 열차가 있습니다. 안전선 밖으로 한 걸음 물러서 주시기 바랍니다.")
	for info in scheduler.upcoming(station_id, direction, clock.time_sec, 2, platform_filter()):
		var tr: Train = info["train"]
		if info["dwelling"] or info["eta"] > APPROACH_NOTICE_SEC or _announced_approach.has(tr.id):
			continue
		_announced_approach[tr.id] = true
		announcement.emit("이번 열차는 %s 열차입니다. 지금 열차가 들어오고 있습니다. 안전선 밖으로 한 걸음 물러서 주시기 바랍니다." % tr.display_name())
