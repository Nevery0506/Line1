class_name VillainActor
extends RefCounted
## 진상 이벤트가 일어나면 플레이어 근처 승객 하나가 그 진상을 "연기"한다 (Person.act 동작 + 머리 위 "!").
## 이벤트가 끝나도 LINGER_SEC 동안은 동작을 이어 가다가 원래대로 돌아간다.
## - motion: 진상 데이터(villains.json)의 동작 이름, actor_seated: 앉은 승객이 연기
## - vendor/flyer는 화면 끝에서 걸어 들어와 지나가고, pigeon은 비둘기가 나타나며, cut은 내 줄 앞으로 끼어든다.

const LINGER_SEC := 20.0

var crowd: Crowd
var actor: Person = null
var _event: Dictionary = {}
var _until: float = -1.0
var _temp: bool = false     ## 연기하려고 새로 등장한 사람(비둘기·판매원)


func _init(c: Crowd) -> void:
	crowd = c


func update(session: GameSession, player: Person) -> void:
	var t := session.clock.time_sec
	var ev := session.active_event
	if not ev.is_empty() and ev != _event:
		_finish_actor()
		_event = ev
		_start(ev, player)
	elif ev.is_empty() and not _event.is_empty():
		_event = {}
		_until = t + LINGER_SEC
		if actor != null:
			actor.alert = false
	if _event.is_empty() and _until > 0.0 and t >= _until:
		_finish_actor()


func _start(ev: Dictionary, player: Person) -> void:
	var motion := str(ev.get("motion", ""))
	if motion.is_empty():
		return
	_until = -1.0
	match motion:
		"pigeon":
			actor = Person.new(crowd.rng.randi(), player.x + 40.0, crowd.max_depth + 1 if crowd.queue_mode else 0)
			actor.target_x = player.x + 14.0
			actor.state = Person.State.WALK
			actor.speed = 6.0
			_temp = true
			crowd.people.append(actor)
		"vendor", "flyer":
			var from_left := crowd.rng.randf() < 0.5
			actor = Person.new(crowd.rng.randi(), -10.0 if from_left else crowd.width + 10.0, crowd.lanes - 1)
			actor.target_x = crowd.width + 20.0 if from_left else -20.0
			actor.state = Person.State.LEAVE
			actor.speed = 7.0
			_temp = true
			crowd.people.append(actor)
		"cut":
			actor = _pick(player, false)
			if actor != null and player.spot >= 0:
				# 내 줄, 내 바로 앞으로 끼어든다
				actor.spot = player.spot
				actor.lane = player.lane
				player.lane += 1
				actor.target_x = player.x
				actor.state = Person.State.WALK
		_:
			actor = _pick(player, bool(ev.get("actor_seated", false)))
	if actor != null:
		actor.act = motion
		actor.alert = true
		actor.anim_t = 0.0


func _pick(player: Person, seated: bool) -> Person:
	var p := crowd.nearest_to(player.x, seated)
	if p == null and seated:
		p = crowd.nearest_to(player.x, false)
	return p


func _finish_actor() -> void:
	if actor != null:
		actor.alert = false
		if _temp:
			actor.state = Person.State.LEAVE
			actor.target_x = -30.0 if actor.x < crowd.width * 0.5 else crowd.width + 30.0
		else:
			actor.act = ""
	actor = null
	_temp = false
	_until = -1.0
