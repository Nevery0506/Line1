class_name Crowd
extends RefCounted
## 화면 안의 승객 무리. 승강장/차내 화면이 하나씩 가지고 있다.
## 대기 → (문이 열리면) 탑승/하차 → 퇴장 흐름을 처리한다.
## queue_mode(승강장)에서는 문 양옆 줄(spot)마다 앞에서부터 줄을 선다: lane = 줄에서의 순서(0이 맨 앞).

const AMBIENT_ACTS := ["look", "look", "earphone", "doze"]   ## 진상이 아닌 일상 동작

var people: Array[Person] = []
var rng := RandomNumberGenerator.new()
var spots: PackedFloat32Array = PackedFloat32Array()  ## 서 있을 수 있는 x 위치들 (queue_mode에서는 줄 위치)
var lanes: int = 2
var width: float = 640.0
var queue_mode: bool = false
var max_depth: int = 5          ## 줄 하나에 설 수 있는 최대 인원
var ambient_chance: float = 0.25


func _init(seed_value: int = 0) -> void:
	rng.seed = seed_value


func clear() -> void:
	people.clear()


func waiting_count() -> int:
	var n := 0
	for p in people:
		if p.state == Person.State.WAIT or p.state == Person.State.WALK:
			n += 1
	return n


func _new_person(x: float, lane: int) -> Person:
	var p := Person.new(rng.randi(), x, lane)
	if rng.randf() < ambient_chance:
		p.act = AMBIENT_ACTS[rng.randi_range(0, AMBIENT_ACTS.size() - 1)]
	p.anim_t = rng.randf() * 3.0
	return p


## 빈 자리 근처에 사람을 바로 세운다 (화면 처음 그릴 때).
func fill(count: int) -> void:
	for k in count:
		var p := _new_person(0.0, rng.randi_range(0, lanes - 1))
		if queue_mode:
			if not join_queue(p):
				break
			p.x = p.target_x
		else:
			p.x = _free_spot()
			p.target_x = p.x
		p.state = Person.State.WAIT
		people.append(p)


## 화면 가장자리에서 걸어 들어오게 한다 (승강장에서는 가장 짧은 줄 뒤에 선다).
func spawn_walk_in(count: int) -> void:
	for k in count:
		var from_left := rng.randf() < 0.5
		var p := _new_person(-10.0 if from_left else width + 10.0, rng.randi_range(0, lanes - 1))
		if queue_mode:
			if not join_queue(p):
				return
		else:
			p.target_x = _free_spot()
		p.state = Person.State.WALK
		people.append(p)


## 줄 번호별 인원
func queue_counts() -> PackedInt32Array:
	var counts := PackedInt32Array()
	counts.resize(spots.size())
	for p in people:
		if p.spot >= 0 and p.spot < spots.size() and (p.state == Person.State.WAIT or p.state == Person.State.WALK):
			counts[p.spot] += 1
	return counts


## 가장 짧은 줄 맨 뒤에 세운다. 줄이 다 차 있으면 false.
func join_queue(p: Person) -> bool:
	if spots.is_empty():
		return false
	var counts := queue_counts()
	var best := -1
	for i in spots.size():
		if counts[i] >= max_depth:
			continue
		if best < 0 or counts[i] < counts[best] or (counts[i] == counts[best] and rng.randf() < 0.35):
			best = i
	if best < 0:
		return false
	p.spot = best
	p.lane = counts[best]
	p.target_x = spots[best] + rng.randf_range(-1.5, 1.5)
	return true


## 앞사람이 빠지면 뒷사람이 한 칸씩 앞으로
func compact_queues() -> void:
	var by_spot: Dictionary = {}
	for p in people:
		if p.spot >= 0 and (p.state == Person.State.WAIT or p.state == Person.State.WALK):
			if not by_spot.has(p.spot):
				by_spot[p.spot] = []
			(by_spot[p.spot] as Array).append(p)
	for spot: int in by_spot:
		var list: Array = by_spot[spot]
		list.sort_custom(func(a: Person, b: Person) -> bool: return a.lane < b.lane)
		for k in list.size():
			(list[k] as Person).lane = k


## 문에서 한 명씩 내려(서서히 나타나며 문턱을 내려온다) 줄 선 사람들 앞쪽(카메라 쪽)으로 흩어진다.
## 돌려주는 값: 하차가 다 끝나는 데 걸리는 시간(게임 초) → 기다리던 사람들은 그 뒤에 탄다
func spawn_alight(door_xs: PackedFloat32Array, count: int) -> float:
	if door_xs.is_empty():
		return 0.0
	var per_door: Dictionary = {}
	var longest := 0.0
	for k in count:
		var di := rng.randi_range(0, door_xs.size() - 1)
		var order: int = per_door.get(di, 0)
		per_door[di] = order + 1
		var dx := door_xs[di] + rng.randf_range(-3, 3)
		var p := _new_person(dx, max_depth + rng.randi_range(0, 1) if queue_mode else 0)
		p.lane_vis = 0.0                      # 스크린도어 바로 앞에서 나와 앞쪽으로 걸어 나온다
		p.target_x = -20.0 if rng.randf() < 0.5 else width + 20.0
		p.state = Person.State.LEAVE
		p.speed *= 1.4
		p.delay = order * 0.7 + rng.randf_range(0.0, 0.3)   # 한 문에서 차례차례
		p.start_door(true)
		longest = maxf(longest, p.delay + Person.DOOR_ANIM_SEC)
		people.append(p)
	return longest


