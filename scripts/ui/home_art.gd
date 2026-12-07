class_name HomeArt
extends RefCounted
## 출근 준비 화면의 집 그림. 직급이 오를수록 집이 좋아진다.
##   인턴 고시원 → 사원 원룸 → 주임 오피스텔 → 대리 투룸 빌라 → 과장 아파트 → 차장 한강 뷰 아파트 → 부장 펜트하우스
## 모든 집에서 주인공은 같은 자리(room.x + 220, 바닥)에 선다.

const HOMES := ["고시원", "원룸", "오피스텔", "투룸 빌라", "아파트", "한강 뷰 아파트", "펜트하우스"]
const CAPTIONS := [
	"3평 고시원… 오늘도 지옥철이 기다린다",
	"오늘도 지옥철이 기다린다…",
	"오피스텔로 이사했지만 지옥철은 그대로…",
	"방이 두 개! 그래도 출근은 지옥철로…",
	"내 집 마련! 대출 갚으려면 오늘도 출근…",
	"한강이 보이는 집. 출근길은 여전히 지옥철",
	"펜트하우스에 살아도 출근은 지옥철로…",
]


static func home_name(rank: int) -> String:
	return HOMES[clampi(rank, 0, HOMES.size() - 1)]


static func caption(rank: int) -> String:
	return CAPTIONS[clampi(rank, 0, CAPTIONS.size() - 1)]


## room 안에 직급에 맞는 집을 그린다. 바닥 높이를 돌려준다 (주인공을 세울 곳).
static func draw_home(ci: CanvasItem, room: Rect2, rank: int, t: float) -> float:
	var floor_y := room.end.y - 60.0
	match clampi(rank, 0, HOMES.size() - 1):
		0:
			_gosiwon(ci, room, floor_y, t)
		1:
			_oneroom(ci, room, floor_y, t)
		2:
			_officetel(ci, room, floor_y, t)
		3:
			_villa(ci, room, floor_y, t)
		4:
			_apartment(ci, room, floor_y, t)
		5:
			_riverview(ci, room, floor_y, t)
		_:
			_penthouse(ci, room, floor_y, t)
	return floor_y


## 이사한 날: 바닥에 이삿짐 상자
static func draw_boxes(ci: CanvasItem, room: Rect2, floor_y: float) -> void:
	var x := room.position.x + 150.0
	for k in 3:
		var w := 26.0 - k * 3.0
		var h := 20.0 - k * 2.0
		var r := Rect2(x + k * 4.0, floor_y - h - k * 18.0 + (0.0 if k == 0 else 2.0), w, h)
		if k > 0:
			r.position.y = floor_y - 20.0 - (k * 16.0)
		ci.draw_rect(r, Color("c49a63"))
		ci.draw_rect(Rect2(r.position.x, r.position.y + r.size.y * 0.45, r.size.x, 2), Color("a87e4c"))
		ci.draw_rect(Rect2(r.position.x + r.size.x * 0.5 - 1, r.position.y, 2, r.size.y * 0.5), Color("e8d9b0"))


# ── 공통 조각 ──────────────────────────────────────────────

static func _walls(ci: CanvasItem, room: Rect2, floor_y: float, wall: Color, floor_c: Color, plank: Color, plank_w: int = 24) -> void:
	ci.draw_rect(Rect2(room.position, Vector2(room.size.x, floor_y - room.position.y)), wall)
	ci.draw_rect(Rect2(room.position.x, floor_y, room.size.x, room.end.y - floor_y), floor_c)
	for k in range(int(room.position.x), int(room.end.x), plank_w):
		ci.draw_rect(Rect2(k, floor_y, 1, room.end.y - floor_y), plank)
	ci.draw_rect(Rect2(room.position.x, floor_y - 3, room.size.x, 3), wall.darkened(0.25))   # 걸레받이


static func _clock(ci: CanvasItem, c: Vector2, t: float, r: float = 15.0, face: Color = Color("f5f5f0")) -> void:
	ci.draw_circle(c, r, face)
	ci.draw_arc(c, r, 0, TAU, 24, Color("333333"), 2)
	ci.draw_line(c, c + Vector2(0, -r * 0.66), Color("222222"), 2)
	var a := t * 2.0
	ci.draw_line(c, c + Vector2(sin(a), -cos(a)) * r * 0.8, Color("d7263d"), 1)


