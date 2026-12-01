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
const BUBBLE_FONT := preload("res://assets/fonts/Galmuri9.ttf")

## 진상·일상 동작 (act). 진상 이벤트의 "motion" 값과 같다.
##  phone 통화(말풍선)  sway 비틀비틀  spread 쩍벌  block 팔짱·문 막기  bagseat 옆자리에 가방
##  vendor 물건 들고 외치며 걷기  fan 부채질  map 지도 펼치기  backpack 큰 백팩 흔들림  hug 기둥 끌어안기
##  eat 김 나는 음식  selfie 셀카봉  umbrella 물 떨어지는 우산  lean_sleep 어깨에 기대 졸기  sing 음표
##  push 밀치며 돌진  cut 새치기  pigeon 비둘기  suitcase 대형 캐리어  perfume 향수 뿌리기  legshake 다리 떨기
##  feet_up 좌석에 발 올리기  clip 손톱 깎기  game 게임 소리  bike 접이식 자전거  flyer 전단지
##  (일상) look 휴대전화 보기  earphone 이어폰 끄덕끄덕  doze 꾸벅꾸벅

var look: int = 0
var x: float = 0.0
var lane: int = 0            ## 앞뒤 줄 (0이 가장 앞)
var target_x: float = 0.0
var state: int = State.WAIT
var facing: int = 1
var speed: float = 10.0      ## 게임 초당 픽셀
var walk_phase: float = 0.0
var is_player: bool = false
var show_marker: bool = true   ## 플레이어 머리 위 표시 (꽉 찬 열차에서는 끈다)
var alert: bool = false      ## 머리 위 "!" (빌런 표시)
var act: String = ""         ## 지금 하는 동작
var anim_t: float = 0.0      ## 동작 애니메이션 시간 (게임 초)
var spot: int = -1           ## 승강장 줄 번호 (줄 서기)
var sit_on_arrive: bool = false  ## 걸어가 도착하면 앉는다 (차내 빈자리)
var elder: bool = false      ## 어르신 (흰머리, 살짝 구부정)
var alpha: float = 1.0       ## 문을 드나들 때 서서히 나타나고 사라진다
var lift: float = 0.0        ## 문턱을 오르내릴 때 위로 뜨는 정도 (도트 단위)
var door_t: float = -1.0     ## 문 통과 애니메이션 진행 (0→1, -1이면 안 함)
var delay: float = 0.0       ## 이 시간(게임 초)이 지나야 움직이기 시작 (줄 순서대로 탑승)
var jostle: float = 0.0      ## 떠밀림 흔들림 세기
var custom_top: Color = Color(0, 0, 0, 0)   ## 윗옷 색 지정 (진상 대전 보스 등, 투명이면 외형 시드대로)
var emerge: bool = false     ## door_t 진행 중: true면 문에서 나오는 중(서서히 나타남), false면 문으로 들어가는 중(사라짐)
var lane_vis: float = -1.0   ## 화면에 그리는 줄 위치 (lane으로 부드럽게 따라간다)

const DOOR_ANIM_SEC := 2.4   ## 문을 드나드는 데 걸리는 시간(게임 초, 보통 속도로 약 0.4초)
const DOOR_LIFT := 5.0       ## 문턱을 넘을 때 위로 뜨는 정도


## 문 드나들기 시작
func start_door(coming_out: bool) -> void:
	door_t = 0.0
	emerge = coming_out
	alpha = 0.0 if coming_out else 1.0
	lift = DOOR_LIFT if coming_out else 0.0


## 문 드나들기 진행. 끝나면 true (들어가는 중이었다면 이제 사라져도 된다)
func tick_door(dt: float) -> bool:
	if door_t < 0.0:
		return false
	door_t = minf(1.0, door_t + dt / DOOR_ANIM_SEC)
	var e := door_t * door_t * (3.0 - 2.0 * door_t)
	if emerge:
		alpha = e
		lift = (1.0 - e) * DOOR_LIFT
	else:
		alpha = 1.0 - e
		lift = e * DOOR_LIFT
	if door_t >= 1.0:
		door_t = -1.0
		if emerge:
			alpha = 1.0
			lift = 0.0
		return true
	return false


## 그릴 줄 위치 (lane_vis를 lane 쪽으로 옮긴다)
func update_lane_vis(dt: float) -> void:
	if lane_vis < -0.5:
		lane_vis = float(lane)
	else:
		lane_vis = move_toward(lane_vis, float(lane), dt * 1.2)


