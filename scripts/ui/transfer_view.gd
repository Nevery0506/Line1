class_name TransferView
extends Control
## 다른 호선으로 갈아타는 통로 화면.
## 인파가 같은 방향으로 밀려가고, 플레이어(노란 점퍼)도 휩쓸려 앞뒤로 떠밀리며 나아간다.
## 천장 안내판(○호선 갈아타는 곳 →), 바닥 화살표, 계단, 진행 막대.

const PEOPLE_SCALE := 2
const WALL := Color("cfd5dc")
const FLOOR := Color("8d939c")
const TILE := Color("7f858e")

var session: GameSession
var crowd := Crowd.new(77)
var player := Person.new(424242)
var _scroll := 0.0
var _last_t := -1.0
var _key := ""
var _shove_t := 0.0
var _shove_x := 0.0


func _ready() -> void:
	player.is_player = true
	crowd.lanes = 4


func _process(delta: float) -> void:
	if not is_visible_in_tree() or session == null or session.player_state != GameSession.PlayerState.TRANSFER:
		_last_t = -1.0
		return
	var t := session.clock.time_sec
	var dt := 0.0 if _last_t < 0.0 else clampf(t - _last_t, 0.0, 5.0)
	_last_t = t
	var key := "%s>%s" % [session.station_id, session.transfer_to]
	if key != _key:
		_key = key
		_build()
	# 통로가 뒤로 흘러가며(카메라가 플레이어를 따라감) 사람들은 저마다 속도로 밀려간다
	var flow := 26.0
	_scroll += flow * dt
	for p in crowd.people:
		p.anim_t += dt
		p.walk_phase += (flow + p.speed * 0.4) * dt
		p.x -= (flow - p.speed * 1.4) * dt * 0.35
		p.target_x = p.x + 1.0   # 걷는 자세 유지
		if p.x < -20.0:
			p.x += size.x + 40.0
		elif p.x > size.x + 20.0:
			p.x -= size.x + 40.0
	# 플레이어: 가끔 확 떠밀린다
	_shove_t -= delta
	if _shove_t <= 0.0:
		_shove_t = randf_range(0.6, 1.6)
		_shove_x = randf_range(-26.0, 26.0)
	player.anim_t += dt
	player.walk_phase += flow * dt
	player.target_x = player.x + 1.0
	var base_x := size.x * 0.45
	player.x = lerpf(player.x, base_x + _shove_x, clampf(delta * 3.0, 0.0, 1.0))
	player.jostle = 1.5
	queue_redraw()


func _build() -> void:
	crowd.clear()
	var level := session.crowd_level()
	var n := int(lerpf(22.0, 46.0, level))
	for k in n:
		var p := Person.new(crowd.rng.randi(), crowd.rng.randf_range(0.0, size.x), crowd.rng.randi_range(0, 3))
		p.speed = crowd.rng.randf_range(8.0, 22.0)
		p.facing = 1
		p.jostle = crowd.rng.randf_range(0.0, 1.0)
		p.anim_t = crowd.rng.randf() * 3.0
		crowd.people.append(p)
	player.x = size.x * 0.45
	player.lane = 1


func _draw() -> void:
	if session == null or session.player_state != GameSession.PlayerState.TRANSFER:
		return
	var w := size.x
	var h := size.y
	var net := session.network
	var color := net.line_color(session.transfer_to)
	var floor_y := roundf(h * 0.62)
	draw_rect(Rect2(0, 0, w, h), WALL)
	draw_rect(Rect2(0, 0, w, 22), Color("e9ecef"))
	# 천장 조명
	var lx := -fmod(_scroll, 80.0)
	while lx < w:
		draw_rect(Rect2(lx, 6, 40, 3), Color("fffdf0"))
		lx += 80.0
	# 벽의 기둥과 광고판
	var px := -fmod(_scroll * 1.0, 150.0)
	var idx := int(floor(_scroll / 150.0))
	while px < w:
		draw_rect(Rect2(px, 22, 10, floor_y - 22), Color("b8bfc8"))
		var ad := Rect2(px + 30, 40, 80, 46)
		draw_rect(ad, Color("2b2f3a"))
		draw_rect(ad.grow(-3), [Color("e76f51"), Color("2a9d8f"), Color("e9c46a"), Color("8ab17d")][absi(idx) % 4])
		px += 150.0
		idx += 1
	# 계단 (오른쪽 끝에 다가올수록 보인다)
	var prog := session.transfer_progress()
	if prog > 0.7:
		var sx := w * (1.0 - (prog - 0.7) / 0.3 * 0.45)
		for k in 8:
			draw_rect(Rect2(sx + k * 10, floor_y - k * 5, w - sx, 5), Color("a7adb5").darkened(0.04 * k))
	# 바닥 타일과 화살표
	draw_rect(Rect2(0, floor_y, w, h - floor_y), FLOOR)
	var tx := -fmod(_scroll * 1.0, 24.0)
	while tx < w:
		draw_rect(Rect2(tx, floor_y, 1, h - floor_y), TILE)
		tx += 24.0
	var ax := -fmod(_scroll, 90.0)
	while ax < w:
		draw_rect(Rect2(ax, floor_y + 30, 22, 4), color.lightened(0.2))
		draw_colored_polygon(PackedVector2Array([Vector2(ax + 22, floor_y + 26), Vector2(ax + 30, floor_y + 32), Vector2(ax + 22, floor_y + 38)]), color.lightened(0.2))
		ax += 90.0
	# 안내판
	var font := get_theme_default_font()
	var sign := Rect2(w * 0.5 - 110, 26, 220, 20)
	draw_rect(sign, Color("1b1f27"))
	draw_rect(Rect2(sign.position.x + 4, sign.position.y + 3, 14, 14), color)
	draw_string(font, Vector2(sign.position.x + 4, sign.position.y + 15), net.line_of(session.transfer_to), HORIZONTAL_ALIGNMENT_CENTER, 14, 12, Color.WHITE)
	draw_string(font, Vector2(sign.position.x + 22, sign.position.y + 15), "%s호선 갈아타는 곳 →" % net.line_of(session.transfer_to), HORIZONTAL_ALIGNMENT_LEFT, 190, 12, Color.WHITE)
	# 사람들 (뒷줄부터), 플레이어는 사람들 사이에
	var ps := PEOPLE_SCALE
	var list := crowd.sorted_for_draw()
	for p in list:
		if p.lane >= 1:
			p.draw(self, Vector2(p.x, floor_y + 44 - p.lane * 8), false, ps)
	player.draw(self, Vector2(player.x, floor_y + 44 - 8), false, ps)
	for p in list:
		if p.lane < 1:
			p.draw(self, Vector2(p.x, floor_y + 44), false, ps)
	# 진행
	var bar := Rect2(w * 0.5 - 120, h - 30, 240, 6)
	draw_rect(bar, Color("1b1f27"))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * prog, bar.size.y)), color)
	var left := maxf(0.0, session.transfer_until - session.clock.time_sec)
	draw_string(font, Vector2(0, h - 36), "환승 중… 인파에 떠밀려 가는 중 (약 %d분 %02d초 남음)" % [int(left) / 60, int(left) % 60],
			HORIZONTAL_ALIGNMENT_CENTER, w, 12, Color("1b1f27"))