static func _sky(t: float) -> Color:
	return Color("1b2540").lerp(Color("f2a65a"), 0.55 + 0.05 * sin(t * 0.5))


static func _frame(ci: CanvasItem, win: Rect2, c: Color = Color("e8e2d4"), mullions: int = 1) -> void:
	ci.draw_rect(Rect2(win.position.x - 3, win.position.y - 3, win.size.x + 6, 3), c)
	ci.draw_rect(Rect2(win.position.x - 3, win.end.y, win.size.x + 6, 4), c)
	ci.draw_rect(Rect2(win.position.x - 3, win.position.y, 3, win.size.y), c)
	ci.draw_rect(Rect2(win.end.x, win.position.y, 3, win.size.y), c)
	for k in range(1, mullions + 1):
		ci.draw_rect(Rect2(win.position.x + win.size.x * k / (mullions + 1) - 1, win.position.y, 2, win.size.y), c)


## 창밖 도시: 건물 높이는 정해진 무늬로 (깜빡이지 않게)
static func _city(ci: CanvasItem, win: Rect2, n: int, min_h: float, max_h: float, col: Color, lit: float, t: float) -> void:
	var w := win.size.x / float(n)
	for k in n:
		var bh := min_h + float((k * 37 + 11) % 23) / 22.0 * (max_h - min_h)
		var b := Rect2(win.position.x + k * w, win.end.y - bh, w - 2.0, bh)
		ci.draw_rect(b, col)
		if lit <= 0.0:
			continue
		for yy in range(int(b.position.y) + 4, int(b.end.y) - 3, 6):
			for xx in range(int(b.position.x) + 2, int(b.end.x) - 2, 5):
				var h := (xx * 31 + yy * 17) % 7
				if float(h) / 7.0 < lit:
					var on := 0.75 + 0.25 * sin(t * 0.7 + float(h))
					ci.draw_rect(Rect2(xx, yy, 2, 3), Color("ffd27a") * Color(1, 1, 1, on))


static func _plant(ci: CanvasItem, base: Vector2, h: float) -> void:
	ci.draw_rect(Rect2(base.x - 7, base.y - 12, 14, 12), Color("b35c3a"))
	for k in 5:
		var a := -PI * 0.5 + (k - 2) * 0.45
		var tip := base + Vector2(0, -12) + Vector2(cos(a), sin(a)) * h
		ci.draw_line(base + Vector2(0, -12), tip, Color("3f8f4a"), 3)
		ci.draw_circle(tip, 3, Color("4ea85a"))


static func _door(ci: CanvasItem, x: float, floor_y: float, col: Color) -> void:
	ci.draw_rect(Rect2(x, floor_y - 96, 40, 96), col)
	ci.draw_rect(Rect2(x, floor_y - 96, 40, 2), col.darkened(0.3))
	ci.draw_circle(Vector2(x + 34, floor_y - 48), 2, Color("e0c060"))


# ── 직급별 집 ──────────────────────────────────────────────

