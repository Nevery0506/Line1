class_name Crowd
extends RefCounted
## 화면 안의 승객 무리. 승강장/차내 화면이 하나씩 가지고 있다.
## 대기 → (문이 열리면) 탑승/하차 → 퇴장 흐름을 처리한다.

var people: Array[Person] = []
var rng := RandomNumberGenerator.new()
var spots: PackedFloat32Array = PackedFloat32Array()  ## 서 있을 수 있는 x 위치들
var lanes: int = 2
var width: float = 640.0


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


## 빈 자리 근처에 사람을 바로 세운다 (화면 처음 그릴 때).
func fill(count: int) -> void:
	for k in count:
		var p := Person.new(rng.randi(), _free_spot(), rng.randi_range(0, lanes - 1))
		p.state = Person.State.WAIT
		people.append(p)


## 화면 가장자리에서 걸어 들어오게 한다.
func spawn_walk_in(count: int) -> void:
	for k in count:
		var from_left := rng.randf() < 0.5
		var p := Person.new(rng.randi(), -10.0 if from_left else width + 10.0, rng.randi_range(0, lanes - 1))
		p.target_x = _free_spot()
		p.state = Person.State.WALK
		people.append(p)


## 문 위치에서 나와 화면 밖으로 걸어간다 (하차).
func spawn_alight(door_xs: PackedFloat32Array, count: int) -> void:
	if door_xs.is_empty():
		return
	for k in count:
		var dx := door_xs[rng.randi_range(0, door_xs.size() - 1)] + rng.randf_range(-4, 4)
		var p := Person.new(rng.randi(), dx, 0)
		p.target_x = -20.0 if rng.randf() < 0.5 else width + 20.0
		p.state = Person.State.LEAVE
		people.append(p)


## 기다리던 사람들이 가장 가까운 문으로 걸어가 탄다. ratio: 탈 사람 비율.
func board_all(door_xs: PackedFloat32Array, ratio: float = 1.0) -> void:
	if door_xs.is_empty():
		return
	for p in people:
		if p.is_player or (p.state != Person.State.WAIT and p.state != Person.State.WALK):
			continue
		if rng.randf() > ratio:
			continue
		p.target_x = _nearest(door_xs, p.x)
		p.state = Person.State.BOARD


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
			p.target_x = _nearest(door_xs, p.x)
			p.state = Person.State.BOARD   # 문에 닿으면 사라진다


## 문에서 나타나 빈 자리로 걸어간다 (차내 화면 탑승객).
func enter_from_doors(door_xs: PackedFloat32Array, count: int) -> void:
	if door_xs.is_empty():
		return
	for k in count:
		var p := Person.new(rng.randi(), door_xs[rng.randi_range(0, door_xs.size() - 1)], rng.randi_range(0, lanes - 1))
		p.target_x = _free_spot()
		p.state = Person.State.WALK
		people.append(p)


## 이동 처리. doors_open이 false면 BOARD 상태인 사람은 문 앞에서 기다린다.
func update(game_dt: float, doors_open: bool) -> void:
	var remove: Array[Person] = []
	for p in people:
		if p.state == Person.State.SIT or p.state == Person.State.WAIT:
			continue
		var arrived := p.step(game_dt)
		if not arrived:
			continue
		match p.state:
			Person.State.WALK:
				p.state = Person.State.WAIT
			Person.State.BOARD:
				if doors_open:
					remove.append(p)
			Person.State.LEAVE:
				remove.append(p)
	for p in remove:
		people.erase(p)


## 뒷줄부터 그려야 앞사람이 앞에 보인다.
func sorted_for_draw() -> Array[Person]:
	var out: Array[Person] = []
	out.assign(people)
	out.sort_custom(func(a: Person, b: Person) -> bool: return a.lane > b.lane)
	return out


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
