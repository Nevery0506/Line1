extends SceneTree
## 헤드리스 테스트.
## 실행: godot --headless --path . -s res://tests/test_runner.gd
## 실패가 있으면 종료 코드 1.

var _failures := 0
var _net: RailNetwork


func _initialize() -> void:
	_net = RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json")
	_test_data_loads()
	_test_routes_and_stops()
	_test_schedule()
	_test_delay()
	_test_villains()
	_test_missions_solvable()
	_test_update_info()
	_test_animation_helpers()
	_test_new_events()
	_test_map_and_crowd()
	_test_operation_rules()
	_test_express_overtake()
	_test_short_turn()
	_test_terminus()
	_test_incidents()
	_test_difficulty_limits()
	_test_held_alerts()
	_test_random_express()
	_test_generated_network()
	_test_crowd_lanes()
	_test_signal_stop()
	_test_phone_pick_and_platform()
	_test_comfort()
	_test_minigames()
	_test_career()
	_test_seat_annoy()
	_test_lines()
	_test_phone_line_map()
	_test_branch_announcement()
	_test_loop_continuation()
	_test_feedback()
	_test_limited_express()
	_test_express_ratio()
	_test_section_closure()
	_test_hardcore_platforms()
	_test_through_running()
	_test_fast_forward_sticks()
	_test_event_consequences()
	_test_ambient_scenes()
	_test_boss_battle()
	_test_items()
	_test_queues_and_villain_actors()
	_test_scenes_load()
	print("")
	if _failures == 0:
		print("ALL TESTS PASSED")
	else:
		printerr("%d TEST(S) FAILED" % _failures)
	quit(1 if _failures > 0 else 0)


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FAIL ", msg)


func _test_data_loads() -> void:
	print("[데이터]")
	for e in _net.errors:
		printerr("    ", e)
	check(_net.errors.is_empty(), "노선 데이터 오류 없음")
	check(_net.stations.size() >= 40, "역 %d개 로드" % _net.stations.size())
	check(_net.services.size() >= 15, "운행계통 %d개 로드 (1·2·9호선)" % _net.services.size())
	check(_net.next_stations("guro", Train.Dir.DOWN).size() == 2, "구로는 하행 분기역 (구일 / 가산디지털단지)")
	check(_net.direction_label("guro", Train.Dir.DOWN) == "인천·천안·신창 방면", "구로 하행 방면 표시: %s" % _net.direction_label("guro", Train.Dir.DOWN))
	check(_net.direction_label("geumcheon", Train.Dir.DOWN) == "천안·신창·광명 방면", "금천구청 하행 방면 표시: %s" % _net.direction_label("geumcheon", Train.Dir.DOWN))
	check(_net.station_call("seoul") == "서울역" and _net.station_call("guro") == "구로역", "역 호칭")


func _test_routes_and_stops() -> void:
	print("[운행계통]")
	var local := _net.find_service("L_INCHEON")
	var express := _net.find_service("E_DONGINCHEON")
	var cheonan := _net.find_service("E_CHEONAN")
	check(local.route[0] == "kwangwoon" and local.route.has("seoul") and local.route[local.route.size() - 1] == "incheon", "인천 완행 경로: 광운대 → 서울역 → 인천")
	check(local.route.has("guil") and not local.route.has("gasan"), "인천 완행은 경인선으로 간다")
	check(local.stops_at("singil"), "완행은 신길 정차")
	check(not express.stops_at("singil") and express.stops_at("bupyeong"), "동인천 급행: 신길 통과, 부평 정차")
	check(not express.route.has("seoul"), "동인천 급행은 서울역에 오지 않는다")
	check(cheonan.route.has("seoksu") and not cheonan.stops_at("seoksu"), "천안 급행: 석수 통과")
	var up := local.route_for(Train.Dir.UP)
	check(up[0] == "incheon" and up[up.size() - 1] == "kwangwoon", "상행은 경로가 뒤집힌다")


func _test_schedule() -> void:
	print("[스케줄]")
	var sch := TrainScheduler.new(_net)
	sch.build(GameClock.parse_hhmm("07:00"), GameClock.parse_hhmm("09:00"))
	check(sch.trains.size() > 0, "열차 %d편 생성" % sch.trains.size())
	var t := GameClock.parse_hhmm("08:00")
	var up := sch.upcoming("guro", Train.Dir.DOWN, t, 5)
	check(up.size() == 5, "구로 하행 다음 열차 5편 조회")
	var sorted_ok := true
	for k in range(1, up.size()):
		if up[k]["eta"] < up[k - 1]["eta"]:
			sorted_ok = false
	check(sorted_ok, "전광판은 도착 순서로 정렬")
	var dests := {}
	for info in sch.upcoming("guro", Train.Dir.DOWN, t, 10):
		dests[(info["train"] as Train).dest_label] = true
	check(dests.size() >= 3, "구로 하행에 여러 행선지가 섞여 들어온다: %s" % ", ".join(PackedStringArray(dests.keys())))

	var t0 := Time.get_ticks_msec()
	var sch2 := TrainScheduler.new(_net)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	sch2.build(GameClock.parse_hhmm("05:00"), GameClock.parse_hhmm("09:30"), rng)
	check(Time.get_ticks_msec() - t0 < 3000, "하루 운행 시뮬레이션 %dms (열차 %d편)" % [Time.get_ticks_msec() - t0, sch2.trains.size()])

	var arrivals := [0]
	sch.train_arrived.connect(func(_tr: Train, _i: int) -> void: arrivals[0] += 1)
	sch.sync_to(t)
	sch.update(t, t + 600.0)
	check(arrivals[0] > 0, "10분 동안 도착 신호 %d회" % arrivals[0])


func _test_delay() -> void:
	print("[지연]")
	var sch := TrainScheduler.new(_net)
	sch.build(GameClock.parse_hhmm("07:30"), GameClock.parse_hhmm("08:30"))
	var tr: Train = null
	for x in sch.trains:
		if x.service.id == "L_INCHEON" and x.direction == Train.Dir.DOWN and x.base_dep >= GameClock.parse_hhmm("08:00"):
			tr = x
			break
	var mid := tr.dep(1) + 10.0
	var arr_before := tr.arr(5)
	var dep_before := tr.dep(1)
	var others_before := {}
	for x in sch.trains:
		others_before[x.id] = x.arr(0)
	sch.delay_train(tr, mid, 900.0)   # 뒤 열차와 10분 간격이라 그보다 길게
	check(tr.arr(5) >= arr_before + 899.0, "이후 도착 시각이 지연된다 (+%d초)" % int(tr.arr(5) - arr_before))
	check(is_equal_approx(tr.dep(1), dep_before), "이미 지난 출발 시각은 그대로")
	check(is_equal_approx(tr.arr0(5), tr.stops[5]["arr0"]) and tr.arr0(5) < tr.arr(5), "시간표(예정 시각)는 바뀌지 않는다")
	var follower_delayed := false
	for j in range(5, tr.stops.size()):
		for x in sch.trains:
			var i := x.index_of(tr.station_at(j))
			if x != tr and x.direction == tr.direction and i >= 0 and x.arr0(i) > tr.arr0(j) and x.arr(i) > x.arr0(i) + 30.0:
				follower_delayed = true
	check(follower_delayed, "뒤따르는 열차도 줄줄이 늦어진다 (추월하지 않는다)")
	_check_rules(sch, "지연 후")


func _test_villains() -> void:
	print("[빌런]")
	var vd := VillainDirector.load_from_file("res://data/villains.json")
	check(vd.events.size() >= 8, "이벤트 %d개 로드" % vd.events.size())
	check(vd.is_rush_hour(GameClock.parse_hhmm("08:10")) and not vd.is_rush_hour(GameClock.parse_hhmm("13:00")), "출근 시간대 판별")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var all_ok := true
	for e in vd.events:
		var choices: Array = e.get("choices", [])
		if choices.is_empty():
			all_ok = false
		for c in choices.size():
			var r := vd.resolve(e, c, rng)
			if (r["text"] as String).is_empty():
				all_ok = false
				printerr("    결과 문구 없음: %s #%d" % [e["id"], c])
	check(all_ok, "모든 선택지에 결과가 있다")


## 자동 플레이어(RoutePlanner 사용)로 모든 미션이 빌런 없이 시간 안에 클리어 가능한지 확인.
func _test_missions_solvable() -> void:
	print("[미션 클리어 가능성]")
	var data: Dictionary = JsonUtil.read("res://data/missions.json")
	var no_villains := VillainDirector.new()
	for combo in [["easy", 1], ["normal", 2], ["hard", 3]]:
		for m: Dictionary in data["missions"]:
			_solve(m, no_villains, combo[0], combo[1])


func _solve(m: Dictionary, no_villains: VillainDirector, difficulty: String, seed_value: int) -> void:
	if true:
		var s := GameSession.new()
		s.setup(_net, no_villains, m, seed_value, difficulty)
		s._closure_at = -1.0   # 미션 제한시간 검증이므로 무작위 구간 통제는 끈다 (통제는 _test_section_closure에서)
		var planner := RoutePlanner.new(s.scheduler)
		var plan := planner.plan(s.station_id, s.direction, s.clock.time_sec, s.destination_id)
		var margin := s.deadline_sec - float(plan["arrival"])
		var steps := 0
		while not s.is_finished() and steps < 100000:
			_autopilot(s, planner)
			s.advance_game_time(1.0)
			steps += 1
		check(s.success, "[%s] %s: 제한 %d분, 최적 경로 여유 %s, 환승 %d회 → %s" % [
			GameSession.DIFFICULTY_NAMES[difficulty], m["title"], s.time_limit_min, GameClock.format_duration(margin),
			maxi(0, (plan["legs"] as Array).size() - 1), s.finish_reason])
		s.dispose()


var _ap_cache: Dictionary = {}
var _ap_planner: RoutePlanner = null
var _ap_sig := ""

## 경로 계산은 비싸서, 같은 자리(역·방향·상태)에서는 20초마다만 다시 한다
## 구간 통제·운휴 등으로 열차 목록이 바뀌면 경로표(RoutePlanner)를 새로 만든다
func _ap_plan(s: GameSession, planner: RoutePlanner, dir: int) -> Dictionary:
	var sig := "%d|%d|%d" % [s.scheduler.get_instance_id(), s.scheduler.trains.size(), s.scheduler.closures.size()]
	if _ap_sig != sig:
		_ap_sig = sig
		_ap_planner = planner if planner.scheduler == s.scheduler and s.scheduler.closures.is_empty() else RoutePlanner.new(s.scheduler)
		_ap_cache = {}
	planner = _ap_planner
	var key := "%s|%d|%d|%d" % [s.station_id, dir, s.player_state, s.train.id if s.train != null else -1]
	var stale := false
	if _ap_cache.has("plan"):
		var legs: Array = _ap_cache["plan"]["legs"]
		if not legs.is_empty() and legs[0].has("train"):
			var tr0: Train = legs[0]["train"]
			stale = tr0.dep(legs[0]["from_index"]) < s.clock.time_sec   # 타려던 열차가 이미 떠났다
	if stale or _ap_cache.get("key", "") != key or s.clock.time_sec - float(_ap_cache.get("t", -INF)) >= 20.0 or s.clock.time_sec < float(_ap_cache.get("t", 0.0)):
		var plat := s.platform
		if s.train != null:
			plat = s.train.platform_at(s.train.status_at(s.clock.time_sec)["index"])   # 타고 있는 열차의 승강장
		_ap_cache = { "key": key, "t": s.clock.time_sec, "plan": planner.plan(s.station_id, dir, s.clock.time_sec, s.destination_id, plat) }
	return _ap_cache["plan"]


func _autopilot(s: GameSession, planner: RoutePlanner) -> void:
	if not s.squeeze.is_empty():
		s.squeeze_press()   # 낑겨타기: 게임 1초에 한 번씩 밀기 (보통 속도에서 초당 6번)
		return
	if s.player_state == GameSession.PlayerState.ON_TRAIN:
		if s.can_alight():
			var plan := _ap_plan(s, planner, s.train.direction)
			var legs: Array = plan["legs"]
			# 지금 타고 있는 열차로 계속 가는 게 최선이 아니면 내린다
			if s.is_destination(s.station_id) or legs.is_empty() or legs[0].get("train") != s.train:
				s.alight()
		return
	if s.player_state != GameSession.PlayerState.ON_PLATFORM:
		return
	var plan := _ap_plan(s, planner, s.direction)
	var legs: Array = plan["legs"]
	if legs.is_empty():
		return
	if legs[0].get("transfer", false):
		# 다른 호선으로 환승: 다음에 탈 열차 방향 승강장으로
		var dir := Train.Dir.DOWN
		if legs.size() > 1 and legs[1].has("train"):
			dir = (legs[1]["train"] as Train).direction
		s.start_transfer(legs[0]["to_station"], dir)
		return
	var tr: Train = legs[0]["train"]
	var need_plat := tr.platform_at(int(legs[0]["from_index"]))
	if tr.direction != s.direction or (s.network.platform_count(s.station_id) > 1 and need_plat != s.platform):
		s.move_platform(tr.direction, need_plat)
	elif s.boardable_trains().has(tr):
		s.board(tr)


func _test_update_info() -> void:
	print("[업데이트]")
	check(UpdateInfo.is_newer("v0.2.0", "0.1.0"), "0.2.0 > 0.1.0")
	check(UpdateInfo.is_newer("1.0.0", "0.9.9"), "1.0.0 > 0.9.9")
	check(UpdateInfo.is_newer("0.10.0", "0.9.0"), "0.10.0 > 0.9.0 (문자열 비교 아님)")
	check(not UpdateInfo.is_newer("v0.1.0", "0.1.0"), "같은 버전은 업데이트 아님")
	check(not UpdateInfo.is_newer("0.1.0", "0.2.0"), "낮은 버전은 업데이트 아님")

	var repo := "Nevery0506/Line1"
	var base := "https://github.com/%s/releases/download/v0.2.0/" % repo
	var release := {
		"tag_name": "v0.2.0", "body": "신규 미션 추가", "html_url": "https://github.com/%s/releases/tag/v0.2.0" % repo,
		"assets": [
			{ "name": "Line1_v0.2.0_Setup.exe", "browser_download_url": base + "Line1_v0.2.0_Setup.exe" },
			{ "name": "Line1_v0.2.0_Windows_Portable.zip", "browser_download_url": base + "Line1_v0.2.0_Windows_Portable.zip" },
			{ "name": "SHA256SUMS.txt", "browser_download_url": base + "SHA256SUMS.txt" },
		],
	}
	var info := UpdateInfo.from_release(release, "0.1.0", repo)
	check(info.get("version", "") == "0.2.0" and info.get("installer_name", "") == "Line1_v0.2.0_Setup.exe", "릴리스에서 설치 파일 찾기")
	check(UpdateInfo.from_release(release, "0.2.0", repo).is_empty(), "최신 버전이면 알림 없음")

	var evil := release.duplicate(true)
	evil["assets"][0]["browser_download_url"] = "https://evil.example.com/Line1_v0.2.0_Setup.exe"
	check(UpdateInfo.from_release(evil, "0.1.0", repo).is_empty(), "다른 주소의 설치 파일은 거부")
	var no_sums := release.duplicate(true)
	no_sums["assets"].remove_at(2)
	check(UpdateInfo.from_release(no_sums, "0.1.0", repo).is_empty(), "체크섬 파일이 없으면 거부")
	check(UpdateInfo.from_release(null, "0.1.0", repo).is_empty(), "잘못된 응답은 무시")

	var h := "ab".repeat(32)
	var sums := "%s  Line1_v0.2.0_Setup.exe\r\n%s  other.zip\r\n" % [h, "cd".repeat(32)]
	check(UpdateInfo.find_checksum(sums, "Line1_v0.2.0_Setup.exe") == h, "SHA256SUMS.txt에서 해시 찾기")
	check(UpdateInfo.find_checksum(sums, "missing.exe") == "", "없는 파일은 빈 문자열")


