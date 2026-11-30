class_name LedBoard
extends Control
## 승강장 열차 도착 안내 전광판.
##   구로  인천·천안 방면
##   이번열차  급행 동인천행     3분 후
##   다음열차  천안행           곧 도착

@export var font_size: int = 12
@export var rows: int = 3

var session: GameSession


func _ready() -> void:
	clip_contents = true


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, LedStyle.BG)
	if session == null or session.player_state != GameSession.PlayerState.ON_PLATFORM:
		LedStyle.draw_dot_mask(self, rect)
		return
	var font := get_theme_default_font()
	var line_h := size.y / float(rows + 1)
	var net := session.network

	var header := "%s  %s" % [net.station_name(session.station_id), net.direction_label(session.station_id, session.direction)]
	draw_string(font, Vector2(4, LedStyle.baseline_y(font, font_size, 0, line_h)), header,
			HORIZONTAL_ALIGNMENT_LEFT, size.x - 8, font_size, LedStyle.GREEN)

	var list := session.scheduler.upcoming(session.station_id, session.direction, session.clock.time_sec, rows)
	for r in rows:
		var y := LedStyle.baseline_y(font, font_size, line_h * (r + 1), line_h)
		var prefix := "이번열차" if r == 0 else "다음열차"
		if r >= list.size():
			draw_string(font, Vector2(4, y), "%s  -" % prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, LedStyle.DIM)
			continue
		var info: Dictionary = list[r]
		var tr: Train = info["train"]
		var c := LedStyle.RED if tr.is_express() else LedStyle.AMBER
		draw_string(font, Vector2(4, y), "%s  %s" % [prefix, tr.display_name()], HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.7, font_size, c)
		draw_string(font, Vector2(0, y), _eta_text(info), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 4, font_size, c)
	LedStyle.draw_dot_mask(self, rect)


static func _eta_text(info: Dictionary) -> String:
	if info["dwelling"]:
		return "도착"
	var eta: float = info["eta"]
	if eta <= 60.0:
		return "곧 도착"
	return "%d분 후" % int(ceil(eta / 60.0))