## 인턴: 고시원. 좁은 방(양옆이 어둡다), 작은 창 너머 옆 건물 벽, 좁은 침대, 접이식 책상에 컵라면, 깜빡이는 형광등
static func _gosiwon(ci: CanvasItem, room: Rect2, floor_y: float, t: float) -> void:
	ci.draw_rect(room, Color("1a1c20"))
	var r := Rect2(room.position.x + 40, room.position.y, room.size.x - 60, room.size.y)
	_walls(ci, r, floor_y, Color("b9bba6"), Color("8a8270"), Color("7a7262"), 18)
	# 형광등 (가끔 깜빡)
	var flick := 1.0 if fmod(t, 7.0) > 0.25 else 0.4
	ci.draw_rect(Rect2(r.position.x + 70, r.position.y + 6, 60, 4), Color("f4f7e8") * Color(1, 1, 1, flick))
	# 작은 창: 손 뻗으면 닿을 옆 건물 벽
	var win := Rect2(r.position.x + 14, r.position.y + 34, 44, 32)
	_frame(ci, win, Color("d8d8cc"))
	ci.draw_rect(win, Color("6b5a4c"))
	for yy in range(int(win.position.y) + 3, int(win.end.y), 6):
		ci.draw_rect(Rect2(win.position.x, yy, win.size.x, 1), Color("57483c"))
	ci.draw_rect(Rect2(win.position.x + win.size.x * 0.5 - 1, win.position.y, 2, win.size.y), Color("d8d8cc"))
	# 침대 위 선반
	ci.draw_rect(Rect2(r.position.x + 6, r.position.y + 84, 70, 4), Color("8b6b4a"))
	ci.draw_rect(Rect2(r.position.x + 12, r.position.y + 70, 8, 14), Color("c0392b"))
	ci.draw_rect(Rect2(r.position.x + 22, r.position.y + 72, 6, 12), Color("2e86c1"))
	# 좁은 침대
	ci.draw_rect(Rect2(r.position.x + 4, floor_y - 26, 86, 26), Color("6d7b8a"))
	ci.draw_rect(Rect2(r.position.x + 4, floor_y - 33, 22, 10), Color("e8e8e0"))
	# 접이식 책상과 컵라면
	var dx := r.position.x + 98
	ci.draw_rect(Rect2(dx, floor_y - 26, 46, 4), Color("a0a4a8"))
	ci.draw_line(Vector2(dx + 6, floor_y - 22), Vector2(dx + 38, floor_y), Color("7a7e82"), 2)
	ci.draw_line(Vector2(dx + 38, floor_y - 22), Vector2(dx + 6, floor_y), Color("7a7e82"), 2)
	ci.draw_rect(Rect2(dx + 14, floor_y - 36, 14, 10), Color("f2efe6"))
	ci.draw_rect(Rect2(dx + 14, floor_y - 36, 14, 3), Color("d7263d"))
	var steam := fmod(t * 6.0, 8.0)
	ci.draw_line(Vector2(dx + 20, floor_y - 38 - steam), Vector2(dx + 22, floor_y - 44 - steam), Color(1, 1, 1, 0.5), 1)
	_clock(ci, Vector2(r.end.x - 70, r.position.y + 44), t, 11.0)
	_door(ci, r.end.x - 44, floor_y, Color("7d7d72"))


## 사원: 원룸 (예전 자취방 그대로)
static func _oneroom(ci: CanvasItem, room: Rect2, floor_y: float, t: float) -> void:
	_walls(ci, room, floor_y, Color("c9b89a"), Color("7a5c3e"), Color("6a4f35"))
	var win := Rect2(room.position.x + 20, room.position.y + 26, 110, 70)
	ci.draw_rect(win.grow(3), Color("e8e2d4"))
	ci.draw_rect(win, _sky(t))
	for k in 6:
		var bh := 14.0 + float((k * 37) % 23)
		ci.draw_rect(Rect2(win.position.x + k * 19, win.end.y - bh, 16, bh), Color("2b2f3a"))
	ci.draw_rect(Rect2(win.position.x + win.size.x * 0.5 - 1, win.position.y, 2, win.size.y), Color("e8e2d4"))
	_clock(ci, Vector2(room.end.x - 46, room.position.y + 44), t)
	ci.draw_rect(Rect2(room.position.x + 12, floor_y - 30, 120, 30), Color("4a6fa5"))
	ci.draw_rect(Rect2(room.position.x + 12, floor_y - 38, 26, 12), Color("f0f0f0"))
	ci.draw_rect(Rect2(room.position.x + 40, floor_y - 34, 92, 8), Color("5b80b8"))
	var desk_x := room.end.x - 110
	ci.draw_rect(Rect2(desk_x, floor_y - 34, 96, 6), Color("8b6b4a"))
	ci.draw_rect(Rect2(desk_x + 4, floor_y - 28, 4, 28), Color("6e5338"))
	ci.draw_rect(Rect2(desk_x + 88, floor_y - 28, 4, 28), Color("6e5338"))
	ci.draw_rect(Rect2(desk_x + 30, floor_y - 52, 36, 18), Color("2a2d34"))
	ci.draw_rect(Rect2(desk_x + 33, floor_y - 49, 30, 12), Color("3d6fb6").lightened(0.2 * (0.5 + 0.5 * sin(t * 3.0))))
	_door(ci, room.position.x + 150, floor_y, Color("6b4a32"))


