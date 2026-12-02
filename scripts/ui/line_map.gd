class_name LineMap
extends Control
## 화면 위쪽 "내 진행 방향" 열차 위치 정보.
##   지나온 역 2개(흐리게) ─ 현재 역 ─ 앞으로 5개 역
##   (위에서부터: 열차 이름표 / 급행 줄 / 완행 줄 / 노선과 역 / 역 이름)
## - 내가 가는 방향의 열차만 표시 (완행·급행 모두). 내 앞/뒤 열차를 한눈에 본다.
## - 분기역에서는 목적지 쪽 노선을 따라간다 (열차에 타고 있으면 그 열차의 경로).
## - 내 열차는 노란색으로 깜빡이고, 승강장에 있으면 현재 역에 내 위치 표시.

const SMALL_FONT := preload("res://assets/fonts/Galmuri9.ttf")
const SMALL := 10
const BEHIND := 2
const AHEAD := 5

const BG := Color("10141c")
const LINE := Color("0052a4")
const LINE_LIGHT := Color("3b78c4")
const LINE_DIM := Color("1d3557")
const DOT := Color("dfe6f0")
const LABEL := Color("c3cdd9")
const LABEL_DIM := Color("5f6b7a")
const LOCAL_TRAIN := Color("ffb000")
const EXPRESS_TRAIN := Color("c77dff")   ## 급행: 보라
const LIMITED_TRAIN := Color("ff4d5e")   ## 특급: 빨강 (급행 줄에 함께)
const HELD_TRAIN := Color("ff2a2a")      ## 장애·간격 조정으로 역에 묶인 열차: 빨강 깜빡임
const ME := Color("f2c230")
const GOAL := Color("3dff6e")

const PAD_X := 26.0
const LINE_Y := 30.0
const EXPRESS_LANE := 8.0  ## 급행은 완행 위 한 줄 (실제로도 급행선을 따로 달리는 구간이 많다)

var session: GameSession
var _blink := 0.0


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_blink += delta
		queue_redraw()