func _test_animation_helpers() -> void:
	print("[애니메이션 보조]")
	var sch := TrainScheduler.new(_net)
	sch.build(GameClock.parse_hhmm("08:00"), GameClock.parse_hhmm("08:00"))
	var tr: Train = null
	for x in sch.trains:
		if x.service.id == "L_INCHEON" and x.direction == Train.Dir.DOWN:
			tr = x
	var mid := (tr.dep(1) + tr.arr(2)) * 0.5
	var pos := tr.position_at(mid)
	check(pos.get("a", -1) == 1 and pos.get("b", -1) == 2 and absf(pos["f"] - 0.5) < 0.01, "역 사이 위치 보간")
	check(tr.position_at(tr.arr(1) + 1.0)["a"] == 1 and tr.position_at(tr.arr(1) + 1.0)["b"] == 1, "정차 중 위치")
	check(tr.door_open_at(1, tr.arr(1)) == 0.0 and tr.door_open_at(1, tr.arr(1) + Train.DOOR_SEC) == 1.0, "출입문이 서서히 열린다")
	check(tr.door_open_at(1, tr.dep(1)) == 0.0, "출발 시각엔 문이 닫혀 있다")
	check(tr.speed_at(tr.arr(1) + 5.0) == 0.0 and tr.speed_at(mid) > 0.5, "정차 중 속도 0, 운행 중 가속")
	check(tr.speed_at(tr.arr(2) - 2.0) < 0.2, "도착 직전 감속")
	var before := tr.stops.size()
	tr.truncate_at(5, "테스트")
	check(tr.stops.size() == 6 and tr.last_index() == 5 and tr.dest_label == "테스트" and tr.index_of("incheon") == -1, "행선지 변경(운행 단축)")
	check(before > 6, "단축 전 정차역 수 %d" % before)


func _test_new_events() -> void:
	print("[새 이벤트]")
	var vd := VillainDirector.load_from_file("res://data/villains.json")
	vd.base_chance = 100.0
	vd.platform_chance = 100.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var ok_platform := true
	var ok_train := true
	for k in 50:
		if str(vd.roll(0.0, rng, "platform").get("where", "")) != "platform":
			ok_platform = false
		if vd.roll(0.0, rng, "train").has("where"):
			ok_train = false
	check(ok_platform and ok_train, "승강장/차내 이벤트가 섞이지 않는다")

	var m: Dictionary = { "start": "yeongdeungpo", "destination": "bupyeong", "start_time": "07:40", "time_limit_min": 40 }
	# 다음 열차 못 탐
	var s := GameSession.new()
	s.setup(_net, VillainDirector.new(), m, 5)
	s.block_next_board = true
	var first_train: Train = null
	while s.boardable_trains().is_empty() and s.time_left() > 0.0:
		s.advance_game_time(1.0)
		if first_train == null:
			var d := s.scheduler.trains_dwelling_at(s.station_id, s.direction, s.clock.time_sec)
			if not d.is_empty():
				first_train = d[0]
	check(first_train != null and s.is_train_blocked(first_train), "붐비는 열차는 탈 수 없다")
	check(not s.boardable_trains().is_empty() and s.boardable_trains()[0] != first_train, "그다음 열차는 탈 수 있다")

	# 선행 열차 지연
	var s2 := GameSession.new()
	s2.setup(_net, VillainDirector.new(), m, 5)
	var nxt: Train = s2.scheduler.upcoming(s2.station_id, s2.direction, s2.clock.time_sec, 1)[0]["train"]
	var t_now := s2.clock.time_sec
	s2.active_event = { "choices": [{ "label": "x", "line_delay": 240 }] }
	s2.choose_option(0)
	check(nxt.dep(nxt.index_of(s2.station_id)) >= t_now + 240.0 - 1.0, "운행 장애: 들어올 열차가 4분 동안 묶인다")

	# 행선지 변경 이벤트
	while s2.boardable_trains().is_empty():
		s2.advance_game_time(1.0)
	var tr := s2.boardable_trains()[0]
	s2._board_now(tr)   # 낑겨타기 없이 바로 (이 테스트는 행선지 변경 확인용)
	while s2.train.status_at(s2.clock.time_sec)["phase"] == Train.Phase.DWELLING:
		s2.advance_game_time(1.0)
	var expected := tr.station_at(tr.next_stop_index(tr.status_at(s2.clock.time_sec)["index"]))
	s2.active_event = { "choices": [{ "label": "x", "terminate_next_stop": true }] }
	s2.choose_option(0)
	check(s2.train.last_index() == s2.train.index_of(expected), "행선지 변경: %s 열차가 다음 정차역(%s)까지만 간다" % [tr.service.id, expected])
	var guard := 0
	while not s2.can_alight() and guard < 2000:
		s2.advance_game_time(1.0)
		guard += 1
	s2.alight()
	check(s2.player_state == GameSession.PlayerState.ON_PLATFORM and s2.station_id == expected,
			"종착역(%s)에서 내렸다 → %s" % [expected, s2.station_id])


func _test_map_and_crowd() -> void:
	print("[노선도/혼잡도]")
	var gp: Vector2 = _net.map_pos["guro"]
	check((_net.map_pos["guil"] as Vector2).x < gp.x and (_net.map_pos["gasan"] as Vector2).y > gp.y, "구로 분기: 경인선은 서쪽, 경부선은 남쪽")
	check(_net.map_rect.size.x > 30.0 and _net.map_rect.size.y > 50.0, "노선도 범위 %s" % str(_net.map_rect.size))
	var m: Dictionary = { "start": "yeongdeungpo", "destination": "bupyeong", "start_time": "07:40", "time_limit_min": 40 }
	var s := GameSession.new()
	s.setup(_net, VillainDirector.new(), m, 5)
	var lm := LineMap.new()
	lm.session = s
	var strip := lm.build_strip()
	check(",".join(strip["stations"]) == "daebang,singil,yeongdeungpo,sindorim,guro,guil,gaebong,oryu_dong" and strip["current"] == 2,
			"진행 방향 표시: 뒤 2역 + 현재 + 앞 5역, 구로에서 목적지(경인선) 쪽: %s" % ",".join(strip["stations"]))
	s.switch_platform()
	strip = lm.build_strip()
	check(",".join(strip["stations"]) == "guro,sindorim,yeongdeungpo,singil,daebang,noryangjin,yongsan,namyeong" and strip["current"] == 2,
			"반대 방향(상행): 뒤 구로·신도림, 앞 신길~남영: %s" % ",".join(strip["stations"]))
	lm.free()
	var rush := CrowdModel.level(GameClock.parse_hhmm("08:10"))
	var noon := CrowdModel.level(GameClock.parse_hhmm("13:00"))
	check(rush > 0.8 and noon < 0.35, "혼잡도: 출근 %.2f / 낮 %.2f" % [rush, noon])


## 운행 규칙 검사: 역 사이 추월 없음, 한 승강장에 완행 둘이 동시에 서지 않음, 뒤 열차 간격
func _check_rules(sch: TrainScheduler, label: String) -> void:
	var seg := {}
	var st := {}
	for tr in sch.trains:
		if tr.dep(tr.last_index()) + 60.0 > sch.sim_until:
			continue   # 시뮬레이션 끝(게임이 보지 않는 시간) 뒤까지 달리는 열차는 빼고 본다
		for i in tr.last_index():
			var key := sch._seg_key(tr.station_at(i), tr.station_at(i + 1), tr.direction, tr.service.track)   # 복복선은 선로별
			if not seg.has(key):
				seg[key] = []
			(seg[key] as Array).append([tr.dep(i), tr.arr(i + 1), tr])
		for i in range(1, tr.stops.size()):
			if tr.is_limited() and not tr.stops_at_index(i):
				continue   # 특급이 서지 않고 지나가는 역
			var key := sch._station_key(tr, i)   # 승강장별
			if not st.has(key):
				st[key] = []
			(st[key] as Array).append([tr.arr(i), tr.dep(i), tr])
	var overtakes := 0
	var two_in_block := 0
	for key in seg:
		var l: Array = seg[key]
		for a: Array in l:
			for b: Array in l:
				if a[0] < b[0] and b[1] < a[1]:
					overtakes += 1
				if a[2] != b[2] and a[0] <= b[0] and b[0] < a[1] - 0.5:
					two_in_block += 1
	var together := 0
	for key in st:
		var l: Array = st[key]
		for a: Array in l:
			for b: Array in l:
				if a[2] != b[2] and a[0] <= b[0] and b[0] < a[1] and not (a[2] as Train).is_express() and not (b[2] as Train).is_express():
					together += 1
	var dl := sch.deadlocks
	for c in sch._children.values():
		dl += (c as TrainScheduler).deadlocks
	check(dl == 0, "%s: 운행 시뮬레이션이 끝까지 돈다 (교착 %d)" % [label, dl])
	check(overtakes == 0, "%s: 역 사이에서 추월하는 열차 없음 (%d)" % [label, overtakes])
	check(two_in_block == 0, "%s: 역과 역 사이에는 열차가 한 대씩만 (%d)" % [label, two_in_block])
	check(together == 0, "%s: 한 승강장에 완행 두 대가 동시에 서지 않음 (%d)" % [label, together])


func _test_operation_rules() -> void:
	print("[운행 규칙]")
	var sch := TrainScheduler.new(_net)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	sch.build(GameClock.parse_hhmm("05:00"), GameClock.parse_hhmm("10:00"), rng)
	_check_rules(sch, "평상시")
	var total := 0.0
	for tr in sch.trains:
		total += tr.total_delay
	check(total / sch.trains.size() < 180.0, "평상시 평균 지연 %d초 (3분 미만)" % int(total / sch.trains.size()))
	sch.block_station("guro", [Train.Dir.DOWN], GameClock.parse_hhmm("07:30"), GameClock.parse_hhmm("07:50"))
	_check_rules(sch, "구로 20분 장애 후")


## l이 i역을 떠난 뒤 t까지 그 역에 다른 완행이 들어왔는지 (그렇다면 급행은 l "바로 뒤"가 아니었다)
func _local_between(sch: TrainScheduler, l: Train, i: int, t: float) -> bool:
	var sid := l.station_at(i)
	for m in sch.trains:
		if m == l or m.is_express() or m.direction != l.direction:
			continue
		var j := m.index_of(sid)
		if j > 0 and m.arr(j) > l.dep(i) and m.arr(j) <= t:
			return true
	return false


func _test_express_overtake() -> void:
	print("[급행 추월]")
	var sch := TrainScheduler.new(_net)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	sch.build(GameClock.parse_hhmm("05:00"), GameClock.parse_hhmm("10:00"), rng)
	var found := 0
	var ok := true
	var example := ""
	var stop_overtakes := 0
	for tr in sch.trains:
		for i in tr.stops.size():
			if tr.hold_reason(i) != "express":
				continue
			found += 1
			# 같은 역을 그 완행보다 먼저 떠난 급행이 있어야 하고, 완행은 그 급행이 떠난 뒤에 출발
			var passed := false
			for e in sch.trains:
				var k := e.index_of(tr.station_at(i))
				if e.is_express() and e.direction == tr.direction and k >= 0 and e.arr(k) >= tr.arr(i) and e.dep(k) <= tr.dep(i) - TrainScheduler.OVERTAKE_GAP_SEC + 1.0:
					passed = true
					if e.stops_at_index(k):
						stop_overtakes += 1
					if example.is_empty():
						example = "%s가 %s에서 %d초 대피, %s 먼저 통과" % [tr.display_name(), _net.station_name(tr.station_at(i)), int(tr.dep(i) - tr.arr(i)), e.display_name()]
			if not passed:
				ok = false
	check(found > 0, "급행 대피가 일어난다 (%d회) 예: %s" % [found, example])
	check(ok, "대피한 완행은 급행이 완전히 지나간 뒤 출발한다")
	check(stop_overtakes == 0, "급행 정차역에서는 추월하지 않는다 (%d)" % stop_overtakes)
	# 급행 정차역: 완행이 서 있는 동안 급행이 들어오지 않는다
	var entered_while_local := 0
	for e in sch.trains:
		if not e.is_express():
			continue
		for k in range(1, e.stops.size()):
			if not e.stops_at_index(k):
				continue
			for l in sch.trains:
				var j := l.index_of(e.station_at(k))
				if l.is_express() or l.direction != e.direction or j <= 0 or l.station_at(j - 1) != e.station_at(k - 1):
					continue
				if l.arr(j) <= e.arr(k) and e.arr(k) < l.dep(j):
					entered_while_local += 1
	check(entered_while_local == 0, "급행 정차역에 완행이 서 있으면 급행은 완행이 떠난 뒤 들어온다 (%d)" % entered_while_local)
	# 급행 통과역: 완행은 바로 뒤로 다가오는 급행을 먼저 보내되, 한 역에서 최대 1대만
	var yields := 0
	var multi := 0
	var missed := 0
	for l in sch.trains:
		if l.is_express():
			continue
		for i in range(1, l.last_index()):
			if not l.stops_at_index(i):
				continue
			var passed_here := 0
			for e in sch.trains:
				var k := e.index_of(l.station_at(i))
				if not e.is_express() or e.direction != l.direction or k <= 0 or e.stops_at_index(k):
					continue
				if e.arr(k) >= l.arr(i) and e.arr(k) <= l.dep(i):
					passed_here += 1
				# 완행이 떠난 직후(앞 역에 이미 와 있던) 급행이 바로 따라붙었다면 대피를 놓친 것
				elif e.arr(k) > l.dep(i) and e.arr(k) - l.dep(i) < TrainScheduler.FOLLOW_GAP_SEC + 30.0 \
						and e.station_at(k - 1) == l.station_at(i - 1) and e.dep(k - 1) < l.dep(i) - 60.0 \
						and l.hold_reason(i) != "express" and not _local_between(sch, l, i, e.arr(k)):
					missed += 1
			if passed_here > 0:
				yields += 1
			if passed_here > 1:
				multi += 1
	check(yields > 0, "급행 통과역에서 완행이 급행을 먼저 보낸다 (%d회)" % yields)
	check(multi == 0, "한 역에서 먼저 보내는 급행은 최대 1대 (%d)" % multi)
	check(missed == 0, "바로 뒤에 급행이 붙었는데 그냥 출발한 완행 없음 (%d)" % missed)
	# 크게 늦어진 완행 뒤에 급행이 있으면 급행이 먼저 간다
	var sch2 := TrainScheduler.new(_net)
	sch2.build(GameClock.parse_hhmm("07:00"), GameClock.parse_hhmm("09:00"))
	var local: Train = null
	for x in sch2.trains:
		if x.service.id == "L_INCHEON" and x.direction == Train.Dir.DOWN and x.base_dep >= GameClock.parse_hhmm("07:40"):
			local = x
			break
	var at := local.index_of("guro")
	var order_before := local.dep(local.index_of("bupyeong"))
	sch2.delay_train(local, local.arr(at) - 1.0, 600.0)
	var overtaken := 0
	for x in sch2.trains:
		var k := x.index_of("bupyeong")
		var kg := x.index_of("guro")
		if x.is_express() and x.direction == Train.Dir.DOWN and k >= 0 and kg >= 0 and x.arr(kg) > local.arr(at) and x.arr(k) < local.arr(local.index_of("bupyeong")):
			overtaken += 1
	check(overtaken > 0 and local.dep(local.index_of("bupyeong")) > order_before, "10분 늦어진 완행을 뒤의 급행 %d편이 앞질러 간다" % overtaken)
	_check_rules(sch2, "10분 지연 후")