func vis_lane() -> float:
	return float(lane) if lane_vis < -0.5 else lane_vis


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
	var hair: Color = Color("d8d8d8") if elder else HAIR[(h / 4) % HAIR.size()]
	var top: Color = PLAYER_TOP if is_player else TOPS[(h / 7) % TOPS.size()]
	if custom_top.a > 0.0:
		top = custom_top
	var bottom: Color = BOTTOMS[(h / 13) % BOTTOMS.size()]
	var accessory := (h / 17) % 6   # 0~1 없음, 2 백팩, 3 휴대폰, 4 숄더백, 5 모자
	var s := float(scale)
	if act == "pigeon":
		_draw_pigeon(ci, feet, s)
		return
	var sway := 0.0
	if act == "sway":
		sway = roundf(sin(anim_t * 2.2) * 2.0) * s
	elif act == "push":
		sway = roundf(sin(anim_t * 9.0)) * s
	if jostle > 0.0:
		sway += roundf(sin(anim_t * 13.0 + float(h % 7)) * jostle) * s
	var o := Vector2(roundf(feet.x) + sway, roundf(feet.y - lift * s))
	var a := clampf(alpha, 0.0, 1.0)
	if a <= 0.01:
		return
	var px := func(x: float, y: float, w: float, hh: float, c: Color) -> void:
		ci.draw_rect(Rect2(o.x + x * s, o.y + y * s, w * s, hh * s), Color(c, c.a * a))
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
	_draw_act(ci, px, o, s, sitting, head_top, top, bottom)
	if is_player and show_marker:
		px.call(-2, head_top - 5, 5, 2, PLAYER_TOP)
		px.call(-1, head_top - 3, 3, 1, PLAYER_TOP)
	if alert:
		var by := head_top - 11
		px.call(-3, by, 7, 8, Color.WHITE)
		px.call(0, by + 1, 1, 4, Color("d7263d"))
		px.call(0, by + 6, 1, 1, Color("d7263d"))


## 동작별 덧그림 (임시 도트). px(x, y, w, h, color)는 발 기준 좌표 × 배율.
func _draw_act(ci: CanvasItem, px: Callable, o: Vector2, s: float, sitting: bool, head_top: float, top: Color, bottom: Color) -> void:
	var blink := fmod(anim_t, 1.2) < 0.6
	var bob := 1.0 if fmod(anim_t, 0.8) < 0.4 else 0.0
	match act:
		"phone", "game":
			px.call(2 * facing, head_top + 2, 2, 3, Color("222831"))       # 귀에 댄 휴대전화
			px.call(3 * facing, head_top + 4, 1, 4, top.darkened(0.25))
			_bubble(ci, o, s, head_top, ("여보세요!!" if blink else "아니 그게~") if act == "phone" else ("뿅뿅♪" if blink else "띠리링"))
		"glare":
			# 째려보기: 찌푸린 눈썹, 때때로 "흥!" 말풍선
			px.call(-2, head_top + 1, 2, 1, Color("1b1b1f"))
			px.call(1, head_top + 1, 2, 1, Color("1b1b1f"))
			px.call(-1, head_top + 2, 1, 1, Color("d7263d"))
			px.call(2, head_top + 2, 1, 1, Color("d7263d"))
			if fmod(anim_t, 3.0) < 1.4:
				_bubble(ci, o, s, head_top, "흥!" if fmod(anim_t, 6.0) < 3.0 else "…", Color("d7263d"))
		"look":
			px.call(1 * facing, -11 if not sitting else -8, 2, 2, Color("9fd3ff") if blink else Color("6fb3e8"))
		"earphone":
			px.call(-3, head_top + 2, 1, 1, Color.WHITE)
			px.call(2, head_top + 2, 1, 1, Color.WHITE)
		"doze", "lean_sleep":
			if act == "lean_sleep":
				px.call(-6 * facing, head_top - 1, 3, 2, Color("ffffff", 0.0))
			if blink:
				_bubble(ci, o, s, head_top, "z z", Color("9b6dff"))
		"sway":
			px.call(-1, head_top - 3, 1, 1, Color("ff6b6b"))              # 붉은 얼굴
			_bubble(ci, o, s, head_top, "끄윽~" if blink else "에헤이~")
		"spread":
			if sitting:
				px.call(-7, -3, 4, 3, bottom)                                  # 양옆으로 벌린 다리
				px.call(5, -3, 4, 3, bottom)
		"feet_up":
			if sitting:
				px.call(4, -6, 6, 2, bottom)
				px.call(9, -7, 2, 2, Color("eeeeee"))                         # 운동화
		"legshake":
			var j := 1.0 if fmod(anim_t, 0.2) < 0.1 else 0.0
			px.call(-3 + j, -2, 2, 2, bottom.darkened(0.2))
			px.call(1 - j, -2, 2, 2, bottom.darkened(0.2))
		"block":
			px.call(-4, -12, 8, 2, top.darkened(0.35))                     # 팔짱
			px.call(-3, head_top + 2, 1, 1, Color.WHITE)
		"bagseat":
			px.call(6, -7, 6, 6, Color("7a4a2a"))                          # 옆자리에 가방
		"vendor", "flyer":
			px.call(3 * facing, -13, 3, 3, Color("e0e0e0") if act == "flyer" else Color("3b82f6"))
			_bubble(ci, o, s, head_top, ("단돈 천 원!" if blink else "골라 골라~") if act == "vendor" else "한 장씩~")
		"fan":
			px.call(3 * facing, head_top + (1 if blink else 3), 3, 3, Color("f5f5f5"))
		"map":
			px.call(-4, -14, 8, 5, Color("f4e7c5"))
			px.call(-2, -13, 1, 3, Color("0052a4"))
		"backpack":
			px.call(-3 * facing - (4 if facing > 0 else -1) + bob * facing, -16, 5, 9, Color("2b2b33"))
		"hug":
			px.call(4 * facing, head_top - 6, 1, 26, Color("9ea6b0"))       # 기둥
			px.call(2 * facing, -14, 3, 1, top.darkened(0.25))
		"eat":
			px.call(2 * facing, -12, 3, 3, Color("d9a441"))
			px.call(2 * facing + bob, -16 - bob * 2, 1, 2, Color(1, 1, 1, 0.7))   # 김
			px.call(3 * facing - bob, -18 + bob, 1, 2, Color(1, 1, 1, 0.5))
		"selfie":
			px.call(3 * facing, head_top - 6, 1, 8, Color("9ea6b0"))        # 셀카봉
			px.call(3 * facing - 1, head_top - 8, 3, 2, Color("ffffff") if blink else Color("222831"))
		"umbrella":
			px.call(3 * facing, -14, 1, 14, Color("1f4e79"))
			px.call(3 * facing, -1 + bob * 2, 1, 1, Color("7cc4ff"))        # 물방울
		"sing":
			_bubble(ci, o, s, head_top - bob * 2, "♪~" if blink else "♬")
		"push", "cut":
			px.call(4 * facing, -13, 2, 1, top.darkened(0.25))
			if act == "push":
				px.call(-6 * facing, -12, 2, 1, Color(1, 1, 1, 0.5))       # 속도선
				px.call(-7 * facing, -9, 3, 1, Color(1, 1, 1, 0.5))
		"suitcase":
			px.call(5 * facing - (5 if facing < 0 else 0), -9, 5, 9, Color("4a5568"))
			px.call(5 * facing + 1 - (5 if facing < 0 else 0), -11, 3, 2, Color("2d3748"))
		"perfume":
			px.call(3 * facing, -14, 2, 3, Color("f9a8d4"))
			for k in 3:
				px.call(5 * facing + k * facing, -16 - k - bob, 1, 1, Color("f9a8d4", 0.6))
		"clip":
			if blink:
				_bubble(ci, o, s, head_top, "딱!")
		"bike":
			px.call(-6, -6, 5, 5, Color("2d3748"))
			px.call(3, -6, 5, 5, Color("2d3748"))
			px.call(-2, -8, 7, 1, Color("e53e3e"))