## 표시할 역 목록(진행 방향 순서)과 현재 역의 위치.
## 반환: { "stations": PackedStringArray, "current": int, "direction": int }
func build_strip() -> Dictionary:
	var net := session.network
	var dir := session.direction
	var anchor := session.station_id
	var ahead := PackedStringArray()

	var tr := session.train
	if tr != null:
		dir = tr.direction
		var pos := tr.position_at(session.clock.time_sec)
		var ai: int = pos.get("a", tr.status_at(session.clock.time_sec)["index"])
		anchor = tr.station_at(ai)
		for i in range(ai + 1, tr.stops.size()):
			ahead.append(tr.station_at(i))
	else:
		# 목적지가 이 방향에 있으면 목적지 경로를 따라간다
		var path := net.find_path(anchor, session.destination_id)
		if path.size() > 1 and net.next_stations(anchor, dir).has(path[1]):
			for k in range(1, path.size()):
				var prev := path[k - 1]
				if not net.next_stations(prev, dir).has(path[k]):
					break
				ahead.append(path[k])
	# 모자라면 같은 방향으로 계속 이어 붙인다
	var last := anchor if ahead.is_empty() else ahead[ahead.size() - 1]
	while ahead.size() < AHEAD:
		var nexts := net.next_stations(last, dir)
		if nexts.is_empty():
			break
		last = nexts[0]
		ahead.append(last)
	if ahead.size() > AHEAD:
		ahead = ahead.slice(0, AHEAD)

	# 지나온 역
	var behind := PackedStringArray()
	var back := Train.Dir.UP if dir == Train.Dir.DOWN else Train.Dir.DOWN
	var cur := anchor
	if tr != null:
		var ai2 := tr.index_of(anchor)
		for i in range(ai2 - 1, maxi(-1, ai2 - 1 - BEHIND), -1):
			behind.append(tr.station_at(i))
		if not behind.is_empty():
			cur = behind[behind.size() - 1]
	while behind.size() < BEHIND:
		var prevs := net.next_stations(cur, back)
		if prevs.is_empty():
			break
		cur = prevs[0]
		behind.append(cur)
	behind.reverse()

	var stations := behind.duplicate()
	stations.append(anchor)
	stations.append_array(ahead)
	return { "stations": stations, "current": behind.size(), "direction": dir }


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	if session == null:
		return
	var net := session.network
	var t := session.clock.time_sec
	var strip := build_strip()
	var stations: PackedStringArray = strip["stations"]
	var current: int = strip["current"]
	var dir: int = strip["direction"]
	if stations.size() < 2:
		return
	var dx := (size.x - PAD_X * 2.0) / float(stations.size() - 1)
	var xs := PackedFloat32Array()
	var index := {}
	for k in stations.size():
		xs.append(roundf(PAD_X + k * dx))
		index[stations[k]] = k

	# 선: 지나온 구간은 어둡게
	for k in range(stations.size() - 1):
		var c := LINE_DIM if k < current else LINE
		draw_rect(Rect2(xs[k], LINE_Y - 1, xs[k + 1] - xs[k], 3), c)
		if k >= current:
			draw_rect(Rect2(xs[k], LINE_Y, xs[k + 1] - xs[k], 1), LINE_LIGHT)
	# 진행 방향 화살표
	var ax := xs[xs.size() - 1] + 6
	draw_colored_polygon(PackedVector2Array([Vector2(ax, LINE_Y - 4), Vector2(ax + 6, LINE_Y + 0.5), Vector2(ax, LINE_Y + 5)]), LINE_LIGHT)

	# 역
	var mine := session.train
	var font := get_theme_default_font()
	for k in stations.size():
		var sid := stations[k]
		var passed := k < current
		var skipped := mine != null and mine.index_of(sid) >= 0 and not mine.stops_at_index(mine.index_of(sid))
		var col := LABEL_DIM if passed or skipped else LABEL
		if sid == session.destination_id:
			col = GOAL
		if k == current:
			col = ME
		var r := 3.0 if not skipped else 2.0
		draw_circle(Vector2(xs[k], LINE_Y + 0.5), r, col if not skipped else LABEL_DIM)
		if not skipped:
			draw_circle(Vector2(xs[k], LINE_Y + 0.5), r - 1.5, BG)
		draw_string(font, Vector2(xs[k] - dx * 0.5, LINE_Y + 17), net.station_name(sid),
				HORIZONTAL_ALIGNMENT_CENTER, dx, 12, col)
		if sid == session.destination_id:
			draw_rect(Rect2(xs[k], LINE_Y - 12, 1, 9), GOAL)
			draw_rect(Rect2(xs[k] + 1, LINE_Y - 12, 5, 3), GOAL)

	# 같은 방향 열차 (완행·급행)
	var tags: Array[Rect2] = []
	var on := fmod(_blink, 0.6) < 0.4
	var items: Array[Dictionary] = []
	for tr in session.scheduler.trains:
		if tr.direction != dir:
			continue
		var pos := tr.position_at(t)
		if pos.is_empty():
			continue
		var sa := tr.station_at(pos["a"])
		var sb := tr.station_at(pos["b"])
		if not index.has(sa) or not index.has(sb):
			continue
		var ka: int = index[sa]
		var kb: int = index[sb]
		if kb != ka and kb != ka + 1:
			continue
		var x := lerpf(xs[ka], xs[kb], smoothstep(0.0, 1.0, pos["f"]))
		items.append({ "train": tr, "x": roundf(x) })
	# 이름표 자리는 내 열차 → 급행 → 완행 순으로 차지하고, 그리기는 내 열차를 맨 위에
	var label_order: Array[Dictionary] = items.duplicate()
	label_order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _label_rank(a["train"], mine) < _label_rank(b["train"], mine))
	var shown := {}
	for it in label_order:
		var tr: Train = it["train"]
		var tag := _tag_rect(tr, it["x"], tr == mine)
		var free := true
		for u in tags:
			if u.grow(2.0).intersects(tag):
				free = false
				break
		if free:
			tags.append(tag)
			shown[tr.id] = tag
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["train"] != mine and b["train"] == mine)
	for it in items:
		var tr: Train = it["train"]
		var x: float = it["x"]
		var is_me := tr == mine
		var c := EXPRESS_TRAIN if tr.is_express() else LOCAL_TRAIN
		if tr.is_limited():
			c = LIMITED_TRAIN
		if not tr.held_at(t).is_empty():
			c = HELD_TRAIN if on else Color("5a0000")
		if is_me:
			c = ME if on else Color.WHITE
		var lane := EXPRESS_LANE if (tr.is_express() or tr.is_limited()) else 0.0
		var body := Rect2(x - 6, LINE_Y - 7 - lane, 12, 5)
		draw_rect(body.grow(1), Color.BLACK)
		draw_rect(body, c)
		draw_rect(Rect2(x + 4, body.position.y + 1, 2, 2), Color.BLACK)  # 진행 방향(앞) 창
		if shown.has(tr.id):
			var tag: Rect2 = shown[tr.id]
			draw_string(SMALL_FONT, Vector2(tag.position.x, tag.end.y - 1), _tag_text(tr, is_me),
					HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, ME if is_me else c)

	# 승강장에 있는 나
	if mine == null and session.player_state == GameSession.PlayerState.ON_PLATFORM and on:
		var px := xs[current]
		draw_rect(Rect2(px - 2, LINE_Y + 4, 5, 3), ME)


## 이름표 우선순위: 내 열차 → 급행 → 완행
static func _label_rank(tr: Train, mine: Train) -> int:
	if tr == mine:
		return 0
	return 1 if (tr.is_express() or tr.is_limited()) else 2


func _tag_text(tr: Train, is_me: bool) -> String:
	return ("나 · " if is_me else "") + _short_name(tr)


func _tag_rect(tr: Train, x: float, is_me: bool) -> Rect2:
	var tw := SMALL_FONT.get_string_size(_tag_text(tr, is_me), HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x
	return Rect2(clampf(roundf(x - tw * 0.5), 1.0, size.x - tw - 1.0), 1, tw, 10)


## "급행 동인천", "인천", "광명"
static func _short_name(tr: Train) -> String:
	var k := tr.service.kind_label()
	return tr.dest_label if k.is_empty() else "%s %s" % [k, tr.dest_label]
