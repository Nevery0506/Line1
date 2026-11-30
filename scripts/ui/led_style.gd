class_name LedStyle
extends RefCounted
## LED 전광판/안내기 공통 색상과 도트 효과.

const BG := Color("0b0b0b")
const AMBER := Color("ffb000")
const RED := Color("ff3b30")
const GREEN := Color("3dff6e")
const DIM := Color("5a4200")
const DOT_GAP := Color(0, 0, 0, 0.35)

const LINE1_BLUE := Color("0052a4")  ## 1호선 노선 색


## 1px 간격의 어두운 격자를 덮어 LED 도트처럼 보이게 한다.
static func draw_dot_mask(ci: CanvasItem, rect: Rect2) -> void:
	var x := rect.position.x + 1.0
	while x < rect.end.x:
		ci.draw_rect(Rect2(x, rect.position.y, 1, rect.size.y), DOT_GAP)
		x += 2.0
	var y := rect.position.y + 1.0
	while y < rect.end.y:
		ci.draw_rect(Rect2(rect.position.x, y, rect.size.x, 1), DOT_GAP)
		y += 2.0


## 사각형 안에서 세로 가운데 정렬되는 글자 기준선(baseline) y.
static func baseline_y(font: Font, font_size: int, top: float, height: float) -> float:
	return top + (height - font.get_height(font_size)) * 0.5 + font.get_ascent(font_size)