## 주임: 오피스텔. 밝은 벽, 타일 바닥, 큰 창 너머 도시, 2인 소파, 붙박이 주방
static func _officetel(ci: CanvasItem, room: Rect2, floor_y: float, t: float) -> void:
	_walls(ci, room, floor_y, Color("dcd8d0"), Color("b9b3a8"), Color("a69f93"), 28)
	for yy in [floor_y + 20.0, floor_y + 40.0]:
		ci.draw_rect(Rect2(room.position.x, yy, room.size.x, 1), Color("a69f93"))
	var win := Rect2(room.position.x + 16, room.position.y + 22, 132, 82)
	_frame(ci, win, Color("f0f0ee"), 2)
	ci.draw_rect(win, _sky(t))
	_city(ci, win, 8, 22.0, 60.0, Color("2b2f3a"), 0.15, t)
	_frame(ci, win, Color("f0f0ee"), 2)
	# 붙박이 주방 (오른쪽 벽)
	var kx := room.end.x - 92
	ci.draw_rect(Rect2(kx, room.position.y + 30, 84, 30), Color("f4f4f2"))
	ci.draw_rect(Rect2(kx, room.position.y + 59, 84, 1), Color("c8c8c4"))
	ci.draw_rect(Rect2(kx, floor_y - 40, 84, 40), Color("f4f4f2"))
	ci.draw_rect(Rect2(kx, floor_y - 42, 84, 3), Color("3a3d44"))
	ci.draw_rect(Rect2(kx + 8, floor_y - 41, 22, 2), Color("8a8f99"))   # 개수대
	ci.draw_rect(Rect2(kx + 48, floor_y - 42, 26, 2), Color("15171b"))  # 인덕션
	for k in 3:
		ci.draw_rect(Rect2(kx + 4 + k * 27, floor_y - 34, 24, 30), Color("e9e9e6"))
	_clock(ci, Vector2(room.end.x - 50, room.position.y + 86), t, 11.0)
	# 2인 소파
	var sx := room.position.x + 14
	ci.draw_rect(Rect2(sx, floor_y - 34, 100, 14), Color("8e6fa8"))
	ci.draw_rect(Rect2(sx, floor_y - 22, 100, 18), Color("a283bd"))
	ci.draw_rect(Rect2(sx - 4, floor_y - 26, 8, 22), Color("7d5f96"))
	ci.draw_rect(Rect2(sx + 96, floor_y - 26, 8, 22), Color("7d5f96"))
	ci.draw_rect(Rect2(sx + 20, floor_y - 30, 18, 10), Color("f2c230"))
	_door(ci, room.position.x + 150, floor_y, Color("5c5f66"))


## 대리: 투룸 빌라. 거실 + 방문, 러그, 화분, 커피머신
static func _villa(ci: CanvasItem, room: Rect2, floor_y: float, t: float) -> void:
	_walls(ci, room, floor_y, Color("e4d8c2"), Color("9a7650"), Color("876442"))
	var win := Rect2(room.position.x + 16, room.position.y + 24, 120, 78)
	ci.draw_rect(win, _sky(t))
	_city(ci, win, 7, 16.0, 46.0, Color("323844"), 0.1, t)
	# 커튼
	ci.draw_rect(Rect2(win.position.x - 10, win.position.y - 8, 12, win.size.y + 18), Color("c2675a"))
	ci.draw_rect(Rect2(win.end.x - 2, win.position.y - 8, 12, win.size.y + 18), Color("c2675a"))
	ci.draw_rect(Rect2(win.position.x - 12, win.position.y - 10, win.size.x + 24, 3), Color("6e5338"))
	_frame(ci, win, Color("efe9dc"), 1)
	# 방문 (다른 방)
	var dx := room.end.x - 58
	ci.draw_rect(Rect2(dx, floor_y - 100, 46, 100), Color("f3eee4"))
	ci.draw_rect(Rect2(dx + 4, floor_y - 96, 38, 96), Color("d9c8a8"))
	ci.draw_circle(Vector2(dx + 36, floor_y - 48), 2, Color("8a8f99"))
	_clock(ci, Vector2(dx - 22, room.position.y + 40), t, 12.0)
	# 러그와 낮은 탁자
	ci.draw_rect(Rect2(room.position.x + 20, floor_y + 6, 120, 14), Color("b58a6a"))
	ci.draw_rect(Rect2(room.position.x + 40, floor_y - 14, 70, 5), Color("6e5338"))
	ci.draw_rect(Rect2(room.position.x + 46, floor_y - 9, 4, 12), Color("5a432c"))
	ci.draw_rect(Rect2(room.position.x + 100, floor_y - 9, 4, 12), Color("5a432c"))
	# 커피머신 (선반 위)
	ci.draw_rect(Rect2(room.position.x + 12, floor_y - 44, 26, 44), Color("8b6b4a"))
	ci.draw_rect(Rect2(room.position.x + 15, floor_y - 62, 18, 18), Color("2a2d34"))
	ci.draw_rect(Rect2(room.position.x + 21, floor_y - 52, 6, 6), Color("f2efe6"))
	var steam := fmod(t * 5.0, 8.0)
	ci.draw_line(Vector2(room.position.x + 24, floor_y - 66 - steam), Vector2(room.position.x + 26, floor_y - 71 - steam), Color(1, 1, 1, 0.55), 1)
	_plant(ci, Vector2(room.position.x + 132, floor_y), 18.0)
	_door(ci, room.position.x + 150, floor_y, Color("6b4a32"))


