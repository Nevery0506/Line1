class_name StationArt
extends RefCounted
## 지하철 역사 공통 그림: 붉은 벽돌 벽, 호선 색 띠, 둥근 역명판 (실제 서울 지하철 역명판을 본뜸).
## 승강장 화면(PlatformView)과 열차 창밖(TrainView)이 같은 그림을 쓴다 → 모든 역이 같은 모습.

const MORTAR := Color("2a1d19")
const BRICK_A := Color("6a3224")
const BRICK_B := Color("84432f")
const BRICK_W := 13.0
const BRICK_H := 5.0


## 벽돌 벽. anchor_x: 무늬의 기준 x (승강장과 함께 움직이게). dim: 0이면 그대로, 1에 가까울수록 어둡게
static func draw_bricks(ci: CanvasItem, r: Rect2, anchor_x: float, dim: float = 0.0) -> void:
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return
	ci.draw_rect(r, MORTAR.darkened(dim))
	var row := int(floor(r.position.y / BRICK_H))
	var y := row * BRICK_H
	while y < r.end.y:
		var off := anchor_x + (BRICK_W * 0.5 if row % 2 != 0 else 0.0)
		var k := int(floor((r.position.x - off) / BRICK_W))
		var x := off + k * BRICK_W
		while x < r.end.x:
			var br := Rect2(x, y, BRICK_W - 1.0, BRICK_H - 1.0).intersection(r)
			if br.size.x > 0.0 and br.size.y > 0.0:
				var h := absi((k * 73856093) ^ (row * 19349663)) % 100
				var c := BRICK_A.lerp(BRICK_B, float(h) / 100.0)
				ci.draw_rect(br, c.darkened(dim))
			x += BRICK_W
			k += 1
		y += BRICK_H
		row += 1
	# 조명 아래쪽이 밝고 위·아래 끝은 어둡게
	var bands := 6
	for b in bands:
		var a := 0.32 * (1.0 - float(b) / bands)
		var hgt := r.size.y * 0.08
		ci.draw_rect(Rect2(r.position.x, r.position.y + b * hgt, r.size.x, hgt), Color(0, 0, 0, a))