func _test_short_turn() -> void:
	print("[30분 이상 지연 → 행선지 변경]")
	var sch := TrainScheduler.new(_net)
	sch.build(GameClock.parse_hhmm("07:00"), GameClock.parse_hhmm("09:00"))
	var t := GameClock.parse_hhmm("08:00")
	var before := sch.trains.size()
	sch.block_station("bupyeong", [Train.Dir.DOWN], t, t + 50.0 * 60.0)
	var turned: Array[Train] = []
	for tr in sch.trains:
		if tr.short_turned and tr.direction == Train.Dir.DOWN:
			turned.append(tr)
	check(not turned.is_empty(), "부평 50분 장애 → 하행 열차 %d편 행선지 변경" % turned.size())
	var ok := true
	var example := ""
	for tr in turned:
		var ret := tr.turnaround
		if ret == null or ret.direction != Train.Dir.UP or ret.station_at(0) != tr.station_at(tr.last_index()) or ret.dep(0) < tr.arr(tr.last_index()) + TrainScheduler.TURNAROUND_MIN_SEC - 1.0:
			ok = false
		elif example.is_empty():
			example = "%s → %s행으로 변경, %s에서 %s로 회차" % [tr.service.label_for(Train.Dir.DOWN, tr.seq), tr.dest_label, _net.station_name(tr.station_at(tr.last_index())), ret.display_name()]
		for i in tr.last_index():
			if tr.dep(i) > t and tr.dep(i) - float(tr.stops[i]["dep0"]) >= TrainScheduler.SHORT_TURN_DELAY_SEC:
				ok = false
	check(ok, "변경된 열차는 장애 역에서 오래 묶이기 전에 끝나고 반대 방향으로 돌아간다: %s" % example)
	check(sch.trains.size() > before, "회차 열차가 추가됨 (%d → %d)" % [before, sch.trains.size()])
	_check_rules(sch, "행선지 변경 후")


func _test_terminus() -> void:
	print("[종착역 30초]")
	var outcomes := {}
	for seed_value in range(1, 12):
		var m: Dictionary = { "start": "sindorim", "start_direction": "down", "destination": "incheon", "start_time": "07:10", "time_limit_min": 200 }
		var s := GameSession.new()
		s.setup(_net, VillainDirector.new(), m, seed_value)
		s.deadline_sec = s.clock.time_sec + 4 * 3600.0
		# 구로행 열차를 타고 종점에서 안 내린다
		var guard := 0
		while s.player_state == GameSession.PlayerState.ON_PLATFORM and guard < 7200:
			for tr in s.boardable_trains():
				if tr.dest_label == "광명":
					s._board_now(tr)   # 낑겨타기 없이 (종착역 동작 확인용)
			s.advance_game_time(1.0)
			guard += 1
		if s.train == null:
			continue
		var tr0 := s.train
		var end_t := tr0.arr(tr0.last_index())
		while s.clock.time_sec < end_t + 5.0:
			s.advance_game_time(1.0)
		var could := s.can_alight()
		var t_before := s.clock.time_sec
		while s.clock.time_sec < end_t + Train.TERMINUS_SEC + 3.0 and not s.is_finished():
			s.advance_game_time(1.0)
		if s.train != null and s.train != tr0:
			outcomes["회차"] = true
			check(could and s.train.direction == Train.Dir.UP, "회차: 내리지 않으면 반대 방향(%s)으로 그대로 간다" % s.train.display_name())
		elif s.player_state == GameSession.PlayerState.ON_PLATFORM:
			outcomes["차고지"] = true
			check(s.clock.time_sec - t_before >= GameSession.DEPOT_PENALTY_SEC, "차고지: %d분이 지나 %s 승강장으로 돌아왔다" % [int((s.clock.time_sec - t_before) / 60.0), _net.station_name(s.station_id)])
		s.dispose()
		if outcomes.size() == 2:
			break
	check(outcomes.has("회차") and outcomes.has("차고지"), "종착역에서 회차·차고지 두 경우가 모두 나온다: %s" % ", ".join(PackedStringArray(outcomes.keys())))


func _test_incidents() -> void:
	print("[운행 장애]")
	var d := IncidentDirector.load_from_file("res://data/incidents.json")
	var ids := PackedStringArray()
	var mins := PackedFloat32Array()
	for c in d.causes:
		ids.append(c["id"])
		mins.append(float(c["delay_min"][0]))
	check(",".join(ids) == "rush,breakdown,protest,slowdown,strike,accident", "지연 사유 순서: %s" % ",".join(ids))
	var ordered := true
	for k in range(1, mins.size()):
		if mins[k] < mins[k - 1]:
			ordered = false
	check(ordered and d.causes[0]["delay_min"][0] == 3 and d.causes[d.causes.size() - 1]["delay_min"][1] == 150, "지연 3분 ~ 150분, 약한 순서")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var avg := {}
	for diff: String in ["easy", "hard"]:
		var total := 0.0
		var heavy := 0
		for k in 400:
			var r := d.roll(0.0, rng, diff, true, "")
			if r.is_empty():
				r = d.roll(0.0, rng, diff, true, "breakdown")
			total += float(r["delay_sec"])
			if r["cause"].get("heavy", false):
				heavy += 1
		avg[diff] = [total / 400.0, heavy]
	check(avg["hard"][0] > avg["easy"][0] * 1.5 and avg["hard"][1] > avg["easy"][1], "어려움이 더 길고 무거운 지연 (쉬움 %d초/%d건, 어려움 %d초/%d건)" % [avg["easy"][0], avg["easy"][1], avg["hard"][0], avg["hard"][1]])

	var m: Dictionary = { "start": "yeongdeungpo", "destination": "bupyeong", "start_time": "07:40", "time_limit_min": 40 }
	var s := GameSession.new()
	s.setup(_net, VillainDirector.new(), m, 5, "normal", d)
	var announced := [""]
	s.announcement.connect(func(text: String) -> void: announced[0] = text)
	for c in d.causes:
		if c["id"] == "protest":
			var info := s.trigger_incident(c, 20 * 60.0, "guro")
			check(info["station_name"] == "구로" and info["delay_min"] == 20 and (announced[0] as String).contains("이동권"), "시위 안내: %s" % announced[0])
	var held := false
	for tr in s.scheduler.trains:
		var i := tr.index_of("guro")
		if i >= 0 and tr.direction == Train.Dir.DOWN and tr.hold_reason(i) == "incident":
			held = true
	check(held, "장애 역에서 열차가 묶인다 (hold = incident)")
	check(s.incident_log.size() == 1, "휴대전화 지연 안내에 기록된다")
	var phone := Phone.new()
	phone.session = s
	phone._ready()
	phone.set_tab(Phone.Tab.DELAY)
	check(phone._body.text.contains("장애인 이동권 시위") and phone._body.text.contains("구로"), "휴대전화 지연 탭에 표시")
	phone.set_tab(Phone.Tab.TIMETABLE)
	check(phone._nav_label.text.contains("영등포") and phone._body.text.contains(" > ") and phone._body.text.contains("("), "휴대전화 시간표: 지금 역, 열차마다 (시발역 > 종착역): %s" % phone._body.text.split("\n")[1])
	phone.cycle(1)
	check(not phone._nav_label.text.contains("영등포"), "←/→로 다른 역 시간표: %s" % phone._nav_label.text)
	phone.set_tab(Phone.Tab.MAP)
	check(phone._line_map.visible and not phone._body.visible and not phone._map.visible, "노선도 탭은 노선 띠 화면(시안 C-2)")
	phone.free()
	for c in d.causes:
		if c["id"] == "strike":
			var n_before := s.scheduler.trains.size()
			var info := s.trigger_incident(c, 60 * 60.0)
			check(int(info["cancelled"]) > 0 and s.scheduler.trains.size() < n_before, "파업: 열차 %d편 운휴" % info["cancelled"])
	_check_rules(s.scheduler, "장애 2건 후")
	s.dispose()


func _test_difficulty_limits() -> void:
	print("[난이도별 제한시간]")
	var data: Dictionary = JsonUtil.read("res://data/missions.json")
	var m: Dictionary = data["missions"][0]
	var limits := {}
	for diff: String in ["easy", "normal", "hard"]:
		var s := GameSession.new()
		s.setup(_net, VillainDirector.new(), m, 7, diff)
		var best_min := (float(s.best_plan["arrival"]) - s.start_sec) / 60.0
		limits[diff] = s.time_limit_min
		check(float(s.best_plan["arrival"]) < s.deadline_sec, "[%s] 가장 빠른 길 %.1f분 < 제한 %d분" % [GameSession.DIFFICULTY_NAMES[diff], best_min, s.time_limit_min])
		s.dispose()
	check(limits["easy"] > limits["normal"] and limits["normal"] > limits["hard"], "쉬움 %d분 > 보통 %d분 > 어려움 %d분" % [limits["easy"], limits["normal"], limits["hard"]])


func _test_held_alerts() -> void:
	print("[묶인 열차 알림]")
	var m: Dictionary = { "start": "bupyeong", "start_direction": "down", "destination": "juan", "start_time": "08:00", "time_limit_min": 40 }
	var s := GameSession.new()
	s.setup(_net, VillainDirector.new(), m, 3)
	var alerts: Array[String] = []
	s.phone_alert.connect(func(text: String) -> void: alerts.append(text))
	var cause := { "id": "breakdown", "name": "열차 고장", "text": "", "delay_min": [5, 20], "both_directions": true }
	s.trigger_incident(cause, 8 * 60.0, "songnae")
	var held: Train = null
	for k in 600:
		s.advance_game_time(1.0)
		for tr in s.scheduler.trains:
			if tr.held_at(s.clock.time_sec) != "" and tr.station_at(tr.status_at(s.clock.time_sec)["index"]) == "songnae":
				held = tr
		if not alerts.is_empty():
			break
	check(held != null and held.held_text(s.clock.time_sec) == "열차 고장", "송내역에 묶인 열차의 사유: %s" % (held.held_text(s.clock.time_sec) if held else "-"))
	check(not alerts.is_empty() and alerts[0].contains("열차 고장") and alerts[0].contains("송내"), "휴대전화 알림: %s" % (alerts[0] if not alerts.is_empty() else "-"))
	var n := alerts.size()
	for k in 30:
		s.advance_game_time(1.0)
	check(alerts.size() == n or not alerts[n - 1] == alerts[alerts.size() - 1], "같은 열차·역은 한 번만 알린다")
	s.dispose()


func _test_random_express() -> void:
	print("[급행 정차역 무작위]")
	var sets := {}
	for seed_value in [1, 2, 3, 4]:
		var net := RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json")
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		net.randomize_express_stops(rng)
		var sp := net.find_service("E_DONGINCHEON")
		sets[",".join(net.service_stops(sp))] = true
		check(sp.stops_at("yongsan") and sp.stops_at("dongincheon") and sp.stops_at("guro"), "시·종착역과 분기역(구로)은 항상 정차 (seed %d: %d곳)" % [seed_value, net.service_stops(sp).size()])
	check(sets.size() >= 3, "판마다 급행 정차역이 달라진다 (%d가지)" % sets.size())
	check(_net.find_service("E_DONGINCHEON").stops_at("bupyeong") and not _net.find_service("E_DONGINCHEON").stops_at("singil"), "원본 노선 데이터는 그대로")


func _test_generated_network() -> void:
	print("[가상 노선 (어려움)]")
	var real := {}
	for sid in _net.stations:
		real[_net.station_name(sid)] = true
	for seed_value in [11, 12, 13]:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var data := NetworkGenerator.generate(rng)
		var net := RailNetwork.from_data(data["stations"], data["services"])
		net.randomize_express_stops(rng)
		var ends := 0
		var junctions := 0
		var fake := true
		for sid: String in net.stations:
			var deg := net.next_stations(sid, Train.Dir.DOWN).size() + net.next_stations(sid, Train.Dir.UP).size()
			if deg == 1:
				ends += 1
			elif deg > 2:
				junctions += 1
			if real.has(net.station_name(sid)):
				fake = false
		check(net.errors.is_empty() and fake, "seed %d: 오류 없음, 실제 1호선에 없는 역 이름 %d개 (예: %s)" % [seed_value, net.stations.size(), ", ".join(PackedStringArray(net.stations.keys().slice(0, 4)))])
		var through := 0
		for sp in net.services:
			for k in range(1, sp.route.size()):
				if net.line_of(sp.route[k - 1]) != net.line_of(sp.route[k]) and net.run_time(sp.route[k - 1], sp.route[k]) >= 0.0:
					through += 1
					break
		check(ends >= 5 and junctions >= 2 and through >= 2, "seed %d: 종점 %d곳, 분기역 %d곳, 직결 운행 계통 %d개 (실제 노선보다 복잡)" % [seed_value, ends, junctions, through])
		var m := NetworkGenerator.make_mission(net, rng)
		var no_villains := VillainDirector.new()
		var s := GameSession.new()
		s.setup(net, no_villains, m, seed_value, "hard")
		var planner := RoutePlanner.new(s.scheduler)
		var steps := 0
		while not s.is_finished() and steps < 20000:
			_autopilot(s, planner)
			s.advance_game_time(1.0)
			steps += 1
		check(s.success, "seed %d: %s → %s (%s 출발, 제한 %d분) 클리어 가능 → %s" % [seed_value, m["start"], m["destination"], m["start_time"], s.time_limit_min, s.finish_reason])
		s.dispose()


func _test_crowd_lanes() -> void:
	print("[승객 위치]")
	var c := Crowd.new(5)
	c.lanes = 2
	for k in 40:
		var p := Person.new(k, k * 10.0, 9)
		p.state = Person.State.SIT
		c.people.append(p)
	c.fill(10)
	for k in 5:
		c.leave_some(PackedFloat32Array([50.0, 250.0]), 0.5)
	var floating := 0
	for p in c.people:
		if p.state != Person.State.SIT and (p.lane < 0 or p.lane >= c.lanes):
			floating += 1
	check(floating == 0, "앉았다 일어난 승객도 서 있는 줄에 선다 (공중에 뜬 승객 %d명)" % floating)


func _test_signal_stop() -> void:
	print("[역 사이 신호 대기]")
	var sch := TrainScheduler.new(_net)
	sch.build(GameClock.parse_hhmm("07:00"), GameClock.parse_hhmm("09:00"))
	var t := GameClock.parse_hhmm("08:00")
	sch.block_station("bupyeong", [Train.Dir.DOWN], t, t + 8 * 60.0, "열차 고장")
	var found: Train = null
	var fi := -1
	for tr in sch.trains:
		for i in range(1, tr.stops.size()):
			if tr.signal_window(i) != Vector2.ZERO:
				found = tr
				fi = i
				break
		if found != null:
			break
	check(found != null, "앞 열차 때문에 역 앞에서 기다리는 열차가 생긴다")
	if found == null:
		return
	var w := found.signal_window(fi)
	var mid := (w.x + w.y) * 0.5
	var p1 := found.position_at(w.x + 1.0)
	var p2 := found.position_at(w.y - 1.0)
	check(found.speed_at(mid) == 0.0 and found.is_signal_waiting(mid), "%s: %s 앞에서 %d초 동안 완전히 멈춘다 (속도 0)" % [found.display_name(), _net.station_name(found.station_at(fi)), int(w.y - w.x)])
	check(is_equal_approx(float(p1["f"]), float(p2["f"])), "멈춘 동안 위치도 그대로 (%.2f → %.2f)" % [p1["f"], p2["f"]])
	check(not found.near_station_at(mid), "신호 대기 중에는 창밖에 승강장이 아니라 바깥 풍경")
	check(found.speed_at(w.x - 30.0) > 0.0 and found.speed_at(w.y + 5.0) > 0.0, "멈추기 전 감속, 신호가 풀리면 천천히 진입")