## 과장: 아파트. 넓은 창 너머 아파트 단지, 거실 TV, 식탁, 펜던트 조명
static func _apartment(ci: CanvasItem, room: Rect2, floor_y: float, t: float) -> void:
	_walls(ci, room, floor_y, Color("efebe3"), Color("b08a5c"), Color("9c7a50"), 20)
	var win := Rect2(room.position.x + 14, room.position.y + 20, 150, 92)
	ci.draw_rect(win, _sky(t))
	# 아파트 단지 (같은 모양 동이 줄지어)
	for k in 5:
		var b := Rect2(win.position.x + 4 + k * 30, win.end.y - 58 + (k % 2) * 10, 24, 58 - (k % 2) * 10)
		ci.draw_rect(b, Color("d6d1c6").darkened(0.35))
		for yy in range(int(b.position.y) + 4, int(b.end.y) - 2, 5):
			ci.draw_rect(Rect2(b.position.x + 2, yy, b.size.x - 4, 1), Color("8d8a84").darkened(0.2))
	ci.draw_rect(Rect2(win.position.x, win.end.y - 6, win.size.x, 6), Color("4f7f4a"))
	_frame(ci, win, Color("ffffff"), 2)
	_clock(ci, Vector2(room.end.x - 34, room.position.y + 36), t, 12.0)
	# 펜던트 조명과 식탁
	var tx := room.end.x - 100
	ci.draw_line(Vector2(tx + 40, room.position.y), Vector2(tx + 40, room.position.y + 108), Color("3a3d44"), 1)
	ci.draw_rect(Rect2(tx + 30, room.position.y + 108, 20, 8), Color("e8c060"))
	ci.draw_circle(Vector2(tx + 40, room.position.y + 118), 6, Color(1.0, 0.9, 0.6, 0.25 + 0.05 * sin(t * 2.0)))
	ci.draw_rect(Rect2(tx + 6, floor_y - 40, 70, 5), Color("7a5634"))
	ci.draw_rect(Rect2(tx + 10, floor_y - 35, 4, 35), Color("5f4228"))
	ci.draw_rect(Rect2(tx + 68, floor_y - 35, 4, 35), Color("5f4228"))
	ci.draw_rect(Rect2(tx - 6, floor_y - 30, 10, 30), Color("4a4d55"))
	ci.draw_rect(Rect2(tx + 78, floor_y - 30, 10, 30), Color("4a4d55"))
	ci.draw_rect(Rect2(tx + 30, floor_y - 46, 10, 6), Color("f2efe6"))
	# TV와 거실장
	ci.draw_rect(Rect2(room.position.x + 14, floor_y - 18, 110, 18), Color("e9e4da"))
	ci.draw_rect(Rect2(room.position.x + 24, floor_y - 66, 90, 46), Color("15171b"))
	var tvc := Color("2e6db0").lerp(Color("40a070"), 0.5 + 0.5 * sin(t * 0.8))
	ci.draw_rect(Rect2(room.position.x + 27, floor_y - 63, 84, 40), tvc.darkened(0.3))
	_plant(ci, Vector2(room.position.x + 138, floor_y), 22.0)
	_door(ci, room.position.x + 150, floor_y, Color("8a6a48"))


