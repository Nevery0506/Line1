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
	check(_net.services.size() == 6, "운행계통 6개 로드")
	check(_net.next_stations("guro", Train.Dir.DOWN).size() == 2, "구로는 하행 분기역 (구일 / 가산디지털단지)")
	check(_net.direction_label("guro", Train.Dir.DOWN) == "인천·천안 방면", "구로 하행 방면 표시")
	check(_net.direction_label("geumcheon", Train.Dir.DOWN) == "천안·광명 방면", "금천구청 하행 방면 표시")
	check(_net.station_call("seoul") == "서울역" and _net.station_call("guro") == "구로역", "역 호칭")


func _test_routes_and_stops() -> void:
	print("[운행계통]")
	var local := _net.find_service("L_INCHEON")
	var express := _net.find_service("E_DONGINCHEON")
	var cheonan := _net.find_service("E_CHEONAN")
	check(local.route[0] == "seoul" and local.route[local.route.size() - 1] == "incheon", "인천 완행 경로: 서울역 → 인천")
	check(local.route.has("guil") and not local.route.has("gasan"), "인천 완행은 경인선으로 간다")
	check(local.stops_at("singil"), "완행은 신길 정차")
	check(not express.stops_at("singil") and express.stops_at("bupyeong"), "동인천 급행: 신길 통과, 부평 정차")
	check(not express.route.has("seoul"), "동인천 급행은 서울역에 오지 않는다")
	check(cheonan.route.has("seoksu") and not cheonan.stops_at("seoksu"), "천안 급행: 석수 통과")
	var up := local.route_for(Train.Dir.UP)
	check(up[0] == "incheon" and up[up.size() - 1] == "seoul", "상행은 경로가 뒤집힌다")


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

	var arrivals := [0]
	sch.train_arrived.connect(func(_tr: Train, _i: int) -> void: arrivals[0] += 1)
	sch.sync_to(t)
	sch.update(t, t + 600.0)
	check(arrivals[0] > 0, "10분 동안 도착 신호 %d회" % arrivals[0])


func _test_delay() -> void:
	print("[지연]")
	var sch := TrainScheduler.new(_net)
	sch.build(GameClock.parse_hhmm("08:00"), GameClock.parse_hhmm("08:00"))
	var tr: Train = sch.trains[0]
	var mid := tr.dep(0) + 10.0
	var arr_before := tr.arr(3)
	var dep0_before := tr.dep(0)
	tr.delay_from(mid, 120.0)
	check(is_equal_approx(tr.arr(3), arr_before + 120.0), "이후 도착 시각이 지연된다")
	check(is_equal_approx(tr.dep(0), dep0_before), "이미 지난 출발 시각은 그대로")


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
	for m: Dictionary in data["missions"]:
		var s := GameSession.new()
		s.setup(_net, no_villains, m, 1)
		var planner := RoutePlanner.new(s.scheduler)
		var plan := planner.plan(s.station_id, s.direction, s.clock.time_sec, s.destination_id)
		var margin := s.deadline_sec - float(plan["arrival"])
		var steps := 0
		while not s.is_finished() and steps < 100000:
			_autopilot(s, planner)
			s.advance_game_time(1.0)
			steps += 1
		check(s.success, "%s: 최적 경로 여유 %s, 환승 %d회 → %s" % [
			m["title"], GameClock.format_duration(margin), maxi(0, (plan["legs"] as Array).size() - 1), s.finish_reason])


func _autopilot(s: GameSession, planner: RoutePlanner) -> void:
	if s.player_state == GameSession.PlayerState.ON_TRAIN:
		if s.can_alight():
			var plan := planner.plan(s.station_id, s.train.direction, s.clock.time_sec, s.destination_id)
			var legs: Array = plan["legs"]
			# 지금 타고 있는 열차로 계속 가는 게 최선이 아니면 내린다
			if s.station_id == s.destination_id or legs.is_empty() or legs[0]["train"] != s.train:
				s.alight()
		return
	if s.player_state != GameSession.PlayerState.ON_PLATFORM:
		return
	var plan := planner.plan(s.station_id, s.direction, s.clock.time_sec, s.destination_id)
	var legs: Array = plan["legs"]
	if legs.is_empty():
		return
	var tr: Train = legs[0]["train"]
	if tr.direction != s.direction:
		s.switch_platform()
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


func _test_scenes_load() -> void:
	print("[씬]")
	for path in ["res://scenes/title.tscn", "res://scenes/main.tscn"]:
		var ps: PackedScene = load(path)
		check(ps != null and ps.can_instantiate(), "%s 로드" % path)
		if ps != null:
			var node := ps.instantiate()
			check(node != null, "%s 인스턴스화" % path)
			node.free()
