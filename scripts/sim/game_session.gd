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

enum PlayerState { ON_PLATFORM, ON_TRAIN, FINISHED }

const PLATFORM_SWITCH_SEC := 60.0   ## 반대편 승강장으로 건너가는 시간
const APPROACH_NOTICE_SEC := 60.0   ## 열차 접근 안내 시점

var network: RailNetwork
var scheduler: TrainScheduler
var villains: VillainDirector
var clock := GameClock.new()
var rng := RandomNumberGenerator.new()

var mission: Dictionary = {}
var destination_id: String = ""
var deadline_sec: float = 0.0

var player_state: int = PlayerState.ON_PLATFORM
var station_id: String = ""            ## 승강장에 있으면 현재 역, 열차 안이면 마지막 정차역
var direction: int = Train.Dir.DOWN    ## 승강장 방향(하행/상행)
var train: Train = null
var mental: float = 100.0
var block_next_alight: bool = false
var active_event: Dictionary = {}
var success: bool = false
var finish_reason: String = ""

var _announced_approach: Dictionary = {}  ## train.id -> true


func setup(net: RailNetwork, villain_director: VillainDirector, mission_data: Dictionary, seed_value: int = -1) -> void:
	network = net
	villains = villain_director
	mission = mission_data
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()

	var start := GameClock.parse_hhmm(mission.get("start_time", "08:00"))
	clock.time_sec = start
	deadline_sec = start + float(mission.get("time_limit_min", 30)) * 60.0
	station_id = mission.get("start", "")
	destination_id = mission.get("destination", "")
	direction = Train.Dir.UP if mission.get("start_direction", "down") == "up" else Train.Dir.DOWN

	scheduler = TrainScheduler.new(network)
	scheduler.build(start - 3.0 * 3600.0, deadline_sec + 1800.0, rng)
	scheduler.sync_to(start)
	scheduler.train_arrived.connect(_on_train_arrived)
	scheduler.train_departed.connect(_on_train_departed)


# ── 진행 ───────────────────────────────────────────────────

## 매 프레임 호출. 이벤트 선택 중이거나 끝났으면 시간이 멈춘다.
func tick(real_delta: float) -> void:
	if is_finished() or has_active_event():
		return
	advance_game_time(clock.step(real_delta))


func advance_game_time(game_sec: float) -> void:
	var prev := clock.time_sec
	clock.time_sec += game_sec
	scheduler.update(prev, clock.time_sec)
	if is_finished():
		return
	_check_approach()
	if clock.time_sec >= deadline_sec:
		_finish(false, "제한시간 초과! 지각입니다.")


func is_finished() -> bool:
	return player_state == PlayerState.FINISHED


func has_active_event() -> bool:
	return not active_event.is_empty()


func time_left() -> float:
	return deadline_sec - clock.time_sec


# ── 플레이어 행동 ──────────────────────────────────────────

func boardable_trains() -> Array[Train]:
	if player_state != PlayerState.ON_PLATFORM:
		return []
	return scheduler.trains_dwelling_at(station_id, direction, clock.time_sec)


func board(tr: Train) -> void:
	if not boardable_trains().has(tr):
		return
	train = tr
	player_state = PlayerState.ON_TRAIN
	notice.emit("%s 열차에 탔다." % tr.display_name())
	state_changed.emit()


func can_alight() -> bool:
	if player_state != PlayerState.ON_TRAIN or train == null or block_next_alight:
		return false
	return train.status_at(clock.time_sec)["phase"] == Train.Phase.DWELLING


func alight() -> void:
	if can_alight():
		_alight()


func switch_platform() -> void:
	if player_state != PlayerState.ON_PLATFORM or has_active_event():
		return
	direction = Train.Dir.UP if direction == Train.Dir.DOWN else Train.Dir.DOWN
	notice.emit("반대편 승강장(%s)으로 건너갔다." % network.direction_label(station_id, direction))
	advance_game_time(PLATFORM_SWITCH_SEC)
	state_changed.emit()


func choose_option(index: int) -> void:
	if not has_active_event():
		return
	var outcome := villains.resolve(active_event, index, rng)
	active_event = {}
	mental = clampf(mental + outcome["mental"], 0.0, 100.0)
	if outcome["block_next_alight"]:
		block_next_alight = true
	if outcome["train_delay"] > 0.0 and train != null:
		scheduler.delay_train(train, clock.time_sec, outcome["train_delay"])
	event_finished.emit(outcome["text"])
	if mental <= 0.0:
		_finish(false, "멘탈이 바닥났다. 오늘은 그냥 집에 가겠습니다…")
		return
	state_changed.emit()