## 차장: 한강이 보이는 넓은 아파트. 창밖 한강과 다리, 책장, 고양이
static func _riverview(ci: CanvasItem, room: Rect2, floor_y: float, t: float) -> void:
	_walls(ci, room, floor_y, Color("f2efe8"), Color("c8a77a"), Color("b39268"), 30)
	var win := Rect2(room.position.x + 12, room.position.y + 16, 180, 100)
	ci.draw_rect(win, _sky(t))
	# 건너편 도시, 한강, 다리
	_city(ci, Rect2(win.position.x, win.position.y, win.size.x, win.size.y - 34), 10, 10.0, 36.0, Color("3b4252"), 0.0, t)
	var river := Rect2(win.position.x, win.end.y - 34, win.size.x, 22)
	ci.draw_rect(river, Color("3f6f9e"))
	for k in 6:
		var sx := river.position.x + fmod(k * 37.0 + t * 8.0, river.size.x - 8.0)
		ci.draw_rect(Rect2(sx, river.position.y + 4 + (k % 3) * 6, 6, 1), Color(1, 1, 1, 0.55))
	ci.draw_rect(Rect2(win.position.x, river.position.y + 6, win.size.x, 2), Color("c9ced6"))   # 다리
	for k in range(0, int(win.size.x), 22):
		ci.draw_rect(Rect2(win.position.x + k, river.position.y + 8, 2, 14), Color("aab0ba"))
	ci.draw_rect(Rect2(win.position.x, win.end.y - 12, win.size.x, 12), Color("5f8f52"))     # 둔치
	_frame(ci, win, Color("ffffff"), 2)
	# 책장
	var bx := room.end.x - 76
	ci.draw_rect(Rect2(bx, room.position.y + 30, 64, floor_y - room.position.y - 30), Color("7a5634"))
	for row in 5:
		var yy := room.position.y + 38 + row * 34
		if yy + 30 > floor_y:
			break
		ci.draw_rect(Rect2(bx + 4, yy + 28, 56, 3), Color("5f4228"))
		var x := bx + 6
		for b in 7:
			var w := 5 + (row * 7 + b * 3) % 4
			var h := 18 + (row + b * 5) % 9
			ci.draw_rect(Rect2(x, yy + 28 - h, w, h), [Color("c0392b"), Color("2e86c1"), Color("27ae60"), Color("f2c230"), Color("8e44ad")][(row + b) % 5])
			x += w + 1
			if x > bx + 56:
				break
	_clock(ci, Vector2(bx - 20, room.position.y + 30), t, 11.0)
	# 큰 소파와 고양이
	var sx2 := room.position.x + 10
	ci.draw_rect(Rect2(sx2, floor_y - 36, 130, 16), Color("4f6d7a"))
	ci.draw_rect(Rect2(sx2, floor_y - 22, 130, 20), Color("5f7f8c"))
	ci.draw_rect(Rect2(sx2 - 4, floor_y - 28, 8, 26), Color("43606c"))
	ci.draw_rect(Rect2(sx2 + 126, floor_y - 28, 8, 26), Color("43606c"))
	var cat := Vector2(sx2 + 96, floor_y - 22)
	ci.draw_rect(Rect2(cat.x - 9, cat.y - 9, 18, 9), Color("e09a4a"))
	ci.draw_rect(Rect2(cat.x + 5, cat.y - 15, 9, 8), Color("e09a4a"))
	ci.draw_rect(Rect2(cat.x + 6, cat.y - 18, 2, 3), Color("e09a4a"))
	ci.draw_rect(Rect2(cat.x + 11, cat.y - 18, 2, 3), Color("e09a4a"))
	ci.draw_rect(Rect2(cat.x + 8, cat.y - 12, 1, 1), Color("1b1f27"))
	ci.draw_rect(Rect2(cat.x + 11, cat.y - 12, 1, 1), Color("1b1f27"))
	var tail := sin(t * 3.0) * 4.0
	ci.draw_line(Vector2(cat.x - 9, cat.y - 4), Vector2(cat.x - 15, cat.y - 10 + tail), Color("e09a4a"), 2)
	_door(ci, room.position.x + 150, floor_y, Color("8a6a48"))