func _bubble(ci: CanvasItem, o: Vector2, s: float, head_top: float, text: String, color := Color("1b1f27")) -> void:
	var w := BUBBLE_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	# 머리 옆(오른쪽 위)에 띄워 "!" 표시와 겹치지 않게
	var r := Rect2(roundf(o.x + 4.0 * s), roundf(o.y + (head_top - 2) * s - 12), w + 4, 11)
	ci.draw_rect(r, Color.WHITE)
	ci.draw_rect(Rect2(r.position.x, r.end.y, 2, 2), Color.WHITE)
	ci.draw_string(BUBBLE_FONT, Vector2(r.position.x + 2, r.end.y - 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)


func _draw_pigeon(ci: CanvasItem, feet: Vector2, s: float) -> void:
	var o := Vector2(roundf(feet.x), roundf(feet.y))
	var peck := 1.0 if fmod(anim_t, 0.9) < 0.3 else 0.0
	var px := func(x: float, y: float, w: float, h: float, c: Color) -> void:
		ci.draw_rect(Rect2(o.x + x * s, o.y + y * s, w * s, h * s), c)
	px.call(-3, -4, 6, 3, Color("8a8f9c"))                  # 몸통
	px.call(2 * facing, -6 + peck, 2, 2, Color("6b7280"))   # 머리 (콕콕)
	px.call(3 * facing, -5 + peck, 1, 1, Color("f6ad55"))   # 부리
	px.call(-1, -1, 1, 1, Color("f56565"))                  # 다리
	px.call(1, -1, 1, 1, Color("f56565"))


static func _draw_head(px: Callable, top_y: float, skin: Color, hair: Color, accessory: int) -> void:
	px.call(-2, top_y, 5, 5, skin)
	px.call(-2, top_y, 5, 2, hair)
	px.call(-3, top_y + 1, 1, 2, hair)
	if accessory == 5:
		px.call(-3, top_y - 1, 7, 2, Color("33415c"))
