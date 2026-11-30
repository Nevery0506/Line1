class_name Person
extends RefCounted
## 승객 한 명. 외형은 look(정수 시드)으로 정해지는 임시 도트 그림이다.
## 실제 스프라이트가 준비되면 draw()만 AnimatedSprite/텍스처 그리기로 바꾸면 된다.

enum State { WAIT, WALK, BOARD, LEAVE, SIT }

const SKIN := [Color("f2c7a5"), Color("e0a985"), Color("c68863"), Color("8d5a3b")]
const HAIR := [Color("1b1b1f"), Color("3b2a20"), Color("6b4a2f"), Color("a8a8a8"), Color("2a2f45")]
const TOPS := [Color("2f3b52"), Color("5d6b7a"), Color("8a2f3c"), Color("c9c4b8"), Color("3f6b4a"),
		Color("1f1f22"), Color("b5733a"), Color("6a4c8c"), Color("d7d2c8"), Color("3c5d8f")]
const BOTTOMS := [Color("1f2430"), Color("3a3f4a"), Color("2b3a55"), Color("5a5048"), Color("15161a")]
const PLAYER_TOP := Color("f2c230")  ## 플레이어: 노란 점퍼

var look: int = 0
var x: float = 0.0
var lane: int = 0            ## 앞뒤 줄 (0이 가장 앞)
var target_x: float = 0.0
var state: int = State.WAIT
var facing: int = 1
var speed: float = 10.0      ## 게임 초당 픽셀
var walk_phase: float = 0.0
var is_player: bool = false
var alert: bool = false      ## 머리 위 "!" (빌런 표시)


func _init(look_seed: int = 0, start_x: float = 0.0, start_lane: int = 0) -> void:
	look = look_seed
	x = start_x
	target_x = start_x
	lane = start_lane
	speed = 14.0 + float(abs(look_seed) % 6)


## 목표 지점으로 이동. 도착하면 true.
func step(game_dt: float) -> bool:
	var d := target_x - x
	if absf(d) < 0.5:
		x = target_x
		walk_phase = 0.0
		return true
	facing = 1 if d > 0.0 else -1
	var move := minf(absf(d), speed * game_dt)
	x += move * facing
	walk_phase += move
	return false


func is_walking() -> bool:
	return absf(target_x - x) >= 0.5


## feet: 발 위치(화면 좌표). 앉은 사람은 엉덩이(좌석 면) 위치.
## scale: 정수 배율. 1이면 서 있는 사람 약 22px, 3이면 약 66px.
func draw(ci: CanvasItem, feet: Vector2, sitting: bool = false, scale: int = 1) -> void:
	var h := absi(look)
	var skin: Color = SKIN[h % SKIN.size()]
	var hair: Color = HAIR[(h / 4) % HAIR.size()]
	var top: Color = PLAYER_TOP if is_player else TOPS[(h / 7) % TOPS.size()]
	var bottom: Color = BOTTOMS[(h / 13) % BOTTOMS.size()]
	var accessory := (h / 17) % 6   # 0~1 없음, 2 백팩, 3 휴대폰, 4 숄더백, 5 모자
	var o := Vector2(roundf(feet.x), roundf(feet.y))
	var s := float(scale)
	var px := func(x: float, y: float, w: float, hh: float, c: Color) -> void:
		ci.draw_rect(Rect2(o.x + x * s, o.y + y * s, w * s, hh * s), c)
	var step_a := 0.0
	if is_walking() and not sitting:
		step_a = 1.0 if int(walk_phase / (3.0 * s)) % 2 == 0 else -1.0

	if sitting:
		px.call(-3, -3, 8, 3, bottom)                 # 허벅지(앞으로)
		px.call(4, -3, 1, 6, bottom.darkened(0.2))    # 종아리
		px.call(-3, -11, 6, 8, top)
		px.call(3, -10, 1, 5, top.darkened(0.25))
		_draw_head(px, -16, skin, hair, accessory)
		if accessory == 3:
			px.call(1, -7, 2, 3, Color("222831"))
	else:
		px.call(-3 + step_a, -7, 2, 7, bottom)
		px.call(1 - step_a, -7, 2, 7, bottom)
		px.call(-3, -15, 6, 8, top)
		px.call(-4, -14, 1, 6, top.darkened(0.25))
		px.call(3, -14, 1, 6, top.darkened(0.25))
		_draw_head(px, -20, skin, hair, accessory)
		match accessory:
			2:
				px.call(-3 * facing - (2 if facing > 0 else 0), -15, 3, 7, Color("2b2b33"))
			3:
				px.call(2 * facing, -12, 2, 3, Color("222831"))
			4:
				px.call(3 * facing - (1 if facing < 0 else 0), -10, 3, 4, Color("7a4a2a"))

	var head_top := -16.0 if sitting else -20.0
	if is_player:
		px.call(-2, head_top - 5, 5, 2, PLAYER_TOP)
		px.call(-1, head_top - 3, 3, 1, PLAYER_TOP)
	if alert:
		var by := head_top - 11
		px.call(-3, by, 7, 8, Color.WHITE)
		px.call(0, by + 1, 1, 4, Color("d7263d"))
		px.call(0, by + 6, 1, 1, Color("d7263d"))


static func _draw_head(px: Callable, top_y: float, skin: Color, hair: Color, accessory: int) -> void:
	px.call(-2, top_y, 5, 5, skin)
	px.call(-2, top_y, 5, 2, hair)
	px.call(-3, top_y + 1, 1, 2, hair)
	if accessory == 5:
		px.call(-3, top_y - 1, 7, 2, Color("33415c"))
