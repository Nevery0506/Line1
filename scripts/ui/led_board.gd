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
		if tr.service.skips_stations():
			_draw_graded_row(font, r, line_h, y, prefix, info)   # 완행이 아닌 열차: 등급 표시 + 정차역 목록
			continue
		var c := LedStyle.RED if (tr.is_express() or tr.is_limited()) else LedStyle.AMBER
		var row_text := "%s  %s" % [prefix, tr.display_name()]
		var rf: Font = font
		var rs := font_size
		if font.get_string_size(row_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > size.x * 0.7:
			rf = UiFit.SMALL_FONT   # 행선지 이름이 길면 작은 글꼴
			rs = UiFit.SMALL_SIZE
		draw_string(rf, Vector2(4, y), row_text, HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.7, rs, c)
		draw_string(font, Vector2(0, y), _eta_text(info, session.station_id, session.clock.time_sec), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 4, font_size, c)
	LedStyle.draw_dot_mask(self, rect)


## 등급별 글자색: 쾌속 초록 · 급행 빨강 · 특급 빨강(테두리 상자) · 직통 흰 글자에 빨간 바탕
static func grade_color(kind: int) -> Color:
	match kind:
		ServicePattern.Kind.RAPID:
			return LedStyle.GREEN
		_:
			return LedStyle.RED


## 완행이 아닌 열차 줄: [등급] 표시, 행선지 옆에 앞으로 설 정차역 목록 (길면 쪽마다 넘긴다).
## 표가 필요한 열차(특급·직통)는 왼쪽 끝이 깜빡인다.
func _draw_graded_row(font: Font, r: int, line_h: float, y: float, prefix: String, info: Dictionary) -> void:
	var tr: Train = info["train"]
	var kind := tr.service.kind
	var c := grade_color(kind)
	var top := line_h * (r + 1)
	if tr.is_limited():
		var blink := (Time.get_ticks_msec() / 400) % 2 == 0
		draw_rect(Rect2(0, top + 1, 2, line_h - 2), LedStyle.RED if blink else Color.WHITE)
	var x := 4.0
	var sf := UiFit.SMALL_FONT
	var ss := UiFit.SMALL_SIZE
	draw_string(font, Vector2(x, y), prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, c)
	x += font.get_string_size(prefix + "  ", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var label := tr.service.kind_label()
	var badge_w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 6.0
	var badge := Rect2(x, top + 2, badge_w, line_h - 4)
	if kind == ServicePattern.Kind.DIRECT:
		draw_rect(badge, LedStyle.RED)   # 직통: 빨간 바탕
		draw_string(font, Vector2(x + 3, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
	elif kind == ServicePattern.Kind.SPECIAL:
		draw_rect(badge, LedStyle.RED, false, 2.0)   # 특급: 빨간 테두리 상자
		draw_string(font, Vector2(x + 3, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
	else:
		draw_rect(badge, c, false, 1.0)
		draw_string(font, Vector2(x + 3, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, c)
	x += badge_w + 4.0
	var dest := tr.dest_label if tr.dest_label.ends_with("순환") else tr.dest_label + "행"
	var df: Font = font
	var ds := font_size
	if font.get_string_size(dest, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > size.x * 0.3:
		df = sf
		ds = ss
	draw_string(df, Vector2(x, y), dest, HORIZONTAL_ALIGNMENT_LEFT, -1, ds, c)
	x += df.get_string_size(dest, HORIZONTAL_ALIGNMENT_LEFT, -1, ds).x + 6.0
	var eta := _eta_text(info, session.station_id, session.clock.time_sec)
	var eta_w := font.get_string_size(eta, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(0, y), eta, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 4, font_size, c)
	# 앞으로 설 정차역들
	var avail := size.x - 8.0 - eta_w - x
	if avail < 40.0:
		return
	var names := LedBoard.upcoming_stop_names(tr, tr.index_of(session.station_id), session.network)
	if names.is_empty():
		return
	var pages := LedBoard.stop_pages(names, avail, sf, ss)
	var page: String = pages[(Time.get_ticks_msec() / 1800) % pages.size()]
	draw_string(sf, Vector2(x, y - 1), page, HORIZONTAL_ALIGNMENT_LEFT, avail, ss, Color("e8f0ff"))


## 이 역(i) 다음부터 설 역 이름들. 쾌속처럼 앞쪽 몇 역을 연달아 모두 서면 "○○까지 각역" 하나로 줄인다.
static func upcoming_stop_names(tr: Train, i: int, net: RailNetwork) -> PackedStringArray:
	var names := PackedStringArray()
	var n := tr.stops.size()
	var run_end := i
	while run_end + 1 < n and tr.stops_at_index(run_end + 1):
		run_end += 1
	var start := i + 1
	if run_end - i >= 3 and run_end < n - 1:
		names.append("%s까지 각역" % net.station_name(tr.station_at(run_end)))
		start = run_end + 1
	elif run_end == n - 1 and run_end - i >= 3:
		names.append("종착 %s까지 각역" % net.station_name(tr.station_at(run_end)))
		return names
	for j in range(start, n):
		if tr.stops_at_index(j):
			names.append(net.station_name(tr.station_at(j)))
	return names


## 정차역 목록을 폭에 맞춰 쪽으로 나눈다: "정차역: 노량진-신길-구로", "가산디지털단지-금정-…"
static func stop_pages(names: PackedStringArray, width: float, f: Font, fs: int) -> PackedStringArray:
	var pages := PackedStringArray()
	var cur := "정차역: "
	var first := true
	for k in names.size():
		var piece := names[k] if first else "-" + names[k]
		if not first and f.get_string_size(cur + piece, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			pages.append(cur + "-")
			cur = names[k]
		else:
			cur += piece
		first = false
	pages.append(cur)
	return pages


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
