extends SceneTree
## 임시 점검: 실제 화면을 띄운 채 여러 출근길을 자동으로 플레이하며 오류·화면을 확인 (커밋하지 않음)
var out := "/tmp/claude-0/-home-user-Line1/7eb3c2ec-14ca-560d-b7a7-907978fcd997/scratchpad/soak/"
var game: Node
var _cache: Dictionary = {}
var shots := 0

func _shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + name + ".png")
	shots += 1

func _key(m: Node, k: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = true
	m._unhandled_input(ev)

func _plan(s: GameSession, pl: RoutePlanner, dir: int) -> Dictionary:
	var key := "%s|%d|%d|%d" % [s.station_id, dir, s.player_state, s.train.id if s.train != null else -1]
	var stale := false
	if _cache.has("plan"):
		var legs: Array = _cache["plan"]["legs"]
		if not legs.is_empty() and legs[0].has("train"):
			stale = (legs[0]["train"] as Train).dep(legs[0]["from_index"]) < s.clock.time_sec
	if stale or _cache.get("key", "") != key or s.clock.time_sec - float(_cache.get("t", -INF)) >= 20.0:
		var plat := s.platform
		if s.train != null:
			plat = s.train.platform_at(s.train.status_at(s.clock.time_sec)["index"])
		_cache = { "key": key, "t": s.clock.time_sec, "plan": pl.plan(s.station_id, dir, s.clock.time_sec, s.destination_id, plat) }
	return _cache["plan"]

func _drive(s: GameSession, pl: RoutePlanner, m: Node) -> void:
	var v: BossBattleView = m.boss_view
	if v.visible:
		match v.mode:
			BossBattleView.Mode.MENU:
				v.handle_key([KEY_1, KEY_3, KEY_2][randi() % 3])
			BossBattleView.Mode.SKILLS:
				v.handle_key(KEY_1 + randi() % v.battle.skills().size())
			BossBattleView.Mode.ITEMS:
				v.handle_key(KEY_Z)
				v.handle_key(KEY_ESCAPE)
			BossBattleView.Mode.QUIZ:
				v.handle_key(KEY_1)
			BossBattleView.Mode.TALK:
				v._end_talk(randf() < 0.6)
			BossBattleView.Mode.RESULT:
				v._result_t = 2.0
				v.handle_key(KEY_ENTER)
			_:
				v.handle_key(KEY_SPACE)
		return
	if s.has_active_event():
		_key(m, KEY_1)
		return
	if not s.squeeze.is_empty():
		_key(m, KEY_E)
		_key(m, KEY_E)
		return
	if not s.drowsy_prompt.is_empty():
		s.drowsy_press(s.drowsy_prompt["key"])
		return
	if s.player_state == GameSession.PlayerState.ON_TRAIN:
		if s.can_alight():
			var legs: Array = _plan(s, pl, s.train.direction)["legs"]
			if s.station_id == s.destination_id or legs.is_empty() or legs[0].get("train") != s.train:
				s.alight()
		return
	if s.player_state != GameSession.PlayerState.ON_PLATFORM:
		return
	var legs: Array = _plan(s, pl, s.direction)["legs"]
	if legs.is_empty():
		return
	if legs[0].get("transfer", false):
		var dir := Train.Dir.DOWN
		if legs.size() > 1 and legs[1].has("train"):
			dir = (legs[1]["train"] as Train).direction
		s.start_transfer(legs[0]["to_station"], dir)
		return
	var tr: Train = legs[0]["train"]
	var need := tr.platform_at(int(legs[0]["from_index"]))
	if tr.direction != s.direction or (s.network.platform_count(s.station_id) > 1 and need != s.platform):
		s.move_platform(tr.direction, need)
	elif s.boardable_trains().has(tr):
		s.board(tr)

func _run(name: String, start: Callable, frames: int = 2600) -> void:
	_cache = {}
	start.call()
	change_scene_to_file("res://scenes/main.tscn")
	await create_timer(0.4).timeout
	var m: Node = current_scene
	var s: GameSession = game.session
	var pl := RoutePlanner.new(s.scheduler)
	var seen := {}
	var f := 0
	while f < frames and not s.is_finished():
		f += 1
		_drive(s, pl, m)
		if not s.is_finished() and s.boss_battle == null:
			s.advance_game_time(2.0)
			s.skip_sleep()
		if f == 40 and s.difficulty == "hard" and s.scheduler.closures.is_empty() and s.player_state != GameSession.PlayerState.TRANSFER:
			s.trigger_section_closure()
			_key(m, KEY_TAB)
			_key(m, KEY_3)
			await create_timer(0.3).timeout
			await _shot(name + "_closure_map")
			_key(m, KEY_1)
			await create_timer(0.2).timeout
			await _shot(name + "_closure_delay")
			_key(m, KEY_TAB)
		# 화면 기능 두루 건드리기
		if f % 400 == 100:
			_key(m, KEY_TAB)
			for k in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_3]:
				_key(m, k)
				await process_frame
			var lm: PhoneLineMap = m.phone._line_map
			lm.click(lm.strip_point(s.destination_id))
			await process_frame
			lm.cycle_line(1)
			await process_frame
			if not seen.has("phone"):
				seen["phone"] = true
				await _shot(name + "_phone")
			_key(m, KEY_TAB)
		if f % 300 == 150:
			_key(m, KEY_Z)
			_key(m, KEY_X)
		if s.player_state == GameSession.PlayerState.ON_TRAIN and f % 200 == 50:
			m.train_view.move_player(1.0 if (f / 200) % 2 == 0 else -1.0, 0.5)
		if s.seated and f % 500 == 250:
			s.start_seat_annoy()
		var st := s.player_state
		var tag: String = ["platform", "train", "finished", "transfer"][st]
		if not seen.has(tag) and st != GameSession.PlayerState.FINISHED:
			seen[tag] = true
			await create_timer(0.5).timeout
			await _shot("%s_%s" % [name, tag])
		await process_frame
	await create_timer(0.3).timeout
	await _shot(name + "_end")
	print("[%s] %s · %s · frames %d · %s" % [name, "성공" if s.success else ("진행중" if not s.is_finished() else "실패"), s.finish_reason, f, s.mission.get("title", "")])

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	game = root.get_node("Game")
	var pr: Profile = game.profile
	pr.path = "user://soak_profile.cfg"
	pr.reset()
	pr.coins = 99999
	for id in ["coffee", "gimbap", "garlic", "earphone", "zap"]:
		pr.buy(id)
	pr.slots = ["coffee", "garlic", "earphone"]
	pr.rank = 6
	# 화면들
	for sc in ["res://scenes/title.tscn", "res://scenes/prep.tscn", "res://scenes/lab.tscn"]:
		change_scene_to_file(sc)
		await create_timer(0.4).timeout
		await _shot(sc.get_file().get_basename())
	change_scene_to_file("res://scenes/title.tscn")
	await create_timer(0.3).timeout
	current_scene._show_page(current_scene.settings_page)
	await _shot("title_settings")
	change_scene_to_file("res://scenes/prep.tscn")
	await create_timer(0.3).timeout
	current_scene._open_shop()
	await _shot("prep_shop")
	# 플레이
	for i in game.missions.size():
		await _run("m%d" % (i + 1), func() -> void: game.start_mission(i, 100 + i))
	await _run("career", func() -> void: game.start_today())
	await _run("career2", func() -> void:
		pr.day += 1
		game.start_today())
	for bid in ["toshi", "speaker_grandpa", "bag_guardian", "shoulder_king", "door_totem", "line_cutter", "perfume_bomber", "debater", "pigeon_king", "crowded_train"]:
		await _run("boss_" + bid, func() -> void: game.start_lab_boss(bid, 4), 300)
	await _run("lab_l9", func() -> void: game.start_custom("l9_gaehwa", Train.Dir.DOWN, "l9_vhs", "08:00", "hard"))
	await _run("lab_l2inner", func() -> void: game.start_custom("l2_cityhall", Train.Dir.UP, "l2_sindorim", "18:00", "normal"))
	await _run("lab_north", func() -> void: game.start_custom("yeoncheon", Train.Dir.DOWN, "l2_gangnam", "06:30", "easy"), 4000)
	await _run("hardcore", func() -> void: game.start_hardcore())
	print("shots ", shots)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pr.path))
	quit()
