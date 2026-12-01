class_name UiFit
extends RefCounted
## 글자가 칸보다 길어 잘리지 않게 맞추는 도우미.
## 1) 기본 글꼴(12px)로 들어가면 그대로 2) 안 들어가면 작은 픽셀 글꼴(갈무리9, 10px) 3) 그래도 길면 줄바꿈(허용할 때)

const SMALL_FONT := preload("res://assets/fonts/Galmuri9.ttf")
const SMALL_SIZE := 10


static func text_width(c: Control, text: String, small: bool = false) -> float:
	var font: Font = SMALL_FONT if small else c.get_theme_font("font")
	var fs: int = SMALL_SIZE if small else c.get_theme_font_size("font_size")
	var w := 0.0
	for line in text.split("\n"):
		w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	return w


## 버튼 글자를 칸(avail 픽셀)에 맞춘다. 들어가면 true.
static func fit_button(b: Button, avail: float, allow_wrap: bool = false) -> bool:
	b.remove_theme_font_override("font")
	b.remove_theme_font_size_override("font_size")
	if text_width(b, b.text) <= avail:
		return true
	b.add_theme_font_override("font", SMALL_FONT)
	b.add_theme_font_size_override("font_size", SMALL_SIZE)
	if text_width(b, b.text, true) <= avail:
		return true
	if allow_wrap:
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.clip_text = false
		return true
	return false


## 라벨 글자를 칸에 맞춘다 (작은 글꼴까지). 들어가면 true.
static func fit_label(l: Label, avail: float) -> bool:
	l.remove_theme_font_override("font")
	l.remove_theme_font_size_override("font_size")
	if text_width(l, l.text) <= avail:
		return true
	l.add_theme_font_override("font", SMALL_FONT)
	l.add_theme_font_size_override("font_size", SMALL_SIZE)
	return text_width(l, l.text, true) <= avail


## "인천·천안·신창" → "인천 외" (방면 이름 줄이기)
static func short_dirs(names: String) -> String:
	var parts := names.split("·")
	return parts[0] if parts.size() <= 1 else "%s 외" % parts[0]