## 둥근 역명판 (흰 바탕 + 호선 색 테두리 + 번호 동그라미). big: 승강장 화면용 큰 글씨
static func draw_pill(ci: CanvasItem, r: Rect2, name: String, name_en: String, code: String, lc: Color, font: Font, big: bool) -> void:
	_pill(ci, r, lc)
	var bw := 3.0 if big else 2.0
	_pill(ci, r.grow(-bw), Color.WHITE)
	var rad := r.size.y * 0.5 - bw
	var cc := Vector2(r.position.x + bw + rad + (2.0 if big else 1.0), r.get_center().y)
	var cr := rad * (0.78 if big else 0.7)
	ci.draw_circle(cc, cr, lc)
	var label := code if not code.is_empty() else ""
	var fs := 12 if big else 8
	if big and label.length() > 3:
		fs = 10
	if not big:
		label = label if label.length() <= 3 else ""
	if not label.is_empty():
		ci.draw_string(font, Vector2(cc.x - cr, cc.y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, cr * 2.0, fs, Color.WHITE)
	var tx := cc.x + cr + 2.0
	var tw := r.end.x - bw - rad * 0.6 - tx
	if big:
		ci.draw_string(font, Vector2(tx, r.position.y + r.size.y * 0.58), name, HORIZONTAL_ALIGNMENT_CENTER, tw, 20, Color("111111"))
		if not name_en.is_empty():
			ci.draw_string(font, Vector2(tx, r.position.y + r.size.y * 0.84), name_en, HORIZONTAL_ALIGNMENT_CENTER, tw, 10, Color("444444"))
	else:
		ci.draw_string(font, Vector2(tx, r.position.y + r.size.y * 0.5 + 4.0), name, HORIZONTAL_ALIGNMENT_CENTER, tw, 11, Color("111111"))


static func _pill(ci: CanvasItem, r: Rect2, c: Color) -> void:
	var rad := r.size.y * 0.5
	ci.draw_rect(Rect2(r.position.x + rad, r.position.y, r.size.x - rad * 2.0, r.size.y), c)
	ci.draw_circle(Vector2(r.position.x + rad, r.get_center().y), rad, c)
	ci.draw_circle(Vector2(r.end.x - rad, r.get_center().y), rad, c)


## 띠 위의 옆 역 안내: [번호 동그라미] 이름, arrow가 있으면 그 방향 화살표 (← 또는 →)
static func draw_band_label(ci: CanvasItem, band: Rect2, x: float, right_align: bool, name: String, code: String, lc: Color, font: Font, arrow: String) -> void:
	var fs := 11
	var cy := band.get_center().y
	var text := name
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var aw := font.get_string_size(arrow + " ", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if not arrow.is_empty() else 0.0
	var cfs := 9
	var cw := font.get_string_size(code, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs).x + 8.0 if not code.is_empty() else 0.0
	var total := aw + cw + tw
	var x0 := x - total if right_align else x
	var cx := x0
	if arrow == "←":
		ci.draw_string(font, Vector2(cx, cy + 4), arrow, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		cx += aw
	if not code.is_empty():
		var tag := Rect2(cx, cy - 5.5, cw - 3.0, 11)
		_pill(ci, tag, Color.WHITE)
		ci.draw_string(font, Vector2(tag.position.x, cy + 3.5), code, HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, cfs, lc)
		cx += cw
	ci.draw_string(font, Vector2(cx, cy + 4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	cx += tw
	if arrow == "→":
		ci.draw_string(font, Vector2(cx + 3, cy + 4), arrow, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


# ── 지상 풍경: 빌딩 숲 ───────────────────────────────────────

## 도시 스카이라인 두 겹. far_off/mid_off: 먼 층·가까운 층의 가로 이동량(달리는 동안 서로 다른 속도로 흐른다).
## 건물마다 높이·폭·종류(아파트·사무 빌딩·낮은 상가)·옥상(물탱크·안테나)·창문이 정해져 있고, 밤에는 창문 일부가 켜진다.
static func draw_city(ci: CanvasItem, r: Rect2, far_off: float, mid_off: float, sky: Color, seed: int = 0) -> void:
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return
	var night := clampf((0.55 - sky.v) / 0.3, 0.0, 1.0)
	_city_layer(ci, r, far_off, 26.0, 0.42, 0.95, sky.lerp(Color("5d6b80"), 0.35).darkened(0.12), seed + 101, night * 0.6, false)
	_city_layer(ci, r, mid_off, 34.0, 0.22, 0.78, sky.lerp(Color("3f4756"), 0.62), seed + 7, night, true)


static func _h(k: int, salt: int) -> int:
	return absi((k * 73856093) ^ (salt * 19349663) ^ 0x5bd1e995) % 1000


static func _city_layer(ci: CanvasItem, r: Rect2, off: float, slot: float, hmin: float, hmax: float, base: Color, salt: int, night: float, detail: bool) -> void:
	var k := int(floor((r.position.x + off) / slot)) - 1
	var x := k * slot - off
	while x < r.end.x:
		var h1 := _h(k, salt)
		var h2 := _h(k, salt + 1)
		var kind := h2 % 4            # 0·1 사무 빌딩, 2 아파트, 3 낮은 상가
		var bw := slot * (0.55 + float(h1 % 40) / 100.0)
		var frac := hmin + (hmax - hmin) * float(h2 % 100) / 100.0
		if kind == 3:
			frac *= 0.55
		var bh := roundf(r.size.y * frac)
		var bx := roundf(x + (slot - bw) * 0.5)
		var top := r.end.y - bh
		var c := base.darkened(float(h1 % 3) * 0.05)
		_rect(ci, Rect2(bx, top, bw, bh), r, c)
		if detail:
			_building_detail(ci, Rect2(bx, top, bw, bh), r, c, kind, h1, night)
		elif h1 % 5 == 0:
			_rect(ci, Rect2(bx + bw * 0.5, top - 5, 1, 5), r, c)   # 먼 빌딩 안테나
		x += slot
		k += 1


static func _building_detail(ci: CanvasItem, b: Rect2, clip: Rect2, c: Color, kind: int, h: int, night: float) -> void:
	var win := c.lightened(0.18)
	var lit := Color("ffd77a")
	# 옥상: 테두리, 물탱크 또는 안테나
	_rect(ci, Rect2(b.position.x, b.position.y, b.size.x, 1), clip, c.lightened(0.12))
	if h % 3 == 0:
		_rect(ci, Rect2(b.position.x + 3, b.position.y - 4, 6, 4), clip, c.darkened(0.1))
	elif h % 3 == 1:
		_rect(ci, Rect2(b.end.x - 5, b.position.y - 7, 1, 7), clip, c.darkened(0.1))
	match kind:
		2:
			# 아파트: 층마다 가로 줄(복도·베란다)과 동 번호 자리
			var y := b.position.y + 4
			var floor_i := 0
			while y < b.end.y - 2:
				_rect(ci, Rect2(b.position.x + 1, y, b.size.x - 2, 1), clip, c.lightened(0.1))
				if night > 0.0:
					var wx := b.position.x + 2
					var col := 0
					while wx < b.end.x - 3:
						if (h + floor_i * 7 + col * 13) % 5 < 2:
							_rect(ci, Rect2(wx, y - 2, 2, 2), clip, win.lerp(lit, night))
						wx += 4
						col += 1
				y += 3
				floor_i += 1
		3:
			# 낮은 상가: 간판 띠
			_rect(ci, Rect2(b.position.x + 1, b.position.y + 2, b.size.x - 2, 2), clip, Color("c94f4f") if h % 2 == 0 else Color("3f7fbf"))
		_:
			# 사무 빌딩: 창문 격자
			var wy := b.position.y + 3
			var row := 0
			while wy < b.end.y - 3:
				var wx := b.position.x + 2
				var col := 0
				while wx < b.end.x - 2:
					var on := night > 0.0 and (h + row * 31 + col * 17) % 9 < 3
					_rect(ci, Rect2(wx, wy, 1, 2), clip, win.lerp(lit, night) if on else win)
					wx += 3
					col += 1
				wy += 4
				row += 1


static func _rect(ci: CanvasItem, rr: Rect2, clip: Rect2, c: Color) -> void:
	var x := rr.intersection(clip)
	if x.size.x > 0.0 and x.size.y > 0.0:
		ci.draw_rect(x, c)