# ── 내부 ───────────────────────────────────────────────────

func _alight() -> void:
	var tr := train
	station_id = tr.station_at(tr.status_at(clock.time_sec)["index"])
	direction = tr.direction
	train = null
	block_next_alight = false
	player_state = PlayerState.ON_PLATFORM
	notice.emit("%s에서 내렸다." % network.station_call(station_id))
	if station_id == destination_id:
		_finish(true, "%s 도착! 남은 시간 %s" % [network.station_call(station_id), GameClock.format_duration(time_left())])
		return
	state_changed.emit()


func _finish(is_success: bool, reason: String) -> void:
	if is_finished():
		return
	player_state = PlayerState.FINISHED
	success = is_success
	finish_reason = reason
	clock.fast = false
	mission_finished.emit(is_success, reason)


func _on_train_arrived(tr: Train, i: int) -> void:
	if is_finished():
		return
	var sid := tr.station_at(i)
	if player_state == PlayerState.ON_TRAIN and tr == train:
		station_id = sid
		clock.fast = false
		if i == tr.last_index():
			announcement.emit("이 역은 종착역인 %s입니다. 한 분도 빠짐없이 내려 주시기 바랍니다." % network.station_call(sid))
			_alight_at_terminus(tr, i)
			return
		announcement.emit("%s, %s입니다." % [network.station_name(sid), network.station_call(sid)])
		if block_next_alight:
			notice.emit("문 앞이 꽉 막혀 내릴 수가 없다!")
		state_changed.emit()
	elif player_state == PlayerState.ON_PLATFORM and sid == station_id and tr.direction == direction:
		if i < tr.last_index():
			clock.fast = false
			notice.emit("%s 열차가 도착했다." % tr.display_name())
		state_changed.emit()


func _alight_at_terminus(tr: Train, i: int) -> void:
	station_id = tr.station_at(i)
	direction = tr.direction
	train = null
	block_next_alight = false
	player_state = PlayerState.ON_PLATFORM
	if station_id == destination_id:
		_finish(true, "%s 도착! 남은 시간 %s" % [network.station_call(station_id), GameClock.format_duration(time_left())])
		return
	notice.emit("종착역 %s에서 내렸다." % network.station_call(station_id))
	state_changed.emit()


func _on_train_departed(tr: Train, i: int) -> void:
	if is_finished():
		return
	if player_state == PlayerState.ON_TRAIN and tr == train:
		block_next_alight = false
		var j := tr.next_stop_index(i + 1)
		if j >= 0:
			announcement.emit(_next_stop_announcement(tr, j))
		state_changed.emit()
		_maybe_start_event()
	elif player_state == PlayerState.ON_PLATFORM and tr.station_at(i) == station_id and tr.direction == direction:
		state_changed.emit()


func _next_stop_announcement(tr: Train, j: int) -> String:
	var sid := tr.station_at(j)
	var text := "이번 역은 %s입니다." % network.station_call(sid)
	var tf := network.transfers(sid)
	if not tf.is_empty():
		text += " %s으로 갈아타실 수 있습니다." % ", ".join(PackedStringArray(tf))
	if j == tr.last_index():
		text += " 이 역은 종착역입니다."
	else:
		text += " 이 열차는 %s 열차입니다." % tr.display_name()
	return text


func _maybe_start_event() -> void:
	if villains == null:
		return
	var ev := villains.roll(clock.time_sec, rng)
	if ev.is_empty():
		return
	active_event = ev
	clock.fast = false
	event_started.emit(ev)


func _check_approach() -> void:
	if player_state != PlayerState.ON_PLATFORM:
		return
	for info in scheduler.upcoming(station_id, direction, clock.time_sec, 2):
		var tr: Train = info["train"]
		if info["dwelling"] or info["eta"] > APPROACH_NOTICE_SEC or _announced_approach.has(tr.id):
			continue
		_announced_approach[tr.id] = true
		announcement.emit("이번 열차는 %s 열차입니다. 지금 열차가 들어오고 있습니다. 안전선 밖으로 한 걸음 물러서 주시기 바랍니다." % tr.display_name())
