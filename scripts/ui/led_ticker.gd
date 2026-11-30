class_name LedTicker
extends Control
## 차내/승강장 LED 안내기. 안내방송 자막이 오른쪽에서 왼쪽으로 흐른다.

@export var speed: float = 50.0       ## 초당 이동 픽셀
@export var font_size: int = 12

var text: String = ""
var color: Color = LedStyle.AMBER
var _x: float = 0.0


func _ready() -> void:
	clip_contents = true


func show_text(new_text: String, new_color: Color = LedStyle.AMBER) -> void:
	text = new_text
	color = new_color
	_x = size.x


func _process(delta: float) -> void:
	if text.is_empty():
		return
	_x -= speed * delta
	var w := get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if _x < -w:
		_x = size.x
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, LedStyle.BG)
	if not text.is_empty():
		var font := get_theme_default_font()
		var y := LedStyle.baseline_y(font, font_size, 0.0, size.y)
		draw_string(font, Vector2(roundf(_x), roundf(y)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	LedStyle.draw_dot_mask(self, rect)
