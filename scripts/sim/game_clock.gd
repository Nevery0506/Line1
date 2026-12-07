class_name GameClock
extends RefCounted
## 게임 내 시각. time_sec는 자정(00:00)부터 흐른 초.

const NORMAL_SCALE := 6.0   ## 실제 1초 = 게임 6초 (1배속)
const SPEEDS := [1, 2, 4, 8, 16]   ## 배속 단계 (Space로 차례로 바꾼다)

var time_sec: float = 0.0
var speed: int = 1       ## 플레이어가 고른 배속 (플레이어가 직접 바꿀 때까지 유지)
var hold: bool = false   ## 미니게임(밀고 타기·졸음·자리 상황) 중에는 배속을 고른 채 잠시 1배속으로

## 배속이 켜져 있는가 (예전 켜기/끄기 방식과의 호환: true로 두면 4배속)
var fast: bool:
	get:
		return speed > 1
	set(v):
		speed = 4 if v else 1


## 다음 배속으로 (1 → 2 → 4 → 8 → 16 → 1)
func cycle_speed() -> void:
	var k := SPEEDS.find(speed)
	speed = SPEEDS[(k + 1) % SPEEDS.size()]


## 지금 실제로 흐르는 배속
func effective_speed() -> int:
	return 1 if hold else speed


## 지금 실제로 빨리 흐르는가
func is_fast() -> bool:
	return effective_speed() > 1


## 실제 1초에 흐르는 게임 초
func scale() -> float:
	return NORMAL_SCALE * effective_speed()


## 실제 경과 시간(real_delta)을 게임 시간으로 환산한다.
func step(real_delta: float) -> float:
	return real_delta * scale()


## "07:40" → 27600.0
static func parse_hhmm(text: String) -> float:
	var parts := text.split(":")
	if parts.size() < 2:
		push_error("잘못된 시각 형식: %s" % text)
		return 0.0
	return float(parts[0].to_int() * 3600 + parts[1].to_int() * 60)


## 27600.0 → "07:40"
static func format_hhmm(t: float) -> String:
	var total := int(floor(t))
	return "%02d:%02d" % [(total / 3600) % 24, (total / 60) % 60]


## 남은 시간 표시용: 754.0 → "12:34"
static func format_duration(sec: float) -> String:
	var total := maxi(0, int(ceil(sec)))
	return "%02d:%02d" % [total / 60, total % 60]