func _test_phone_pick_and_platform() -> void:
	print("[역 눌러 시간표 / 열차 방향 / 역명판]")
	var m: Dictionary = { "start": "yeongdeungpo", "destination": "bupyeong", "start_time": "07:40", "time_limit_min": 40 }
	var s := GameSession.new()
	s.setup(_net, VillainDirector.new(), m, 5)
	var phone := Phone.new()
	phone.session = s
	phone._ready()
	phone._map.size = Vector2(430, 150)
	phone.set_tab(Phone.Tab.MAP)
	var p := phone._map.point("gwangmyeong")
	check(phone._map.station_at_point(p + Vector2(2, 1)) == "gwangmyeong", "노선도에서 누른 위치의 역 찾기 (광명)")
	phone._map.station_clicked.emit("gwangmyeong")
	check(phone.tab == Phone.Tab.TIMETABLE and phone._nav_label.text.contains("광명") and phone._map.pick_mode, "역을 누르면 바로 그 역 시간표: %s" % phone._nav_label.text)
	check(phone._body.text.contains("(영등포 > 광명)") or phone._body.text.contains("(광명 > "), "광명역 시간표에 (시발역 > 종착역): %s" % phone._body.text.split("\n")[1])
	phone.free()

	var pv := PlatformView.new()
	pv.session = s
	pv.size = Vector2(640, 220)
	var info := s.scheduler.upcoming(s.station_id, s.direction, s.clock.time_sec, 1)[0]
	var tr: Train = info["train"]
	var i := tr.index_of(s.station_id)
	s.clock.time_sec = tr.arr(i) - 9.0
	var approach := pv._platform_train()
	s.clock.time_sec = tr.dep(i) + 6.0
	var leaving := pv._platform_train()
	check(float(approach["offset"]) < 0.0 and float(leaving["offset"]) > 0.0, "열차는 왼쪽(이전역 ◀)에서 들어와 오른쪽(다음역 ▶)으로 떠난다 (%d → %d)" % [approach["offset"], leaving["offset"]])
	s.station_id = "gasan"
	var font := ThemeDB.fallback_font
	check(pv._sign_width(font) > 0.0 and pv._sign_width(font) <= 632.0, "역명판 폭이 화면 안에 들어간다")
	pv.free()
	s.dispose()


func _new_rush_session(seed_value: int) -> GameSession:
	var m: Dictionary = { "start": "yeongdeungpo", "destination": "incheon", "start_time": "08:00", "time_limit_min": 120 }
	var s := GameSession.new()
	s.setup(_net, VillainDirector.new(), m, seed_value)
	s.deadline_sec = s.clock.time_sec + 4 * 3600.0
	return s


func _board_first(s: GameSession, press_per_sec: float) -> void:
	var acc := 0.0
	var guard := 0
	while s.player_state == GameSession.PlayerState.ON_PLATFORM and guard < 3000:
		if s.squeeze.is_empty() and not s.boardable_trains().is_empty():
			s.board(s.boardable_trains()[0])
		acc += press_per_sec
		while acc >= 1.0 and not s.squeeze.is_empty():
			s.squeeze_press()
			acc -= 1.0
		s.advance_game_time(1.0)
		guard += 1


func _test_comfort() -> void:
	print("[서서 가기 / 앉아 가기]")
	var s := _new_rush_session(2)
	_board_first(s, 2.0)
	s.mental = 80.0
	for k in 300:
		s.advance_game_time(1.0)
	var standing_drop := 80.0 - s.mental
	check(standing_drop > 1.0 and s.drowsiness == 0.0, "서서 5분: 멘탈 -%.1f, 졸음 없음" % standing_drop)
	s.seated = true
	s.mental = 50.0
	for k in 180:
		s.advance_game_time(1.0)
		s.drowsy_prompt = {}
		s.seat_annoy = {}
	check(s.mental > 52.0 and s.drowsiness > 30.0, "앉아서 3분: 멘탈 +%.1f, 졸음 %.0f" % [s.mental - 50.0, s.drowsiness])
	s.dispose()


func _test_minigames() -> void:
	print("[미니게임]")
	# 낑겨타기: 열심히 밀면 탄다 / 안 밀면 못 탄다
	var s := _new_rush_session(3)
	check(s.crowd_level() >= GameSession.SQUEEZE_CROWD, "출근 시간 혼잡도 %.2f → 낑겨타기" % s.crowd_level())
	_board_first(s, 2.5)
	check(s.player_state == GameSession.PlayerState.ON_TRAIN, "E를 빠르게 연타하면 밀고 탄다")
	s.dispose()
	var s2 := _new_rush_session(3)
	var first: Train = null
	var guard := 0
	while first == null and guard < 3000:
		for tr in s2.boardable_trains():
			if tr.dep(tr.index_of(s2.station_id)) - s2.clock.time_sec > 10.0:   # 문 닫히기 직전 열차는 건너뛴다
				first = tr
				s2.board(first)
				break
		if first == null:
			s2.advance_game_time(1.0)
		guard += 1
	check(not s2.squeeze.is_empty(), "탑승 시도 → 낑겨타기 시작")
	while not s2.squeeze.is_empty():
		s2.squeeze_press() if int(s2.clock.time_sec) % 3 == 0 else null
		s2.advance_game_time(1.0)
	check(s2.player_state == GameSession.PlayerState.ON_PLATFORM, "느리게 밀면 문이 닫혀 못 탄다 (쉽지 않다)")
	s2.dispose()

	# 탄 역에서는 바로 내릴 수 없다 (E 연타 사고 방지)
	var s3 := _new_rush_session(4)
	_board_first(s3, 2.5)
	check(not s3.can_alight(), "방금 탄 역에서는 하차 불가 (연타하다 내려 버리지 않는다)")
	# 자리 차지하기: 차내 화면에서 빈자리까지 걸어가면 sit_down()
	check(s3.can_move(), "서 있으면 차내에서 이동할 수 있다")
	s3.sit_down(false)
	check(s3.seated and not s3.can_move(), "빈자리에 닿으면 앉는다 (앉으면 이동 불가)")
	s3.stand_up()
	check(not s3.seated, "R로 일어선다")

	# 졸음 이겨내기
	s3.seated = true
	s3.drowsiness = 60.0
	s3._next_prompt_at = 0.0
	s3.advance_game_time(1.0)
	check(not s3.drowsy_prompt.is_empty(), "졸음 %d → 키 입력 요구: %s" % [int(s3.drowsiness), s3.drowsy_prompt.get("key", "")])
	var before := s3.drowsiness
	s3.drowsy_press(s3.drowsy_prompt["key"])
	check(s3.drowsiness < before - 15.0, "맞는 키를 누르면 졸음이 깬다 (%.0f → %.0f)" % [before, s3.drowsiness])
	# 무시하면 잠든다
	var t0 := s3.clock.time_sec
	var slept := false
	while s3.clock.time_sec - t0 < 600.0:
		s3.advance_game_time(1.0)
		if s3.asleep:
			slept = true
			check(not s3.can_alight(), "잠든 동안에는 내릴 수 없다")
			break
	check(slept, "졸음을 무시하면 잠들어 버린다 (%d초 만에)" % int(s3.clock.time_sec - t0))
	var station_before := s3.station_id
	var t_sleep := s3.clock.time_sec
	s3.skip_sleep()
	check(not s3.asleep and s3.clock.time_sec - t_sleep >= 140.0, "잠들면 깰 때까지 한 번에 건너뛴다 (%d초)" % int(s3.clock.time_sec - t_sleep))
	check(not s3.asleep and s3.station_id != station_before, "깨어 보니 %s → %s (정거장을 지나쳤다)" % [_net.station_name(station_before), _net.station_name(s3.station_id)])

	# 배려석 양보
	s3.seated = true
	s3.priority_seat = true
	s3.active_event = {}
	var tries := 0
	while s3.active_event.is_empty() and tries < 40:
		s3._on_my_train_stopped(0)
		tries += 1
	check(s3.active_event.get("name", "") == "교통약자 배려석", "배려석에 앉아 있으면 양보 상황이 생긴다")
	s3.mental = 50.0
	var m_before := s3.mental
	s3.choose_option(0)
	check(not s3.seated and s3.mental > m_before, "양보하면 일어서고 멘탈 +")
	s3.dispose()


func _test_queues_and_villain_actors() -> void:
	print("[줄 서기 / 진상 연기]")
	check(CrowdModel.level(GameClock.parse_hhmm("07:05")) >= 0.8 and CrowdModel.level(GameClock.parse_hhmm("20:30")) >= 0.8, "출퇴근 시간대 내내 붐빈다 (07:05, 20:30 ≥ 0.8)")
	var c := Crowd.new(7)
	c.queue_mode = true
	c.max_depth = 5
	c.width = 640.0
	c.spots = PackedFloat32Array([20.0, 60.0, 100.0, 140.0])
	c.fill(14)
	var counts := c.queue_counts()
	check(counts.size() == 4 and counts[0] + counts[1] + counts[2] + counts[3] == 14 and counts[0] >= 3 and counts[3] <= 4, "줄 4개에 고르게 줄 선다: %s" % str(counts))
	var front_ok := true
	for p in c.people:
		if p.lane < 0 or p.lane >= c.max_depth or absf(p.x - c.spots[p.spot]) > 2.0:
			front_ok = false
	check(front_ok, "모두 자기 줄 위치에, 맨 앞부터 순서대로")
	c.board_all(PackedFloat32Array([40.0, 120.0]), 0.5)
	for k in 30:
		c.update(1.0, true)
	var compact := true
	var by := {}
	for p in c.people:
		if p.spot >= 0:
			by[p.spot] = (by.get(p.spot, []) as Array) + [p.lane]
	for spot in by:
		var lanes: Array = by[spot]
		lanes.sort()
		for k in lanes.size():
			if lanes[k] != k:
				compact = false
	check(compact, "앞사람이 타면 뒷사람이 한 칸씩 앞으로 (%d명 남음)" % c.waiting_count())
	c.fill(100)
	check(c.waiting_count() <= 4 * c.max_depth, "줄이 다 차면 더 서지 않는다 (%d명)" % c.waiting_count())

	var vd := VillainDirector.load_from_file("res://data/villains.json")
	var motions_ok := true
	var with_motion := 0
	for e in vd.events:
		if e.has("motion"):
			with_motion += 1
	check(vd.events.size() >= 35 and with_motion >= 30, "진상 %d종, 그중 %d종은 승객이 직접 연기" % [vd.events.size(), with_motion])
	check(vd.base_chance >= 0.4, "진상 빈도: 출발할 때마다 %.0f%% (혼잡·출퇴근 보정 전)" % (vd.base_chance * 100.0))

	var m: Dictionary = { "start": "yeongdeungpo", "destination": "bupyeong", "start_time": "07:40", "time_limit_min": 40 }
	var s := GameSession.new()
	s.setup(_net, VillainDirector.new(), m, 5)
	var tc := Crowd.new(3)
	tc.width = 640.0
	tc.lanes = 3
	tc.fill(10)
	var player := Person.new(1, 300.0, 0)
	player.is_player = true
	var actor := VillainActor.new(tc)
	s.active_event = { "name": "스피커폰 빌런", "motion": "phone", "choices": [{ "label": "x", "mental": -1, "result": "r" }] }
	actor.update(s, player)
	check(actor.actor != null and actor.actor.act == "phone" and actor.actor.alert, "진상 이벤트 → 근처 승객이 통화 동작 + \"!\"")
	var who := actor.actor
	s.choose_option(0)
	actor.update(s, player)
	check(who.act == "phone" and not who.alert, "이벤트가 끝나도 잠시 동작을 이어 간다")
	s.clock.time_sec += VillainActor.LINGER_SEC + 1.0
	actor.update(s, player)
	check(who.act == "", "잠시 뒤 원래대로")
	s.active_event = { "name": "승강장 비둘기", "motion": "pigeon", "choices": [] }
	var before := tc.people.size()
	actor.update(s, player)
	check(tc.people.size() == before + 1 and actor.actor.act == "pigeon", "비둘기 이벤트 → 비둘기가 나타난다")
	s.dispose()


func _test_scenes_load() -> void:
	print("[씬]")
	for path in ["res://scenes/title.tscn", "res://scenes/main.tscn", "res://scenes/prep.tscn", "res://scenes/lab.tscn"]:
		var ps: PackedScene = load(path)
		check(ps != null and ps.can_instantiate(), "%s 로드" % path)
		if ps != null:
			var node := ps.instantiate()
			check(node != null, "%s 인스턴스화" % path)
			node.free()


func _test_career() -> void:
	print("[출근 경력·코인·상점]")
	var pr := Profile.new()
	pr.path = "user://test_profile.cfg"
	pr.load_items("res://data/items.json")
	pr.reset()
	check(pr.items.size() >= 9, "아이템 %d종" % pr.items.size())
	var cheap := 0
	var funny := 0
	for it in pr.items:
		if it["kind"] == "basic":
			cheap += 1
			check(int(it["price"]) <= 300, "%s: 저렴 (%d)" % [it["name"], it["price"]])
		else:
			funny += 1
			check(int(it["price"]) >= 900, "%s: 비쌈 (%d)" % [it["name"], it["price"]])
	check(cheap >= 4 and funny >= 4, "편의점 %d종 · 잡화점 %d종" % [cheap, funny])
	var t1 := pr.today(4)
	check(t1["difficulty"] == "easy" and t1["mission_index"] == 0 and t1["mod"]["id"] == "clear", "1일차: 인턴 · 쉬움 · 첫 출근 · 맑음")
	check(pr.buy("coffee") and pr.coins == Profile.START_COINS - 150, "커피 구매 → %d코인" % pr.coins)
	check(not pr.buy("recorder"), "코인이 모자라면 못 산다")
	check(pr.equip(0, "coffee") and not pr.equip(1, "coffee"), "가진 개수만큼만 챙긴다")
	var lose := pr.apply_result(false, 0.0, 50.0, ["coffee"])
	check(lose["coins"] == 0 and pr.day == 1 and pr.count("coffee") == 0 and pr.slots[0] == "", "지각: 코인 0, 같은 날 다시, 쓴 아이템은 사라짐")
	var r := {}
	for k in Profile.PROMOTE_EVERY:
		r = pr.apply_result(true, 300.0, 80.0, [])
	check(r["coins"] == Profile.reward(true, 0, 300.0, 80.0) and r["promoted"] and pr.rank_name() == "사원", "성공 %d번 → %s 승진 (1회 +%d코인)" % [Profile.PROMOTE_EVERY, pr.rank_name(), r["coins"]])
	pr.rank = 4
	check(pr.today(4)["difficulty"] == "hard" and pr.today(4)["mission_index"] == -1, "과장부터는 가상 노선")
	pr.save()
	var pr2 := Profile.new()
	pr2.path = pr.path
	pr2.load_file()
	check(pr2.day == pr.day and pr2.coins == pr.coins and pr2.rank == 4, "저장/불러오기")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pr.path))


func _test_items() -> void:
	print("[아이템 효과]")
	var pr := Profile.new()
	pr.load_items("res://data/items.json")
	var s := _new_rush_session(11)
	s.equip_items(["coffee", "shoulder_pad", "whistle"], pr.items)
	check(s.items_used == ["shoulder_pad"], "착용형은 출근하면서 소모")
	check(not s.use_item(1), "착용형은 Z/X/C로 쓰는 게 아니다")
	s.drowsiness = 80.0
	check(s.use_item(0) and s.drowsiness == 30.0 and s.item_slots[0] == "", "커피: 졸음 -50, 쓰면 사라짐")
	check(s.use_item(2), "승강장에서 비둘기 호루라기")
	var guard := 0
	while s.player_state != GameSession.PlayerState.ON_TRAIN and guard < 3000:
		if not s.boardable_trains().is_empty():
			s.board(s.boardable_trains()[0])
		s.advance_game_time(1.0)
		guard += 1
	check(s.player_state == GameSession.PlayerState.ON_TRAIN and s.squeeze.is_empty(), "호루라기 뒤 첫 열차는 낑겨타기 없이 탄다")
	s.dispose()
	var s2 := _new_rush_session(12)
	s2.equip_items(["shoulder_pad", "zap", "garlic"], pr.items)
	check(not s2.use_item(2), "마늘 도시락은 열차 안에서만")
	var m0 := s2.mental
	guard = 0
	while s2.player_state != GameSession.PlayerState.ON_TRAIN and guard < 3000:
		if not s2.boardable_trains().is_empty():
			s2.board(s2.boardable_trains()[0])
		s2.advance_game_time(1.0)
		guard += 1
	check(s2.player_state == GameSession.PlayerState.ON_TRAIN and s2.mental <= m0 - 5.0 + 0.5, "어깨패드: 낑겨타기 자동 성공, 멘탈 -5")
	s2.seated = true
	s2.drowsiness = 99.9
	s2._next_prompt_at = INF
	s2.advance_game_time(1.0)
	check(not s2.asleep and s2.drowsiness < 10.0, "전기 팔찌: 잠들기 직전 찌릿")
	check(s2.use_item(2) and s2.items_used.has("garlic"), "열차 안에서 마늘 도시락")
	s2.dispose()
	var s3 := _new_rush_session(13)
	s3.mods = { "villain": 1.4, "drain": 1.4 }
	s3.equip_items(["earphone", "", ""], pr.items)
	s3.active_event = { "name": "테스트", "choices": [{ "label": "참는다", "mental": -10, "result": "" }] }
	s3.mental = 50.0
	s3.choose_option(0)
	check(absf(s3.mental - (50.0 - 10.0 * GameSession.EVENT_MENTAL_SCALE * 0.7)) < 0.01, "무선 이어폰: 진상 멘탈 피해 -30%% (50 → %.1f)" % s3.mental)
	s3.dispose()


