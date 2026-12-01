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
	if net.platform_count(session.station_id) > 1:
		header = "%s %d번  %s" % [net.station_name(session.station_id), session.platform, net.direction_label(session.station_id, session.direction)]
	var hf: Font = font
	var hs := font_size
	if font.get_string_size(header, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > size.x - 8:
		hf = UiFit.SMALL_FONT
		hs = UiFit.SMALL_SIZE
	draw_string(hf, Vector2(4, LedStyle.baseline_y(font, font_size, 0, line_h)), header,
			HORIZONTAL_ALIGNMENT_LEFT, size.x - 8, hs, LedStyle.GREEN)

	var list := LedBoard.by_proximity(session.scheduler.upcoming(session.station_id, session.direction, session.clock.time_sec, rows + 3, session.platform_filter()),
			session.station_id, session.clock.time_sec).slice(0, rows)
	for r in rows:
		var y := LedStyle.baseline_y(font, font_size, line_h * (r + 1), line_h)
		var prefix := "이번열차" if r == 0 else "다음열차"
		if r >= list.size():
			draw_string(font, Vector2(4, y), "%s  -" % prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, LedStyle.DIM)
			continue
		var info: Dictionary = list[r]
		var tr: Train = info["train"]
		var c := LedStyle.RED if tr.is_express() else LedStyle.AMBER
		var row_text := "%s  %s" % [prefix, tr.display_name()]
		var rf: Font = font
		var rs := font_size
		if font.get_string_size(row_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > size.x * 0.7:
			rf = UiFit.SMALL_FONT   # 행선지 이름이 길면 작은 글꼴
			rs = UiFit.SMALL_SIZE
		draw_string(rf, Vector2(4, y), row_text, HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.7, rs, c)
		draw_string(font, Vector2(0, y), _eta_text(info, session.station_id, session.clock.time_sec), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 4, font_size, c)
	LedStyle.draw_dot_mask(self, rect)


## 역에서 가까운 열차부터 (몇 정거장 떨어져 있는지 → 같으면 먼저 도착하는 순)
static func by_proximity(list: Array[Dictionary], station_id: String, t: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = list.duplicate()
	for info in out:
		info["away"] = stations_away(info["train"], station_id, t)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["away"]), float(b["away"])):
			return float(a["away"]) < float(b["away"])
		return float(a["eta"]) < float(b["eta"]))
	return out


## 이 역까지 남은 정거장 수 (정차 중이면 0, 역 사이를 달리는 중이면 0.5 단위)
static func stations_away(tr: Train, station_id: String, t: float) -> float:
	var i := tr.index_of(station_id)
	var st := tr.status_at(t)
	var k: int = st["index"]
	match st["phase"]:
		Train.Phase.NOT_STARTED:
			return float(i) + 100.0   # 아직 시발역을 떠나지 않았다
		Train.Phase.DWELLING:
			return float(i - k)
		Train.Phase.RUNNING:
			return float(i - k) + 0.5
	return 999.0


## 실제 전광판처럼: 도착 / 전역 도착 / 전역 출발 / N분 후
static func _eta_text(info: Dictionary, station_id: String, t: float) -> String:
	if info["dwelling"]:
		return "도착"
	var tr: Train = info["train"]
	var i := tr.index_of(station_id)
	var prev := tr.prev_stop_index(i - 1)
	if prev >= 0:
		var st := tr.status_at(t)
		if st["phase"] == Train.Phase.DWELLING and st["index"] == prev:
			return "전역 도착"
		if st["phase"] == Train.Phase.RUNNING and st["index"] > prev and st["index"] <= i:
			return "전역 출발"
	var eta: float = info["eta"]
	return "%d분 후" % maxi(1, int(ceil(eta / 60.0)))