## 기다리던 사람들이 가장 가까운 문으로 걸어가 탄다. ratio: 탈 사람 비율.
## after: 내리는 사람이 다 내릴 때까지 기다리는 시간. 줄 맨 앞사람부터 차례로 들어간다.
func board_all(door_xs: PackedFloat32Array, ratio: float = 1.0, after: float = 0.0) -> void:
	if door_xs.is_empty():
		return
	for p in people:
		if p.is_player or (p.state != Person.State.WAIT and p.state != Person.State.WALK):
			continue
		if rng.randf() > ratio:
			continue
		p.target_x = _nearest(door_xs, p.x)
		p.state = Person.State.BOARD
		p.delay = after + p.lane * 0.8 + rng.randf_range(0.0, 0.4)
		p.lane = 0
		p.spot = -1


## 일부 사람을 문 쪽으로 보내 내리게 한다 (차내 화면).
func leave_some(door_xs: PackedFloat32Array, ratio: float) -> void:
	if door_xs.is_empty():
		return
	for p in people:
		if p.is_player or p.state == Person.State.BOARD or p.state == Person.State.LEAVE:
			continue
		if rng.randf() < ratio:
			if p.state == Person.State.SIT:
				# 앉아 있던 사람이 일어나면 서 있는 줄로 옮긴다 (안 그러면 좌석 높이에 떠 보인다)
				p.lane = rng.randi_range(0, lanes - 1)
				p.lane_vis = -1.0
			p.target_x = _nearest(door_xs, p.x)
			p.state = Person.State.BOARD   # 문에 닿으면 문턱을 넘어 사라진다
			p.lane = lanes - 1               # 문(뒤쪽 벽)으로 걸어간다
			p.delay = rng.randf_range(0.0, 1.5)


## 문에서 나타나 빈 자리로 걸어간다 (차내 화면 탑승객). seat_xs가 있으면 그 자리로 가서 앉는다.
func enter_from_doors(door_xs: PackedFloat32Array, count: int, seat_xs: PackedFloat32Array = PackedFloat32Array()) -> void:
	if door_xs.is_empty():
		return
	var seats := Array(seat_xs)
	seats.shuffle()
	var per_door: Dictionary = {}
	for k in count:
		var di := rng.randi_range(0, door_xs.size() - 1)
		var order: int = per_door.get(di, 0)
		per_door[di] = order + 1
		var p := _new_person(door_xs[di] + rng.randf_range(-3, 3), rng.randi_range(0, lanes - 1))
		p.lane_vis = float(lanes)          # 문(뒤쪽)에서 나타나 자기 자리로 걸어 나온다
		p.delay = order * 0.6 + rng.randf_range(0.0, 0.3)
		p.start_door(true)
		if not seats.is_empty():
			p.target_x = seats.pop_back()
			p.sit_on_arrive = true
		else:
			p.target_x = _free_spot()
		p.state = Person.State.WALK
		people.append(p)


## 이동 처리. doors_open이 false면 BOARD 상태인 사람은 문 앞에서 기다린다.
func update(game_dt: float, doors_open: bool) -> void:
	var remove: Array[Person] = []
	for p in people:
		p.anim_t += game_dt
		if p.delay > 0.0:
			p.delay -= game_dt
			continue
		if p.door_t >= 0.0:
			# 문 드나들기: 나오는 사람은 다 나온 뒤에 걷기 시작, 들어가는 사람은 다 들어가면 사라진다
			if p.tick_door(game_dt) and not p.emerge:
				remove.append(p)
			continue
		if p.state != Person.State.SIT:
			p.update_lane_vis(game_dt)
		if p.state == Person.State.SIT or p.state == Person.State.WAIT:
			continue
		var arrived := p.step(game_dt)
		if not arrived:
			continue
		match p.state:
			Person.State.WALK:
				if p.sit_on_arrive:
					p.sit_on_arrive = false
					p.state = Person.State.SIT
					p.lane = 9
					p.lane_vis = -1.0
				else:
					p.state = Person.State.WAIT
			Person.State.BOARD:
				if doors_open:
					p.start_door(false)
			Person.State.LEAVE:
				remove.append(p)
	for p in remove:
		people.erase(p)
	if queue_mode:
		compact_queues()


## 그리는 순서: back_first(차내)면 뒷줄(lane 큰 쪽)부터, 아니면(승강장 줄) 앞줄(스크린도어 쪽)부터.
func sorted_for_draw(back_first: bool = true) -> Array[Person]:
	var out: Array[Person] = []
	out.assign(people)
	if back_first:
		out.sort_custom(func(a: Person, b: Person) -> bool: return a.lane > b.lane)
	else:
		out.sort_custom(func(a: Person, b: Person) -> bool: return a.lane < b.lane)
	return out


## 진상 동작을 맡을 사람: 기준 x에서 가장 가까운 사람 (sitting이면 앉은 사람 중에서)
func nearest_to(x: float, sitting: bool) -> Person:
	var best: Person = null
	for p in people:
		if p.is_player or p.state == Person.State.LEAVE or p.state == Person.State.BOARD:
			continue
		if sitting != (p.state == Person.State.SIT):
			continue
		if best == null or absf(p.x - x) < absf(best.x - x):
			best = p
	return best


func _free_spot() -> float:
	if spots.is_empty():
		return rng.randf_range(20.0, width - 20.0)
	return spots[rng.randi_range(0, spots.size() - 1)] + rng.randf_range(-10.0, 10.0)


static func _nearest(xs: PackedFloat32Array, x: float) -> float:
	var best := xs[0]
	for v in xs:
		if absf(v - x) < absf(best - x):
			best = v
	return best
