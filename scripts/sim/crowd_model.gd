class_name CrowdModel
extends RefCounted
## 혼잡도(0~1). 출퇴근 시간대(06:30~10:00, 17:00~21:00)는 늘 0.8 이상이고, 환승역은 조금 더 붐빈다.
## 화면의 사람 수와 빌런 발생 확률에 쓰인다.

const MORNING_PEAK := 8.2   ## 시
const EVENING_PEAK := 18.6


static func level(t: float, network: RailNetwork = null, station_id: String = "") -> float:
	var h := fmod(t / 3600.0, 24.0)
	var peak := maxf(_bell(h, MORNING_PEAK, 0.8), _bell(h, EVENING_PEAK, 1.0))
	var lv := 0.2 + 0.7 * peak
	# 출퇴근 시간대 전체(06:30~10:00, 17:00~21:00)는 늘 붐빈다
	if (h >= 6.5 and h < 10.0) or (h >= 17.0 and h < 21.0):
		lv = maxf(lv, 0.8)
	if network != null and not station_id.is_empty() and not network.transfers(station_id).is_empty():
		lv += 0.1
	if network != null and network.line_of(station_id) == "2":
		lv += 0.15   # 2호선은 늘 미어터진다
	return clampf(lv, 0.0, 1.0)


static func _bell(x: float, center: float, width: float) -> float:
	var d := (x - center) / width
	return exp(-d * d)
