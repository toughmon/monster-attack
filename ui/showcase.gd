class_name Showcase
extends Arena
## 메뉴 뒤에 펼쳐지는 진짜 전장. 성문 앞에 영웅 넷이 서 있고 카메라가 천천히 움직인다.

const _GAP := 2.5
const _LINE_Z := 23.0

## 가까이 비출 영웅. 비어 있으면 모두를 비춘다.
var focus: StringName = &"":
	set(v):
		focus = v
		_since = 0.0

var _rigs: Dictionary[StringName, Rig] = {}
var _eye := Camera3D.new()
var _since := 0.0
var _act_t := 2.0
var _from := Vector3.ZERO
var _to := Vector3.ZERO


func _ready() -> void:
	stage = Db.STAGES[Nav.stage_index]
	add_child(terrain)
	terrain.setup(stage)
	add_child(fx)
	fx.terrain = terrain
	player = Player.new() # 날씨와 풀이 이 자리를 기준으로 움직인다
	player.arena = self
	player.position = Vector3(0, -50, 20)
	add_child(player)
	director = Director.new(self)
	add_child(scenery)
	scenery.setup(self)
	scenery.sun.rotation_degrees = Vector3(-30, 155, 0) # 영웅들이 이쪽을 보고 서 있으니 얼굴에 해가 들게 한다
	scenery.sun.light_energy *= 0.8 # 정면으로 빛을 받는 성벽이 하얗게 뜨지 않게
	for i in Db.HEROES.size():
		var hero := Db.HEROES[i]
		var r := Rig.new(hero.id, hero.height)
		add_child(r)
		var x := (i - (Db.HEROES.size() - 1) / 2.0) * _GAP
		r.position = terrain.at(x, _LINE_Z + absf(x) * 0.22)
		r.rotation.y = -x * 0.05
		_rigs[hero.id] = r
	_eye.fov = 40.0
	_eye.far = 220.0
	add_child(_eye)
	_eye.make_current()
	_frame(1.0)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	clock += dt
	_since += dt
	_act_t -= dt
	for id in _rigs:
		var r := _rigs[id]
		var on := id == focus
		r.guard = move_toward(r.guard, 1.0 if on and _act_t < 1.2 else 0.0, dt * 4.0)
		r.tick(dt)
	if focus and _act_t <= 0.0: # 고른 영웅은 가끔 무기를 휘둘러 본다
		_act_t = 3.4
		var moves: Array[StringName] = []
		moves.assign({ &"elf-archer": [&"bow"], &"mage": [&"cast", &"raise"], &"dwarf-cannoneer": [&"cannon"], &"swordsman": [&"cut1", &"cut3", &"spin"] }[focus])
		_rigs[focus].play(moves.pick_random())
	scenery.tick(dt)
	fx.tick(dt)
	_frame(minf(1.0, dt * 3.5))


func _exit_tree() -> void:
	view.queue_free() # 전투용 카메라는 쓰지 않는다


## 카메라를 지금 비출 곳으로 k만큼 옮긴다.
func _frame(k: float) -> void:
	var at := terrain.at(0, _LINE_Z) + Vector3(0, 1.25, 0)
	var eye := at + Vector3(sin(clock * 0.16) * 1.3, 0.35, -8.9)
	if focus:
		var r := _rigs[focus]
		at = r.position + Vector3(0, r.height * 0.56, 0) + Vector3(-0.25, 0, 0)
		eye = at + Vector3(sin(clock * 0.3) * 0.5 - 0.5, 0.42, -4.6)
	_from = _from.lerp(eye, k)
	_to = _to.lerp(at, k)
	_eye.look_at_from_position(_from, _to)


## 강화하거나 골랐을 때 빛 기둥을 올린다.
func cheer(id: StringName) -> void:
	var r := _rigs[id]
	fx.heal(r.position)
	fx.ring(r.position, 2.2, Color("ffd873"), 0.5)
	r.play(&"raise")