## 부장: 펜트하우스. 벽 전체가 통유리, 밤에도 빛나는 도시, 어두운 대리석 바닥, ㄱ자 소파, 와인장
static func _penthouse(ci: CanvasItem, room: Rect2, floor_y: float, t: float) -> void:
	var glass := Rect2(room.position.x, room.position.y, room.size.x, floor_y - room.position.y)
	ci.draw_rect(glass, Color("0f1a33").lerp(Color("e58a4a"), 0.3 + 0.05 * sin(t * 0.5)))
	_city(ci, Rect2(glass.position.x, glass.position.y + 40, glass.size.x, glass.size.y - 40), 14, 30.0, 150.0, Color("1c2333"), 0.55, t)
	# 남산타워 같은 탑 (멀리)
	var tw := Vector2(glass.position.x + glass.size.x * 0.7, glass.position.y + 30)
	ci.draw_rect(Rect2(tw.x - 1, tw.y, 3, 60), Color("2a3145"))
	ci.draw_rect(Rect2(tw.x - 5, tw.y + 10, 11, 6), Color("2a3145"))
	ci.draw_circle(tw, 2, Color(1, 0.3, 0.3, 0.6 + 0.4 * sin(t * 2.0)))
	# 통유리 창틀
	for k in range(0, int(glass.size.x) + 1, 70):
		ci.draw_rect(Rect2(glass.position.x + k - 1, glass.position.y, 3, glass.size.y), Color("2a2d34"))
	ci.draw_rect(Rect2(glass.position.x, glass.position.y, glass.size.x, 4), Color("2a2d34"))
	# 대리석 바닥 (반사)
	ci.draw_rect(Rect2(room.position.x, floor_y, room.size.x, room.end.y - floor_y), Color("2b2a30"))
	for k in range(int(room.position.x), int(room.end.x), 46):
		ci.draw_rect(Rect2(k, floor_y, 1, room.end.y - floor_y), Color("3a3940"))
	ci.draw_rect(Rect2(room.position.x, floor_y + 2, room.size.x, 10), Color(1.0, 0.85, 0.55, 0.06))
	# ㄱ자 소파
	var sx := room.position.x + 10
	ci.draw_rect(Rect2(sx, floor_y - 30, 132, 12), Color("ece6da"))
	ci.draw_rect(Rect2(sx, floor_y - 20, 132, 18), Color("f6f1e7"))
	ci.draw_rect(Rect2(sx, floor_y - 30, 30, 30), Color("e2dccf"))
	ci.draw_rect(Rect2(sx + 60, floor_y - 26, 16, 10), Color("c8a24a"))
	# 디자이너 스탠드 조명
	var lx := sx + 140
	ci.draw_line(Vector2(lx, floor_y), Vector2(lx, floor_y - 70), Color("c8a24a"), 2)
	ci.draw_line(Vector2(lx, floor_y - 70), Vector2(lx - 18, floor_y - 84), Color("c8a24a"), 2)
	ci.draw_circle(Vector2(lx - 20, floor_y - 84), 7, Color("f4e3b0"))
	ci.draw_circle(Vector2(lx - 20, floor_y - 80), 16, Color(1.0, 0.9, 0.6, 0.12 + 0.03 * sin(t * 1.5)))
	# 와인장
	var wx := room.end.x - 62
	ci.draw_rect(Rect2(wx, floor_y - 120, 52, 120), Color("1a1a1e"))
	for row in 5:
		for col in 4:
			var c := Vector2(wx + 8 + col * 12, floor_y - 108 + row * 20)
			ci.draw_circle(c, 4, Color("5a1020") if (row + col) % 3 != 0 else Color("1f4d2a"))
			ci.draw_circle(c, 1.5, Color("d8c27a"))
	_clock(ci, Vector2(wx - 24, room.position.y + 30), t, 12.0, Color("1a1a1e"))
	_plant(ci, Vector2(wx - 12, floor_y), 26.0)
