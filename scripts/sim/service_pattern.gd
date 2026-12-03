class_name ServicePattern
extends RefCounted
## 운행계통: "어떤 종류의 열차가, 어느 경로로, 어디에 서며, 몇 분 간격으로 다니는가".
## route는 항상 하행 순서. 상행 열차는 route를 뒤집어 사용한다.

enum Kind { LOCAL, EXPRESS, SPECIAL, SHUTTLE, RAPID, DIRECT }

## 열차 등급 순서 (뒤로 갈수록 서는 역이 적다): 완행 · 쾌속 · 급행 · 특급 · 직통
const GRADE_ORDER := [Kind.LOCAL, Kind.RAPID, Kind.EXPRESS, Kind.SPECIAL, Kind.DIRECT]

var id: String = ""
var kind: int = Kind.LOCAL
var route: PackedStringArray = PackedStringArray()
var stop_set: Dictionary = {}          ## station_id -> true
var down_labels: PackedStringArray = PackedStringArray()  ## 하행 행선지 표시(편성마다 순환)
var up_labels: PackedStringArray = PackedStringArray()    ## 상행 행선지 표시
var dwell_sec: float = 30.0            ## 정차 시간
var run_factor: float = 1.0            ## 주행시간 배율 (급행은 1보다 작게)
var first_sec: float = 0.0             ## 첫차 기준 시각
var last_sec: float = 0.0              ## 막차 기준 시각
var headway_sec: float = 600.0         ## 배차 간격
var down_offset_sec: float = 0.0
var up_offset_sec: float = 0.0
var loop: bool = false                 ## 순환선 계통 (반대 방향으로 회차하지 않는다)
var platforms: Dictionary = {}         ## 역 id -> 서는 승강장 번호 (없으면 1번)
var track: String = "L"                ## 복복선 구간에서 쓰는 선로: "L" 완행선 / "E" 급행선
var fixed_stops: bool = false          ## true면 급행 정차역을 무작위로 바꾸지 않는다 (설계된 정차 패턴)
var exact_stops: bool = false          ## true면 정차역 개수까지 그대로 둔다 (하드코어 직결 노선의 등급별 패턴)


func platform_at(station_id: String) -> int:
	return int(platforms.get(station_id, 1))


static func kind_from_string(s: String) -> int:
	match s:
		"express":
			return Kind.EXPRESS
		"special":
			return Kind.SPECIAL
		"rapid":
			return Kind.RAPID
		"direct":
			return Kind.DIRECT
		"shuttle":
			return Kind.SHUTTLE
		_:
			return Kind.LOCAL


## 전광판에 붙는 종별 표시. 완행은 표시하지 않는다.
func kind_label() -> String:
	match kind:
		Kind.EXPRESS:
			return "급행"
		Kind.SPECIAL:
			return "특급"
		Kind.RAPID:
			return "쾌속"
		Kind.DIRECT:
			return "직통"
		_:
			return ""


## 등급 순위 (완행 0 ~ 직통 4)
func grade() -> int:
	return maxi(0, GRADE_ORDER.find(kind))


## 일부 역을 건너뛰는 일반 열차 (급행·쾌속). 표 없이 탄다
func is_express() -> bool:
	return kind == Kind.EXPRESS or kind == Kind.RAPID


## 표가 있어야 타는 열차 (특급·직통): 시간표대로만 달리며 다른 열차가 비켜 준다
func is_limited() -> bool:
	return kind == Kind.SPECIAL or kind == Kind.DIRECT


## 완행이 아닌 열차 (전광판에 정차역 목록을 띄운다)
func skips_stations() -> bool:
	return kind != Kind.LOCAL and kind != Kind.SHUTTLE


func stops_at(station_id: String) -> bool:
	return stop_set.has(station_id)


func route_for(direction: int) -> PackedStringArray:
	if direction == Train.Dir.DOWN:
		return route
	var r := route.duplicate()
	r.reverse()
	return r


## seq번째 편성의 행선지 표시. 같은 계통이라도 "천안행/병점행/신창행"처럼 바뀐다.
func label_for(direction: int, seq: int) -> String:
	var labels := down_labels if direction == Train.Dir.DOWN else up_labels
	if labels.is_empty():
		return ""
	return labels[seq % labels.size()]