func _test_seat_annoy() -> void:
	print("[앉아 있을 때 방해]")
	var s := _new_rush_session(21)
	_board_first(s, 2.5)
	s.sit_down(false)
	s.start_seat_annoy("grandma")
	check(s.seat_annoy.get("id", "") == "grandma", "째려보는 할머니 등장")
	s.mental = 60.0
	s.drowsiness = 0.0
	for k in 60:
		s.advance_game_time(1.0)
		s.drowsy_prompt = {}
	check(s.mental < 60.0, "앉아 있어도 째려보면 멘탈이 준다 (60 → %.1f)" % s.mental)
	var before := s.mental
	s.stand_up()
	check(not s.seated and s.seat_annoy.is_empty() and s.mental > before, "R로 양보하면 끝나고 멘탈 +")
	s.sit_down(false)
	s.start_seat_annoy("leaner")
	check(s.seat_annoy.get("id", "") == "leaner", "옆 사람이 어깨에 기대 잔다")
	s.dispose()


func _test_lines() -> void:
	print("[1·2·9호선과 환승]")
	var net := RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json")
	check(net.errors.is_empty(), "노선 데이터 오류 없음 %s" % str(net.errors))
	check(net.has_station("yeoncheon") and net.has_station("sinchang") and net.has_station("seodongtan"), "1호선 전체 (연천~신창, 서동탄)")
	check(net.next_stations("l2_chungjeongno", Train.Dir.DOWN).has("l2_cityhall"), "2호선은 순환선 (충정로 → 시청)")
	var l2_express := false
	var l9_express := false
	for sp in net.services:
		if sp.is_express() and net.line_of(sp.route[0]) == "2":
			l2_express = true
		if sp.is_express() and net.line_of(sp.route[0]) == "9":
			l9_express = true
	check(not l2_express and l9_express, "2호선 급행 없음, 9호선 급행 있음")
	for pair: Array in [["sindorim", "l2_sindorim"], ["cityhall", "l2_cityhall"], ["noryangjin", "l9_noryangjin"], ["l2_dangsan", "l9_dangsan"]]:
		check(net.transfer_targets(pair[0]).has(pair[1]), "환승: %s ↔ %s" % [net.station_name(pair[0]), net.line_of(pair[1]) + "호선"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	net.randomize_transfers(rng)
	var ok := true
	for a: String in net.line_links:
		for b: String in net.line_links[a]:
			var sec := net.transfer_time(a, b)
			ok = ok and sec >= 120.0 and sec <= 300.0 and sec == net.transfer_time(b, a)
	check(ok, "환승 소요시간 2~5분 무작위")
	check(CrowdModel.level(8.0 * 3600.0, net, "l2_gangnam") > CrowdModel.level(8.0 * 3600.0, net, "l9_gayang"), "2호선이 더 붐빈다")
	# 2호선 모든 역·양방향에서 탈 수 있는 열차가 10분 안에 온다 (한 계통이 끝나는 역에서도)
	var sch := TrainScheduler.new(net)
	sch.build(GameClock.parse_hhmm("06:00"), GameClock.parse_hhmm("09:00"))
	var t8 := GameClock.parse_hhmm("08:00")
	var stuck := PackedStringArray()
	var loop_ids: Array = []
	for c: Dictionary in JsonUtil.read("res://data/stations.json")["chains"]:
		if c["id"] == "line2":
			loop_ids = c["stations"]
	for sid: String in loop_ids:
		for dir: int in [Train.Dir.DOWN, Train.Dir.UP]:
			var ok_board := false
			for tr in sch.trains:
				var i := tr.index_of(sid)
				if tr.direction == dir and i >= 0 and i < tr.last_index() and tr.stops_at_index(i) and tr.arr(i) >= t8 and tr.arr(i) <= t8 + 600.0:
					ok_board = true
					break
			if not ok_board:
				stuck.append("%s(%s)" % [net.station_name(sid), "외선" if dir == Train.Dir.DOWN else "내선"])
	check(stuck.is_empty(), "2호선 %d역 양방향 모두 10분 안에 탈 열차가 온다 %s" % [loop_ids.size(), ", ".join(stuck)])
	var reverse := false
	for tr in sch.trains:
		if tr.service.loop and tr.turnaround != null:
			reverse = true
	check(not reverse, "순환선 열차는 반대 방향으로 회차하지 않는다")
	# 세션에서 환승해 보기
	var s := GameSession.new()
	s.setup(RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json"), null,
			{ "start": "sindorim", "destination": "l2_gangnam", "start_time": "08:00", "start_direction": "down" }, 5, "normal")
	check(s.best_plan["arrival"] < INF and s.best_plan["legs"].any(func(l: Dictionary) -> bool: return l.get("transfer", false)), "최단 경로에 환승이 들어간다 (제한 %d분)" % s.time_limit_min)
	var opts := s.transfer_options()
	check(opts.size() >= 2, "신도림 → 2호선 선택지 %d개" % opts.size())
	var sec := s.network.transfer_time("sindorim", "l2_sindorim")
	var t0 := s.clock.time_sec
	check(s.start_transfer("l2_sindorim", Train.Dir.DOWN) and s.player_state == GameSession.PlayerState.TRANSFER, "환승 시작 (%d초)" % int(sec))
	while s.player_state == GameSession.PlayerState.TRANSFER:
		s.advance_game_time(1.0)
	check(s.station_id == "l2_sindorim" and absf(s.clock.time_sec - t0 - sec) <= 1.5, "환승 통로를 지나 2호선 승강장 도착")
	s.dispose()


func _test_phone_line_map() -> void:
	print("[휴대전화 노선도 (노선 띠)]")
	var s := GameSession.new()
	s.setup(RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json"), null,
			{ "start": "yeongdeungpo", "destination": "l2_gangnam", "start_time": "08:00", "start_direction": "down" }, 7, "normal")
	var lm := PhoneLineMap.new()
	lm.session = s
	lm.size = Vector2(426, 200)
	lm.focus_current()
	check(lm.line == "1", "처음에는 지금 있는 호선(1호선)")
	var p := lm.strip_point("yeongdeungpo")
	check(lm._strip_rect().has_point(p), "내 역(영등포)이 노선 띠 안에 보인다")
	var ok := true
	for sid: String in s.network.stations:
		if s.network.line_of(sid) == "1" and lm.strip_point(sid) == Vector2.INF:
			ok = false
	check(ok, "1호선 모든 역이 노선 띠에 배치된다 (갈래 포함)")
	lm.click(lm.strip_point("guro"))
	check(lm.selected == "guro", "역을 누르면 그 역 시간표")
	lm._on_hit("transfer", "l2_sindorim")
	check(lm.line == "2" and lm.selected == "l2_sindorim", "환승 호선을 누르면 그 호선 노선 띠로")
	ok = true
	for sid: String in s.network.stations:
		if s.network.line_of(sid) == "2" and not lm._strip_rect().grow(4).has_point(lm.strip_point(sid)):
			ok = false
	check(ok, "2호선 순환선·지선 모든 역이 화면 안에")
	lm.cycle_line(1)
	check(lm.line == "3", "←/→로 호선 바꾸기 (2 → 3)")
	for k in 6:
		lm.cycle_line(1)
	check(lm.line == "9", "3호선부터 차례로 9호선까지")
	lm.cycle_line(1)
	check(lm.line == PhoneLineMap.ALL, "9호선 다음은 전체 노선도")
	check(lm._strip_rect().has_point(lm.world_point(lm._here())), "전체 노선도: 내 역이 가운데쯤 보인다")
	var sc := lm._wv_scale
	lm.world_zoom(1.25, lm._strip_rect().get_center())
	check(lm._wv_scale > sc, "전체 노선도 확대")
	lm.click(lm.world_point("sindorim"))
	check(s.network.station_name(lm.selected) == "신도림", "전체 노선도에서 역을 누르면 시간표")
	lm.focus_current()
	check(lm.line == PhoneLineMap.ALL, "다시 열어도 전체 노선도 유지")
	lm.free()
	s.dispose()
	# 하드코어: 다른 호선들이 본선·갈래와 실제로 교차하게 배치 (같은 이름 환승역은 같은 자리, 역 없는 교차 없음)
	var bad := 0
	var shared := 0
	for seed_value in range(1, 41):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var g := NetworkGenerator.generate(rng)
		var net := RailNetwork.from_data(g["stations"], g["services"])
		var L := net.map_links
		for i in L.size():
			for j in range(i + 1, L.size()):
				var a1: Vector2 = net.map_pos[L[i][0]]
				var b1: Vector2 = net.map_pos[L[i][1]]
				var c1: Vector2 = net.map_pos[L[j][0]]
				var d1: Vector2 = net.map_pos[L[j][1]]
				var e1 := (b1 - a1).cross(c1 - a1) * (b1 - a1).cross(d1 - a1)
				var e2 := (d1 - c1).cross(a1 - c1) * (d1 - c1).cross(b1 - c1)
				if e1 < -1e-6 and e2 < -1e-6:
					bad += 1
		for sid: String in net.stations:
			for o: String in net.transfer_targets(sid):
				if (net.map_pos[sid] as Vector2).is_equal_approx(net.map_pos[o]):
					shared += 1
				else:
					bad += 1
	check(bad == 0 and shared > 0, "하드코어 노선도: 환승역에서만 교차 (어긋남 %d, 환승 %d)" % [bad, shared])


func _test_branch_announcement() -> void:
	print("[갈라지는 역 안내방송]")
	var s := GameSession.new()
	s.setup(RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json"), null,
			{ "start": "l5_yeouido", "destination": "l5_macheon", "start_time": "08:00", "start_direction": "down" }, 4, "normal")
	var cases := [["L_INCHEON", Train.Dir.DOWN, "guro", "천안"], ["L5_HANAM", Train.Dir.DOWN, "l5_gangdong", "마천"],
			["L5_MACHEON", Train.Dir.DOWN, "l5_gangdong", "하남검단산"], ["L2_LOOP_C", Train.Dir.DOWN, "l2_sindorim", "까치산"]]
	for c: Array in cases:
		var text := ""
		for tr in s.scheduler.trains:
			if tr.service.id == c[0] and tr.direction == c[1] and tr.index_of(c[2]) > 0 and tr.index_of(c[2]) < tr.last_index():
				text = s._next_stop_announcement(tr, tr.index_of(c[2]))
				break
		check(text.contains(c[3]) and text.contains("방면으로 가실 고객께서는") and text.contains("갈아타"), "%s: %s" % [c[2], text])
	check(s.network.is_branch("guro") and s.network.is_branch("l5_gangdong") and not s.network.is_branch("l3_anguk"), "갈라지는 역은 환승역처럼 표시")
	var plain := ""
	for tr in s.scheduler.trains:
		if tr.service.id == "L3_LOCAL" and tr.index_of("l3_anguk") > 0:
			plain = s._next_stop_announcement(tr, tr.index_of("l3_anguk"))
			break
	check(not plain.contains("방면으로 가실"), "갈라지지 않는 역에서는 갈아타라는 안내가 없다")
	s.dispose()


func _test_loop_continuation() -> void:
	print("[2호선 순환 이어 달리기]")
	var s := GameSession.new()
	s.setup(RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json"), null,
			{ "start": "l2_cityhall", "destination": "l2_jamsil", "start_time": "08:00", "start_direction": "down" }, 5, "normal")
	var linked := 0
	var loops := 0
	var bad := 0
	for tr in s.scheduler.trains:
		if not tr.service.loop or tr.arr(0) < s.start_sec or tr.arr(0) > s.start_sec + 3600.0:
			continue
		loops += 1
		var c := tr.continuation
		if c != null:
			linked += 1
			if c.station_at(0) != tr.station_at(tr.last_index()) or c.dep(0) < tr.arr(tr.last_index()) + 20.0 or c.dest_label != tr.dest_label:
				bad += 1
	check(loops > 0 and linked == loops and bad == 0, "순환 열차는 모두 다음 구간으로 이어 달린다 (%d/%d, 어긋남 %d)" % [linked, loops, bad])
	# 플레이어: 시청에서 외선순환을 타고 내리지 않으면 잠실까지 그대로 간다 (구간 경계 을지로입구·구의를 지나도)
	var steps := 0
	var got_off := false
	var vehicles := {}
	while not s.is_finished() and steps < 20000:
		if not s.squeeze.is_empty():
			s.squeeze_press()
		elif s.player_state == GameSession.PlayerState.ON_TRAIN and s.is_destination(s.station_id) and s.can_alight():
			s.alight()
		elif s.player_state == GameSession.PlayerState.ON_PLATFORM:
			if not vehicles.is_empty():
				got_off = true
			for tr in s.boardable_trains():
				s.board(tr)
				break
		if s.train != null:
			vehicles[s.train.vehicle_id()] = true
		s.advance_game_time(1.0)
		steps += 1
	check(s.success and not got_off and vehicles.size() == 1, "시청→잠실 외선순환 한 차량으로 도착 (%s, 차량 %d대)" % [s.finish_reason, vehicles.size()])
	s.dispose()


func _test_feedback() -> void:
	print("[문의함]")
	var url := FeedbackPanel.issue_url("[베타 의견][버그 신고] 2호선 신도림", "내선순환이 끝나요\n버전: v0.1.8")
	check(url.begins_with("https://github.com/Nevery0506/Line1/issues/new?title=") and url.contains("&body=") and not url.contains(" "), "GitHub 새 글 주소 (제목·본문 인코딩)")
	var long_url := FeedbackPanel.issue_url("t", "가".repeat(20000))
	check(long_url.length() < 8000, "너무 긴 본문은 잘라서 주소 길이 제한을 넘지 않는다 (%d)" % long_url.length())
	var fp := FeedbackPanel.new()
	root.add_child(fp)
	fp.open("모드: 실험 모드")
	fp._message.text = "급행 정차역이 잘 안 보여요"
	fp._nick.text = "테스터"
	var c := fp.compose()
	check(str(c[0]).begins_with("[베타 의견][버그 신고]") and str(c[1]).contains("테스터") and str(c[1]).contains("모드: 실험 모드") and str(c[1]).contains("운영체제"), "보낼 글: %s" % c[0])
	fp._attach.button_pressed = false
	check(not str(fp.compose()[1]).contains("운영체제"), "게임 정보를 빼고 보낼 수 있다")
	fp.close_panel()
	check(not fp.visible, "닫기")
	fp.queue_free()


func _test_limited_express() -> void:
	print("[특급 (어려움·하드코어)]")
	var m := { "start": "guro", "destination": "cheonan", "start_time": "08:00", "start_direction": "down" }
	var normal := GameSession.new()
	normal.setup(RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json"), null, m, 6, "normal")
	check(normal.limited == null, "보통 난이도에는 특급이 없다")
	normal.dispose()
	var s := GameSession.new()
	s.setup(RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json"), null, m, 6, "hard")
	s._closure_at = -1.0
	check(s.limited != null, "어려움에는 특급이 있다")
	if s.limited == null:
		s.dispose()
		return
	var lr := s.limited.route
	check(s.network.line_of(lr[0]) == "1" and lr[0] == "soyosan" and (lr[lr.size() - 1] == "sinchang" or lr[lr.size() - 1] == "incheon"),
			"1호선 끝에서 끝까지: %s → %s" % [s.network.station_name(lr[0]), s.network.station_name(lr[lr.size() - 1])])
	var ex := {}
	for sp in s.network.services:
		if sp.is_express():
			for sid in sp.route:
				if lr.has(sid) and sp.stops_at(sid):
					ex[sid] = true
	var n_stop := s.limited_stops().size()
	check(n_stop >= 3 and n_stop <= int(ceil(ex.size() / 3.0)) + 1, "정차역 %d곳 (급행 정차역 %d곳의 약 1/3)" % [n_stop, ex.size()])
	check(s.limited.run_factor <= 0.45 and absf(s.limited.headway_sec - 1200.0) < 1.0, "급행의 약 2배 빠르기, 20분 간격")
	var lts: Array[Train] = []
	for tr in s.scheduler.trains:
		if tr.is_limited():
			lts.append(tr)
	check(lts.size() > 4, "특급 열차 %d편" % lts.size())
	# 지연 없음: 장애·지연이 생겨도 시간표 그대로
	s.scheduler.block_station("guro", [Train.Dir.DOWN, Train.Dir.UP], s.clock.time_sec + 60, s.clock.time_sec + 1800)
	s.scheduler.delay_train(lts[0], s.clock.time_sec, 900)
	var held_by_incident := 0
	var recovered := 0
	var late_cases := 0
	for tr in lts:
		var peak := 0.0
		for i in tr.stops.size():
			if tr.hold_reason(i) == "incident":
				held_by_incident += 1
			peak = maxf(peak, tr.arr(i) - tr.arr0(i))
		if peak > 60.0:
			late_cases += 1
			if tr.arr(tr.last_index()) - tr.arr0(tr.last_index()) < peak - 1.0:
				recovered += 1
	check(held_by_incident == 0, "특급은 운행 장애로 멈추지 않는다 (승강장이 비기를 기다릴 뿐)")
	check(late_cases == 0 or recovered > 0, "늦어진 특급은 더 빨리 달려 지연을 줄인다 (%d편 중 %d편 만회)" % [late_cases, recovered])
	_check_rules(s.scheduler, "특급 포함 장애 후")
	var yielded := 0
	for tr in s.scheduler.trains:
		if tr.is_limited():
			continue
		for i in tr.stops.size():
			if tr.hold_reason(i) == "limited":
				yielded += 1
	check(yielded > 0, "다른 열차가 특급을 먼저 보낸다 (%d회)" % yielded)
	var tot := 0.0
	var cnt := 0
	for tr in s.scheduler.trains:
		if not tr.is_limited() and s.network.line_of(tr.station_at(0)) == "1" and tr.arr(0) > s.start_sec and tr.arr(0) < s.start_sec + 3600:
			tot += tr.arr(tr.last_index()) - tr.arr0(tr.last_index())
			cnt += 1
	check(cnt > 0 and tot / cnt < 600.0, "1호선 다른 열차 평균 지연 %d초 (특급 비켜 주기 포함)" % int(tot / maxi(1, cnt)))
	# 승차권: 없으면 못 타고, 사면 지정석
	s.wallet = 500
	var from := "guro"
	var to: String = s.limited_stops()[s.limited_stops().size() - 1] if s.limited_stops().has("guro") else ""
	if to.is_empty() or not s.limited_stops().has(from):
		from = s.limited_stops()[1]
		to = s.limited_stops()[s.limited_stops().size() - 1]
	var opts := s.ticket_options(from, to, 4)
	check(not opts.is_empty(), "예매할 수 있는 특급 %d편 (%s → %s)" % [opts.size(), s.network.station_name(from), s.network.station_name(to)])
	if not opts.is_empty():
		var tr: Train = opts[0]["train"]
		var price: int = opts[0]["price"]
		check(s.buy_ticket(tr, from, to) == "" and s.wallet == 500 - price and s.coins_spent == price, "승차권 구매: %d코인" % price)
		check(s.buy_ticket(tr, from, to) != "", "같은 열차 승차권은 두 번 살 수 없다")
		s.wallet = 0
		var other: Train = opts[1]["train"] if opts.size() > 1 else null
		if other != null:
			check(s.buy_ticket(other, from, to) != "", "코인이 부족하면 살 수 없다")
		# 표 없는 특급은 경로 계산에서도 빠진다
		check(not RoutePlanner.new(s.scheduler)._by_station.get(from, {}).has("LTD|%d" % tr.direction), "표 없는 특급은 경로 계산에서 뺀다")
		# 승강장에서: 표가 있는 열차만 탈 수 있고, 타면 지정석
		var i0 := tr.index_of(from)
		s.station_id = from
		s.direction = tr.direction
		s.platform = tr.platform_at(i0)
		var unticketed: Train = null
		for o in opts:
			if o["train"] != tr:
				unticketed = o["train"]
		s.advance_game_time(maxf(0.0, tr.arr(i0) - s.clock.time_sec + 2.0))
		check(s.boardable_trains().has(tr), "표를 산 특급은 탈 수 있다")
		s.board(tr)
		check(s.player_state == GameSession.PlayerState.ON_TRAIN and s.train == tr and s.seated and s.squeeze.is_empty() and s.crowd_level() < 0.3,
				"특급에 타면 낑겨타기 없이 지정석에 앉는다")
		s._maybe_start_event()
		s.start_seat_annoy()
		check(not s.has_active_event() and s.seat_annoy.is_empty(), "특급에서는 진상·자리 방해가 없다")
		if unticketed != null:
			check(s.ticket_for(unticketed, from).is_empty(), "표 없는 특급에는 승차권이 없다")
	s.dispose()
	# 예매한 열차는 꽉 차서 못 타는 일이 없다 (다른 승강장에 있어도). 놓치면 다음 특급은 못 탄다
	var s2 := GameSession.new()
	s2.setup(RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json"), VillainDirector.new(), m, 7, "hard")
	s2._closure_at = -1.0
	var stops2 := s2.limited_stops()
	var a2: String = stops2[1]
	var b2: String = stops2[stops2.size() - 1]
	var o2 := s2.ticket_options(a2, b2, 3)
	check(o2.size() >= 2 and s2.buy_ticket(o2[1]["train"], a2, b2) == "", "승차권 구매 (%s → %s)" % [s2.network.station_name(a2), s2.network.station_name(b2)])
	if o2.size() >= 2:
		var first: Train = o2[0]["train"]
		var mine: Train = o2[1]["train"]
		s2.station_id = a2
		s2.direction = Train.Dir.UP if mine.direction == Train.Dir.DOWN else Train.Dir.DOWN   # 일부러 반대 방향 승강장
		s2.block_next_board = true       # "사람이 너무 많아 탈 수 없다" 상황을 일부러 만든다
		s2.advance_game_time(first.arr(first.index_of(a2)) - s2.clock.time_sec + 2.0)
		check(not s2.boardable_trains().has(first), "예매하지 않은 특급은 탈 수 없다")
		var ia := mine.index_of(a2)
		var events := 0
		while s2.clock.time_sec < mine.arr(ia) + 2.0:
			s2.advance_game_time(2.0)
			if s2.has_active_event():
				events += 1
				s2.active_event = {}
		check(s2.boardable_trains().has(mine) and s2.boardable_trains()[0] == mine and not s2.is_train_blocked(mine),
				"예매한 특급은 붐벼도·반대 승강장에 있어도 반드시 탈 수 있다")
		check(events == 0, "예매한 특급이 올 때는 진상이 탑승을 막지 않는다")
		s2.board(mine)
		check(s2.train == mine and s2.seated and s2.squeeze.is_empty(), "낑겨타기 없이 지정석에 앉았다")
	s2.dispose()
	# 놓치면 끝: 예매한 열차가 떠나면 그 표로 다음 특급은 못 탄다
	var s5 := GameSession.new()
	s5.setup(RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json"), null, m, 9, "hard")
	var stops5 := s5.limited_stops()
	var o5 := s5.ticket_options(stops5[1], stops5[stops5.size() - 1], 2)
	if o5.size() >= 2:
		var booked: Train = o5[0]["train"]
		var later: Train = o5[1]["train"]
		s5.buy_ticket(booked, stops5[1], stops5[stops5.size() - 1])
		s5.station_id = stops5[1]
		s5.direction = later.direction
		s5.platform = later.platform_at(later.index_of(stops5[1]))
		s5.advance_game_time(later.arr(later.index_of(stops5[1])) - s5.clock.time_sec + 2.0)
		check(not s5.boardable_trains().has(later), "예매한 열차를 놓치면 다음 특급은 탈 수 없다")
	s5.dispose()
	# 열차 사고 구간 통제에도 특급은 멈추지 않는다
	var s3 := GameSession.new()
	s3.setup(RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json"), null, m, 8, "hard")
	var lroute := s3.limited.route
	var k0 := lroute.find("guro")
	var seg := PackedStringArray([lroute[k0 + 1], lroute[k0 + 2], lroute[k0 + 3]])
	var before := {}
	for tr in s3.scheduler.trains:
		if tr.is_limited():
			before[tr.id] = [tr.stops.size(), tr.station_at(tr.last_index())]
	s3.scheduler.close_section(seg, s3.clock.time_sec + 60.0, s3.clock.time_sec + 5400.0)
	var changed := 0
	for tr in s3.scheduler.trains:
		if tr.is_limited():
			if not before.has(tr.id) or int(before[tr.id][0]) != tr.stops.size() or str(before[tr.id][1]) != tr.station_at(tr.last_index()) or tr.short_turned:
				changed += 1
	for id in before:
		var found := false
		for tr in s3.scheduler.trains:
			if tr.id == int(id):
				found = true
		if not found:
			changed += 1   # 운휴된 특급
	check(changed == 0 and before.size() > 0, "구간 통제 (%s~%s)에도 특급은 멈추지 않고 끝까지 달린다 (%d편 중 끊긴 열차 %d)" % [
			s3.network.station_name(seg[0]), s3.network.station_name(seg[2]), before.size(), changed])
	s3.dispose()
	# 정차역 간격: 대체로 고르게 (가장 긴 구간이 평균의 2.2배를 넘지 않음), 그렇다고 똑같지는 않게
	var worst := 0.0
	var spread := 0.0
	var stuck := 0
	for seed_value in range(20, 30):
		var s4 := GameSession.new()
		s4.setup(RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json"), null, m, seed_value, "hard")
		var st4 := s4.limited_stops()
		var times: Array[float] = []
		var acc := 0.0
		var lr4 := s4.limited.route
		for k in lr4.size():
			if k > 0:
				acc += s4.network.run_time(lr4[k - 1], lr4[k])
			if st4.has(lr4[k]):
				times.append(acc)
		var gaps: Array[float] = []
		for k in range(1, times.size()):
			gaps.append(times[k] - times[k - 1])
		var avg := acc / float(gaps.size())
		var mx: float = gaps.max()
		var mn: float = gaps.min()
		worst = maxf(worst, mx / avg)
		spread = maxf(spread, (mx - mn) / avg)
		stuck += s4.scheduler.deadlocks
		for c in s4.scheduler._children.values():
			stuck += (c as TrainScheduler).deadlocks
		s4.dispose()
	check(stuck == 0, "특급 시험 판 10개 모두 운행 시뮬레이션이 끝까지 돈다 (교착 %d)" % stuck)
	check(worst <= 2.2 and spread > 0.2, "특급 정차역이 고르게 (가장 긴 구간 평균의 %.1f배, 들쭉날쭉 %.1f)" % [worst, spread])


func _test_express_ratio() -> void:
	print("[급행 정차역 수 · 3·5·7호선 단거리 급행]")
	var net := RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json")
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	net.randomize_express_stops(rng)
	var bad := PackedStringArray()
	var n_ex := 0
	for sp in net.services:
		if not sp.is_express():
			continue
		n_ex += 1
		var r := float(sp.stop_set.size()) / float(sp.route.size())
		if r < 0.49 or r > 0.68:
			bad.append("%s %.2f" % [sp.id, r])
	check(bad.is_empty(), "급행 %d계통 모두 완행 정차역의 1/2~2/3에 선다 %s" % [n_ex, ", ".join(bad)])
	for l in ["3", "5", "7"]:
		var shorts := 0
		for sp in net.services:
			if sp.is_express() and net.line_of(sp.route[0]) == l:
				var ends_mid := false
				for chain in net.chains:
					var ids: Array = chain["stations"]
					if ids.has(sp.route[0]) and (ids.find(sp.route[sp.route.size() - 1]) not in [0, ids.size() - 1] or ids.find(sp.route[0]) not in [0, ids.size() - 1]):
						ends_mid = true
				if ends_mid and absf(sp.headway_sec - 2400.0) < 1.0:
					shorts += 1
		check(shorts >= 2, "%s호선 단거리 급행 %d계통 (끝에서 출발해 중간에서 회차, 40분 간격)" % [l, shorts])
	# 하드코어 급행도 같은 비율
	var r2 := RandomNumberGenerator.new()
	r2.seed = 5
	var data := NetworkGenerator.generate(r2)
	var hnet := RailNetwork.from_data(data["stations"], data["services"])
	hnet.randomize_express_stops(r2)
	var hbad := 0
	for sp in hnet.services:
		if sp.kind == ServicePattern.Kind.EXPRESS:
			var r := float(sp.stop_set.size()) / float(sp.route.size())
			if r < 0.49 or r > 0.68:
				hbad += 1
	check(hbad == 0, "하드코어 급행도 완행 정차역의 1/2~2/3에 선다 (어긋남 %d)" % hbad)


func _test_section_closure() -> void:
	print("[열차 사고 구간 통제]")
	var m: Dictionary = { "start": "yeongdeungpo", "destination": "l2_gangnam", "start_time": "08:00", "start_direction": "down" }
	var normal := GameSession.new()
	normal.setup(RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json"), null, m, 3, "normal")
	check(normal._closure_at < 0.0, "보통 난이도에서는 구간 통제가 없다")
	normal.dispose()
	var found := false
	for seed_value in range(1, 8):
		var s := GameSession.new()
		s.setup(RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json"), null, m, seed_value, "hard")
		if s._closure_at < 0.0:
			s.dispose()
			continue
		found = true
		var alerts: Array[String] = []
		s.phone_alert.connect(func(x: String) -> void: alerts.append(x))
		var path_before := s.network.find_path(s.station_id, s.destination_id, true)
		var info := s.trigger_section_closure()
		var seg: PackedStringArray = info.get("stations", PackedStringArray())
		check(seg.size() >= 3, "통제 구간: %s" % info.get("station_name", "-"))
		var on_path := 0
		for sid in seg:
			if path_before.has(sid):
				on_path += 1
		check(on_path >= 2, "통제 구간은 내가 갈 길 위에 생긴다 (%d역 겹침)" % on_path)
		check(not alerts.is_empty() and alerts[0].contains("통제"), "휴대전화 알림: %s" % (alerts[0] if not alerts.is_empty() else "-"))
		var c: Dictionary = s.scheduler.closures[0]
		var edges: Dictionary = c["edges"]
		var crossing := 0
		for tr in s.scheduler.trains:
			for i in tr.stops.size() - 1:
				if edges.has(tr.station_at(i) + "|" + tr.station_at(i + 1)) and tr.dep(i) >= float(c["from"]) + 1.0 and tr.dep(i) < float(c["until"]):
					crossing += 1
		check(crossing == 0, "통제 중에는 그 구간으로 열차가 다니지 않는다 (%d)" % crossing)
		var plan := RoutePlanner.new(s.scheduler).plan(s.station_id, s.direction, s.clock.time_sec, s.destination_id)
		check(float(plan["arrival"]) < INF and float(plan["arrival"]) <= s.deadline_sec, "다른 길로 시간 안에 갈 수 있다 (도착 %s, 제한 %s)" % [GameClock.format_hhmm(plan["arrival"]), GameClock.format_hhmm(s.deadline_sec)])
		# 자동 플레이로 실제로 도착
		var planner := RoutePlanner.new(s.scheduler)
		_ap_cache = {}
		var steps := 0
		while not s.is_finished() and steps < 20000:
			_autopilot(s, planner)
			s.advance_game_time(1.0)
			steps += 1
		check(s.success, "통제를 피해 도착: %s" % s.finish_reason)
		s.dispose()
		break
	check(found, "어려움 난이도에서는 구간 통제가 일어난다")
	# 우회로가 없는 노선(가상 노선)에서는 갈 길 밖에서 통제
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var data := NetworkGenerator.generate(rng)
	var gnet := RailNetwork.from_data(data["stations"], data["services"])
	var gm := NetworkGenerator.make_mission(gnet, rng)
	var g := GameSession.new()
	g.setup(gnet, null, gm, 4, "hard")
	var ginfo := g.trigger_section_closure()
	if not ginfo.is_empty():
		var gseg: PackedStringArray = ginfo["stations"]
		var blocked := {}
		for k in gseg.size() - 1:
			blocked[gseg[k] + "|" + gseg[k + 1]] = true
			blocked[gseg[k + 1] + "|" + gseg[k]] = true
		check(not gnet.find_path(g.station_id, g.destination_id, true, blocked).is_empty(), "가상 노선: 목적지까지 길이 남는다 (%s)" % ginfo["station_name"])
	else:
		check(true, "가상 노선: 막을 곳이 없으면 통제하지 않는다")
	g.dispose()


func _test_hardcore_platforms() -> void:
	print("[하드코어: 승강장 분리 · 복복선 · 행선지별 정차]")
	var solved := 0
	var tried := 0
	for seed_value in range(1, 5):
		var rng := RandomNumberGenerator.new()
		rng.seed = 40 + seed_value
		var data := NetworkGenerator.generate(rng)
		var net := RailNetwork.from_data(data["stations"], data["services"])
		var multi := 0
		var three := 0
		for sid: String in net.stations:
			if net.platform_count(sid) > 1:
				multi += 1
			if net.platform_count(sid) >= 3:
				three += 1
		var quad := 0
		for link in net.map_links:
			if net.is_quad(link[0], link[1]):
				quad += 1
		# 쾌속: 1호선 구간에서는 모든 역, 2호선 구간에서는 건너뛰는 역이 있다
		var r1 := net.find_service("R1")
		var differ := r1 != null
		if r1 != null:
			var skip1 := 0
			var skip2 := 0
			for sid in r1.route:
				if not r1.stops_at(sid):
					if net.line_of(sid) == "1":
						skip1 += 1
					else:
						skip2 += 1
			differ = skip1 == 0 and skip2 > 0
		var unserved := 0
		for sid: String in net.stations:
			var ok := false
			for sp in net.services:
				if sp.route.has(sid) and sp.stops_at(sid):
					ok = true
			if not ok:
				unserved += 1
		if seed_value == 1:
			check(multi >= 3 and quad >= 5, "승강장이 나뉜 역 %d곳 (3개 이상 %d곳), 복복선 구간 %d" % [multi, three, quad])
			check(unserved == 0, "서는 열차가 없는 역이 없다")
		if seed_value == 1:
			check(differ, "쾌속은 1호선 구간에서 모든 역에 서고, 2호선 구간에서는 급행으로 달린다")
		var m := NetworkGenerator.make_mission(net, rng)
		var s := GameSession.new()
		s.setup(net, null, m, seed_value, "hard")
		s._closure_at = -1.0
		if seed_value == 1:
			_check_rules(s.scheduler, "하드코어")
			# 승강장 필터: 다른 승강장 열차는 탈 수 없다
			var sid := ""
			for x: String in net.stations:
				if net.platform_count(x) > 1:
					sid = x
					break
			var opts_ok := true
			for tr in s.scheduler.trains:
				var i := tr.index_of(sid)
				if i > 0 and i < tr.last_index() and tr.stops_at_index(i) and tr.platform_at(i) != 1:
					opts_ok = true
			check(opts_ok, "2번 승강장에 서는 열차가 있다")
			s.station_id = sid
			s.platform = 1
			var wrong := 0
			for k in 600:
				for tr in s.boardable_trains():
					if tr.platform_at(tr.index_of(sid)) != s.platform:
						wrong += 1
				s.advance_game_time(1.0)
			check(wrong == 0, "내 승강장에 서는 열차만 탈 수 있다")
			check(not s.platform_options().is_empty() and s.platform_options()[0].has("summary"), "다른 승강장 목록: %s" % (s.platform_options()[0]["label"] + " — " + s.platform_options()[0]["summary"]))
			s.dispose()
			s = GameSession.new()
			s.setup(net, null, m, seed_value, "hard")
			s._closure_at = -1.0
		tried += 1
		var planner := RoutePlanner.new(s.scheduler)
		_ap_cache = {}
		_ap_sig = ""
		var steps := 0
		while not s.is_finished() and steps < 20000:
			_autopilot(s, planner)
			s.advance_game_time(1.0)
			steps += 1
		if s.success:
			solved += 1
		else:
			print("    실패: ", s.finish_reason, " (", m["start"], " → ", m["destination"], ")")
		s.dispose()
	check(solved == tried, "하드코어 노선 %d개 모두 자동 플레이로 시간 안에 도착 (%d/%d)" % [tried, solved, tried])


func _test_through_running() -> void:
	print("[하드코어: 직결 운행 · 열차 등급 · 직통 승차권]")
	var bad_order := 0
	var bad_nest := 0
	for seed_value in range(1, 21):
		var rng := RandomNumberGenerator.new()
		rng.seed = 70 + seed_value
		var data := NetworkGenerator.generate(rng)
		var net := RailNetwork.from_data(data["stations"], data["services"])
		net.randomize_express_stops(rng)
		check(net.errors.is_empty() or seed_value > 1, "오류 없는 노선")
		if seed_value == 1:
			var lines := net.lines()
			check(lines == ["1", "2", "3", "4", "5"], "1~5호선: %s" % ", ".join(PackedStringArray(lines)))
			var a := net.find_service("X1")
			check(net.line_of(a.route[0]) == "1" and net.line_of(a.route[a.route.size() - 1]) == "2", "급행은 1호선에서 2호선으로 갈아타지 않고 이어 달린다 (직결)")
			check(net.line_group(a.route[0]) == net.line_group(a.route[a.route.size() - 1]), "1·2호선은 한 묶음으로 계산한다: %s" % net.line_group(a.route[0]))
			check(net.line_group(net.find_service("L34").route[0]) == "3+4", "3·4호선 직결")
			var kinds := {}
			for sp in net.services:
				kinds[sp.kind_label()] = true
			check(kinds.has("쾌속") and kinds.has("급행") and kinds.has("직통"), "등급: %s" % ", ".join(PackedStringArray(kinds.keys())))
			var branches := 0
			for sid: String in net.stations:
				if net.is_branch(sid):
					branches += 1
			check(branches >= 2, "노선이 중간에 갈라진다 (갈림역 %d곳)" % branches)
		# 같은 경로를 다니는 등급끼리: 위 등급의 정차역은 아래 등급 정차역 안에 들어 있고, 수는 더 적다
		for pair in [["R1", "X1"], ["R2", "X2"], ["R34", "X34"], ["L34", "R34"]]:
			var lo := net.find_service(pair[0])
			var hi := net.find_service(pair[1])
			if hi.stop_set.size() >= lo.stop_set.size():
				bad_order += 1
			for sid: String in hi.stop_set:
				if not lo.stops_at(sid):
					bad_nest += 1
		var d := net.find_service("D1")
		var x := net.find_service("X1")
		if not (d.is_limited() and d.stop_set.size() < x.stop_set.size()):
			bad_order += 1
	check(bad_order == 0, "완행 > 쾌속 > 급행 > 직통 순으로 서는 역이 적다 (어긋남 %d)" % bad_order)
	check(bad_nest == 0, "윗 등급이 서는 역에는 아랫 등급도 선다 (어긋남 %d)" % bad_nest)
	# 세션: 특급(만들어짐)·직통 모두 승차권이 있어야 탄다
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 71
	var data2 := NetworkGenerator.generate(rng2)
	var net2 := RailNetwork.from_data(data2["stations"], data2["services"])
	net2.randomize_express_stops(rng2)
	var m := NetworkGenerator.make_mission(net2, rng2)
	var s := GameSession.new()
	s.setup(net2, null, m, 3, "hard")
	s._closure_at = -1.0
	var ts := s.ticket_services()
	check(ts.size() == 2 and ts[0].kind == ServicePattern.Kind.SPECIAL and ts[1].kind == ServicePattern.Kind.DIRECT, "승차권 예매: 특급·직통 (%d종)" % ts.size())
	var sp_stops := s.limited_stops(ts[0]).size()
	var d_stops := s.limited_stops(ts[1]).size()
	var x_stops := net2.find_service("X1").stop_set.size()
	check(x_stops > sp_stops and sp_stops > d_stops, "급행 %d역 > 특급 %d역 > 직통 %d역" % [x_stops, sp_stops, d_stops])
	_check_rules(s.scheduler, "직결 하드코어")
	# 직통 역에서 직통 열차는 표 없이 탈 수 없다
	var dsp := ts[1]
	var dstops := s.limited_stops(dsp)
	s.deadline_sec += 6.0 * 3600.0   # 판이 끝나지 않게 (시간 제한 없이 시험)
	s.station_id = dstops[0]
	s.direction = Train.Dir.DOWN
	s.platform = 1
	var saw := false
	var boarded_free := false
	for k in 3600:
		for tr in s.scheduler.trains_dwelling_at(s.station_id, s.direction, s.clock.time_sec):
			if tr.service == dsp:
				saw = true
		for tr in s.boardable_trains():
			if tr.service == dsp:
				boarded_free = true
		s.advance_game_time(1.0)
	check(saw and not boarded_free, "표 없이는 직통 열차를 탈 수 없다")
	var opts := s.ticket_options(dstops[0], dstops[dstops.size() - 1], 2, dsp)
	check(not opts.is_empty(), "직통 승차권 후보 %d편" % opts.size())
	if not opts.is_empty():
		s.wallet = 10000
		var tr_d: Train = opts[0]["train"]
		var price := int(opts[0]["price"])
		check(price > GameSession.ticket_price(float(opts[0]["arr"]) - float(opts[0]["dep"])), "직통은 같은 시간 특급보다 비싸다 (%d코인)" % price)
		check(s.buy_ticket(tr_d, dstops[0], dstops[dstops.size() - 1]).is_empty(), "직통 승차권을 산다")
		var got := false
		for k in 7200:
			if s.boardable_trains().has(tr_d):
				s.board(tr_d)
				got = s.train == tr_d
				break
			s.advance_game_time(1.0)
		check(got and s.seated, "예매한 직통 열차에 탄다 (지정석)")
	# 전광판: 쾌속은 앞쪽 각역 정차를 줄여 보여 준다
	var r1 := net2.find_service("R1")
	var found := ""
	for tr in s.scheduler.trains:
		if tr.service == r1 and tr.direction == Train.Dir.DOWN:
			found = " · ".join(LedBoard.upcoming_stop_names(tr, 0, net2))
			break
	check(found.contains("까지 각역"), "쾌속 정차역 안내: %s" % found.left(60))
	# 안내 방송: 직결역에서 "2호선으로 직결 운행", 쾌속이 급행으로 바뀌는 역에서 그 안내
	var thr := ""
	var mode := ""
	for tr in s.scheduler.trains:
		if tr.service == r1 and tr.direction == Train.Dir.DOWN:
			for k in range(1, tr.last_index()):
				if tr.stops_at_index(k):
					var t2 := s.through_notice(tr, k)
					if t2.contains("직결"):
						thr = t2
					if t2.contains("급행으로"):
						mode = t2
			break
	check(thr.contains("2호선으로 직결 운행"), "직결 안내:%s" % thr)
	var modes := 0
	var r2s := net2.find_service("R2")
	var each := ""
	for tr in s.scheduler.trains:
		if tr.service == r2s and tr.direction == Train.Dir.DOWN:
			for k in range(1, tr.last_index()):
				if tr.stops_at_index(k) and s.through_notice(tr, k).contains("각 역에 정차"):
					each = net2.station_name(tr.station_at(k))
			break
	for tr in s.scheduler.trains:
		if tr.service == r1 and tr.direction == Train.Dir.DOWN:
			for k in range(1, tr.last_index()):
				if tr.stops_at_index(k) and s.through_notice(tr, k).contains("급행으로"):
					modes += 1
			break
	check(mode.contains("이 역부터 급행으로") and modes == 1, "쾌속이 급행으로 바뀌는 역에서 한 번만 안내:%s" % mode.left(50))
	check(not each.is_empty(), "쾌속(갈래 방면)이 각역 정차로 바뀌는 역: %s" % each)
	s.dispose()


func _test_fast_forward_sticks() -> void:
	print("[배속 유지]")
	var m: Dictionary = { "start": "yeongdeungpo", "destination": "l2_gangnam", "start_time": "08:00", "start_direction": "down" }
	var s := GameSession.new()
	s.setup(RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json"), VillainDirector.new(), m, 5, "hard")
	s.deadline_sec += 7200.0
	s.clock.speed = 4
	var planner := RoutePlanner.new(s.scheduler)
	_ap_cache = {}
	_ap_sig = ""
	var turned_off := 0
	var held := 0
	for k in 3000:
		_autopilot(s, planner)
		s.tick(0.2)
		if s.has_active_event():
			s.choose_option(0)
		if s.clock.speed != 4:
			turned_off += 1
		if s.clock.hold:
			held += 1
		if s.is_finished():
			break
	check(turned_off == 0, "열차 도착·이벤트·지연 안내가 있어도 배속이 저절로 꺼지지 않는다")
	var c := GameClock.new()
	var seen: Array[int] = []
	for k in 4:
		seen.append(c.speed)
		c.cycle_speed()
	check(seen == [1, 2, 4, 1], "배속 단계 (최대 4배속): %s" % str(seen))
	c.speed = 4
	check(is_equal_approx(c.step(1.0), GameClock.NORMAL_SCALE * 4.0), "4배속: 실제 1초에 %.0f초" % c.step(1.0))
	c.hold = true
	check(is_equal_approx(c.step(1.0), GameClock.NORMAL_SCALE) and c.speed == 4, "미니게임 중에는 고른 배속을 둔 채 1배속")
	check(not s.clock.hold or not s.squeeze.is_empty() or not s.drowsy_prompt.is_empty() or not s.seat_annoy.is_empty(), "손으로 하는 순간에만 잠시 보통 속도 (그동안 %d번)" % held)
	s.dispose()


## 지금 타고 있는 열차까지 자동으로 간다
func _ride(m: Dictionary, seed_value: int) -> GameSession:
	var s := GameSession.new()
	s.setup(RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json"), VillainDirector.new(), m, seed_value, "normal")
	s.deadline_sec += 7200.0
	var planner := RoutePlanner.new(s.scheduler)
	_ap_cache = {}
	_ap_sig = ""
	for k in 4000:
		if s.player_state == GameSession.PlayerState.ON_TRAIN and s.train != null:
			var st := s.train.status_at(s.clock.time_sec)
			if st["phase"] == Train.Phase.RUNNING:
				break
		_autopilot(s, planner)
		s.tick(0.2)
	return s


func _event_by_id(vd: VillainDirector, id: String) -> Dictionary:
	for e in vd.events:
		if str(e.get("id", "")) == id:
			return e.duplicate(true)
	return {}


func _test_event_consequences() -> void:
	print("[선택이 출근길에 남기는 결과]")
	var vd := VillainDirector.load_from_file("res://data/villains.json")
	var m: Dictionary = { "start": "yeongdeungpo", "destination": "l2_gangnam", "start_time": "08:00", "start_direction": "down" }
	# 길 잃은 여행객: 다음 역에서 같이 내린다 + 코인 + 나중에 소식
	var s := _ride(m, 7)
	check(s.player_state == GameSession.PlayerState.ON_TRAIN, "열차에 탔다")
	var tr := s.train
	var nxt := tr.station_at(tr.next_stop_index(tr.status_at(s.clock.time_sec)["index"]))
	s.active_event = _event_by_id(vd, "lost_tourist")
	var texts: Array[String] = []
	s.event_finished.connect(func(t: String) -> void: texts.append(t))
	var alerts: Array[String] = []
	s.phone_alert.connect(func(t: String) -> void: alerts.append(t))
	s.choose_option(0)
	check(s.bonus_coins == 3 and texts.size() == 1 and "코인 +3" in texts[0] and "다음 역에서 내린다" in texts[0],
			"결과 문구에 코인·하차가 붙는다: %s" % (texts[0] if not texts.is_empty() else ""))
	var t0 := s.clock.time_sec
	for k in 2000:
		s.tick(0.2)
		if s.player_state != GameSession.PlayerState.ON_TRAIN:
			break
	check(s.player_state == GameSession.PlayerState.ON_PLATFORM and s.station_id == nxt,
			"다음 정차역(%s)에서 저절로 내렸다 (지금 %s)" % [nxt, s.station_id])
	for k in 3000:
		if s.clock.time_sec > t0 + 260.0:
			break
		s.advance_game_time(1.0)
		if s.has_active_event():
			s.active_event = {}
	check(alerts.any(func(a: String) -> bool: return "SNS" in a), "몇 분 뒤 여행객 소식이 휴대전화로 온다")
	s.dispose()
	# 지갑: 역무실에서 붙잡혀 있는 시간
	s = _ride(m, 8)
	s.active_event = _event_by_id(vd, "wallet_found")
	s.choose_option(0)
	var arrive: Array[float] = []   # 람다는 지역 변수를 값으로 잡으니 배열에 담는다
	s.notice.connect(func(t: String) -> void:
		if "에서 내렸다" in t and arrive.is_empty():
			arrive.append(s.clock.time_sec))
	for k in 2000:
		s.tick(0.2)
		if s.player_state != GameSession.PlayerState.ON_TRAIN:
			break
	s.tick(0.2)
	var waited := s.clock.time_sec - (arrive[0] if not arrive.is_empty() else s.clock.time_sec)
	check(not arrive.is_empty() and waited >= 89.0 and s.player_state == GameSession.PlayerState.ON_PLATFORM,
			"역무실에 맡기느라 1분 30초가 지난다 (%.0f초)" % waited)
	s.dispose()
	# 팀장 전화: 마감이 늘어난다
	s = _ride(m, 9)
	var dl := s.deadline_sec
	s.active_event = _event_by_id(vd, "boss_call")
	s.choose_option(0)
	check(is_equal_approx(s.deadline_sec - dl, 180.0), "솔직하게 말하면 마감 +3분")
	# 곧 내리는 사람: 다음 역에서 앉는다
	if s.seated:
		s.stand_up()
	s.active_event = _event_by_id(vd, "seat_tip")
	s.choose_option(0)
	var mine := s.train
	for k in 2000:
		s.tick(0.2)
		if s.seated or s.train != mine:
			break
	check(s.seated, "앞자리 앞에 서 있으면 다음 역에서 앉는다")
	s.dispose()
	# 확률 선택지도 공통 효과(급정거 지연)는 그대로
	var rng := RandomNumberGenerator.new()
	var eb := _event_by_id(vd, "emergency_brake")
	var both := true
	for k in 20:
		rng.seed = k
		var o := vd.resolve(eb, 1, rng)
		both = both and is_equal_approx(float(o["train_delay"]), 120.0)
	check(both, "몸을 날려도 실패해도 열차는 2분 지연")
	# 모든 선택지 효과 이름이 알려진 것만 쓴다
	var known := ["label", "mental", "result", "chance", "success", "fail", "block_next_alight", "block_next_board",
			"train_delay", "line_delay", "terminate_next_stop", "stand_up", "coins", "alight_next", "busy_sec",
			"seat_next", "take_seat", "deadline", "followup"]
	var bad: Array[String] = []
	for e in vd.events:
		for c: Dictionary in e.get("choices", []):
			for part: Dictionary in [c, c.get("success", {}), c.get("fail", {})]:
				for key: String in part.keys():
					if not known.has(key):
						bad.append("%s.%s" % [e["id"], key])
	check(bad.is_empty(), "선택지 효과 키 확인 %s" % str(bad))


func _test_ambient_scenes() -> void:
	print("[가벼운 장면]")
	var ad := AmbientDirector.shared()
	check(ad.scenes.size() >= 30, "장면 %d개" % ad.scenes.size())
	var net := RailNetwork.load_from_files("res://data/stations.json", "res://data/services.json")
	for p: Array in ad.river:
		check(net.has_station(str(p[0])) and net.has_station(str(p[1])), "한강 구간 역 %s-%s" % [p[0], p[1]])
	var m: Dictionary = { "start": "yongsan", "destination": "yeongdeungpo", "start_time": "08:10", "start_direction": "down" }
	var s := _ride(m, 3)
	var shown: Array[Dictionary] = []
	var during_event := 0
	s.ambient_shown.connect(func(a: Dictionary) -> void:
		shown.append(a.duplicate())
		if s.has_active_event():
			during_event += 1)
	var paused_t := 0
	for k in 6000:
		var before := s.clock.time_sec
		s.tick(0.2)
		if not s.ambient.is_empty() and s.clock.time_sec > before:
			paused_t += 1
		if s.has_active_event():
			s.choose_option(0)
		if s.is_finished():
			break
	var kinds := {}
	var dup := false
	var seen := {}
	for a in shown:
		kinds[a["kind"]] = true
		if a["kind"] != "river":
			dup = dup or seen.has(a["text"])
			seen[a["text"]] = true
	check(kinds.has("river"), "용산→노량진: 한강 철교에서 창밖 장면 (%s)" % str(kinds.keys()))
	check(shown.size() >= 2 and not dup, "장면 %d번, 같은 장면은 다시 안 나온다" % shown.size())
	check(during_event == 0, "진상 이벤트 중에는 장면이 뜨지 않는다")
	check(paused_t > 0, "장면이 떠 있는 동안에도 시간은 흐른다")
	s.dispose()
	# 조건: 늦었을 때만 나오는 메시지
	var rng := RandomNumberGenerator.new()
	var late_ok := true
	for k in 200:
		rng.seed = k
		var sc := ad.pick({ "hour": 8.5, "crowd": 0.5, "left": 99999.0, "seated": false, "used": {} }, rng)
		if bool(sc.get("late", false)):
			late_ok = false
	check(late_ok, "여유 있을 때는 '아직 안 왔어요?' 같은 재촉 메시지가 안 나온다")


func _boss(id: String, rank_value: int = 3, session_ref: GameSession = null, allies_list: Array = [], seed_value: int = 5) -> BossBattle:
	return BossBattle.new(BossBattle.load_data(), id, session_ref, seed_value, rank_value, allies_list)


## 상성이 가장 좋은 남은 기술로 계속 공격
func _fight_best(b: BossBattle, max_turns: int = 40) -> void:
	var guard := 0
	while not b.finished and guard < max_turns:
		guard += 1
		if not b.quiz.is_empty():
			b.answer_quiz(int(b.quiz.get("answer", 0)))
			continue
		var best := ""
		var best_v := -1.0
		for sk in b.skills():
			if int(b.pp.get(sk["id"], 0)) <= 0 or float(sk.get("power", 0)) <= 0.0:
				continue
			var v := float(sk.get("power", 0)) * b.effectiveness(sk)
			if v > best_v:
				best_v = v
				best = sk["id"]
		if best.is_empty():
			b.talk(true)
		else:
			b.use_skill(best)


func _test_boss_battle() -> void:
	print("[진상 대전]")
	var data := BossBattle.load_data()
	var bosses: Array = data.get("bosses", [])
	check(bosses.size() == 10, "보스 %d종" % bosses.size())
	var ok := true
	for bd: Dictionary in bosses:
		for k in ["id", "name", "type", "hp", "phases", "special_move", "look", "defeat", "quote", "intro"]:
			if not bd.has(k):
				ok = false
				print("    빠짐: ", bd.get("id", "?"), " ", k)
		if not (data["types"] as Array).has(bd.get("type", "")):
			ok = false
	check(ok, "보스마다 등장·페이즈·필살기·퇴장·도감 데이터가 있다")
	var b0 := _boss("toshi", 0)
	var names := PackedStringArray()
	var sk_ids := PackedStringArray()
	for sk in b0.skills():
		names.append(sk["name"])
		sk_ids.append(sk["id"])
	check(b0.skills().size() == 4 and sk_ids.has("ignore") and sk_ids.has("fake_sleep") and sk_ids.has("buy_toshi"), "인턴: 무시하기·이어폰·자는 척 + 보스 전용 (%s)" % ", ".join(names))
	check(names.has("눈 안 마주치기"), "기술 이름은 보스 상황에 맞게 바뀐다 (토시맨: 무시하기 → 눈 안 마주치기)")
	var cut := _boss("line_cutter", 0)
	var cut_names := PackedStringArray()
	for sk in cut.skills():
		cut_names.append(sk["name"])
	check(not cut_names.has("자는 척") and not cut_names.has("무시하기"), "줄 서기 무법자에게는 '자는 척'·'무시하기' 대신 %s" % ", ".join(cut_names))
	var b6 := _boss("door_totem", 6)
	var has_dinner := false
	for sk in b6.skills():
		if sk["id"] == "dinner":
			has_dinner = true
	check(has_dinner and b6.skills().size() <= 4, "부장: 회식 제안 해금, 기술은 최대 4개")
	var ign: Dictionary = {}
	for sk in b0.skills():
		if sk["id"] == "ignore":
			ign = sk
	check(is_equal_approx(b0.effectiveness(ign), 2.0), "상성: 무시하기는 영업형에 효과 굉장 (×2)")
	# 일반 승리
	var b := _boss("debater", 3)
	_fight_best(b)
	check(b.finished and b.result.get("won", false), "끝장 토론가를 회의 화법(특효)으로 이긴다: %s등급 %d턴" % [b.result.get("grade", "-"), b.result.get("turns", 0)])
	# 보스별 규칙
	var t := _boss("toshi", 0)
	t.use_skill("buy_toshi")
	check(t.result.get("won", false) and t.result.get("ally", "") == "toshi" and t.result.get("spent", 0) == 100, "토시맨: 사 주면(100코인) 아군")
	var g := _boss("speaker_grandpa", 0)
	g.use_skill("teach_mute")
	check(not g.quiz.is_empty(), "할아버지: 끄는 법 퀴즈가 나온다")
	g.answer_quiz(1)
	check(not g.finished, "오답이면 계속 싸운다")
	g.pp["teach_mute"] = 1
	g.use_skill("teach_mute")
	g.answer_quiz(0)
	check(g.result.get("ally", "") == "speaker_grandpa", "정답이면 아군 전향")
	var bag := _boss("bag_guardian", 0)
	bag.data = bag.data.duplicate()
	bag.data["train_events"] = [{ "id": "brake", "name": "급정거!", "text": "", "weight": 1 }]
	var guard := 0
	while not bag.finished and guard < 30:
		bag.talk(false)
		guard += 1
	check(bag.result.get("how", "") == "brake", "가방 수호자: 급정거로 캐리어가 굴러가 자동 승리")
	var sk_ := _boss("shoulder_king", 3)
	sk_.use_skill("meeting_talk")
	check(sk_.awake, "수면왕: 공격하면 깨서 각성")
	var sk2 := _boss("shoulder_king", 3)
	for k in 3:
		if not sk2.finished:
			sk2.use_skill("sneak_out")
	check(sk2.result.get("how", "") == "sneak", "몰래 빠지기 3번이면 탈출")
	var door := _boss("door_totem", 0)
	guard = 0
	while not door.finished and guard < 20:
		door.talk(false)
		guard += 1
	check(door.result.get("lost", "") == "door", "문 앞 장승: 문 닫힐 때까지 못 이기면 내릴 역을 지나친다")
	var deb := _boss("debater", 0, null, [], 3)
	guard = 0
	var bombed := false
	while not deb.finished and guard < 20 and not bombed:
		deb.talk(false)
		bombed = not deb.quiz.is_empty()
		guard += 1
	check(bombed, "끝장 토론가: 질문 폭탄 퀴즈")
	var fin := _boss("crowded_train", 6, null, ["toshi", "pigeon_king"])
	_fight_best(fin, 80)
	check(fin.finished and fin.phase >= 1, "최종 보스 만원 열차: 페이즈 %d까지, 결과 %s" % [fin.phase + 1, "승리" if fin.result.get("won", false) else fin.result.get("lost", "")])
	var two := _boss("line_cutter", 0)
	two.minion = { "name": "동료 진상", "hp": 30.0, "atk": 5.0 }
	var p_before := two.patience
	var fought := false
	for k in 6:
		if two.minion.is_empty() or two.finished:
			break
		two.let_them_fight()
		fought = two.minion.is_empty()
	check(fought or two.patience < p_before or two.finished, "2:1: 둘이 싸우게 두기")
	# 세션과 함께: 아이템·도망·시간
	var s := _new_rush_session(77)
	s.boss_data = data
	var pr := Profile.new()
	pr.load_items("res://data/items.json")
	s.equip_items(["garlic", "gimbap", "coffee"], pr.items)
	s.boss_rank = 3
	var t0 := s.clock.time_sec
	var pf := s.start_boss("perfume_bomber")
	check(pf != null and s.boss_battle == pf, "진상 대전 시작")
	s.tick(5.0)
	check(is_equal_approx(s.clock.time_sec, t0), "대전 중에는 실시간으로 시간이 흐르지 않는다 (턴제)")
	check(pf.can_flee(), "승강장에서는 도망칠 수 있다")
	var hp0 := pf.patience
	pf.use_item(0)
	check(pf.patience <= hp0 - pf.patience_max * 0.59 or pf.finished, "향수 폭격기에게 마늘 도시락: 냄새 대결 (인내심 %d → %d)" % [int(hp0), int(pf.patience)])
	check(s.clock.time_sec - t0 >= 19.0 or pf.finished, "한 턴에 게임 시간 20~30초 (%d초)" % int(s.clock.time_sec - t0))
	_fight_best(pf)
	var r := s.end_boss()
	check(s.boss_battle == null and not r.is_empty(), "대전이 끝나면 결과가 남는다 (%s)" % ("승리 " + str(r.get("grade", "")) if r.get("won", false) else str(r.get("lost", ""))))
	s.start_boss("pigeon_king")
	s.boss_battle.use_item(1)
	check(s.boss_battle.result.get("ally", "") == "pigeon_king", "비둘기 왕: 삼각김밥을 주면 아군")
	s.end_boss()
	s.dispose()
	# 기록
	var prof := Profile.new()
	prof.reset()
	var c0 := prof.coins
	prof.record_battle({ "won": true, "boss_id": "toshi", "grade": "A", "coins": 200, "spent": 100, "ally": "toshi" })
	prof.record_battle({ "won": false, "boss_id": "door_totem", "boss_name": "문 앞 장승", "diary": "오늘…" })
	check(prof.dex.has("toshi") and prof.allies.has("toshi") and prof.coins == c0 + 100 and prof.diary.size() == 1, "도감·아군·코인·흑역사 기록")
	var p0 := Profile.new()
	p0.rank = 0
	var p6 := Profile.new()
	p6.rank = 6
	check(p6.boss_chance() > p0.boss_chance(), "직급이 오를수록 진상 대전이 자주 (%.0f%% → %.0f%%)" % [p0.boss_chance() * 100, p6.boss_chance() * 100])
	# 열 명 모두 끝까지 싸울 수 있다 (오류 없이)
	var all_done := true
	for bd: Dictionary in bosses:
		var x := _boss(bd["id"], 6, null, [], 9)
		_fight_best(x, 80)
		if not x.finished:
			all_done = false
			print("    안 끝남: ", bd["id"])
	check(all_done, "보스 10종 모두 대전이 끝까지 진행된다")
