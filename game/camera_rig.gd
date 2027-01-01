class_name CameraRig
extends Node3D
## 어깨너머 카메라. 조준하면 다가가고, 쏘면 들리고, 터지면 흔들린다.

const _FOV := 62.0
const _AIM_FOV := 42.0

var camera := Camera3D.new()

var _arena: Arena
var _anchor := Vector3.ZERO
var _aim := 0.0
var _far := 4.2
var _trauma := 0.0
var _kick := 0.0
var _kick_v := 0.0
var _rush := 0.0
var _roll := 0.0
var _clock := 0.0
var _noise := FastNoiseLite.new()


func _init() -> void:
	camera.fov = _FOV
	camera.near = 0.08
	camera.far = 220.0
	_noise.frequency = 1.0
	add_child(camera)


func follow(arena: Arena) -> void:
	_arena = arena
	_anchor = arena.player.position
	camera.make_current()
	tick(0.0)


func shake(power: float) -> void:
	_trauma = minf(1.0, _trauma + power)


func kick(power: float) -> void:
	_kick_v += power * 1.5


func tick(dt: float) -> void:
	var p := _arena.player
	_clock += dt
	_trauma = maxf(0.0, _trauma - dt * 1.7)
	_kick_v += (-_kick * 190.0 - _kick_v * 19.0) * dt
	_kick += _kick_v * dt
	_aim = lerpf(_aim, 1.0 if p.aiming else 0.0, minf(1.0, dt * 13.0))
	var sprint := clampf((Vector2(p.velocity.x, p.velocity.z).length() - 7.5) / 8.0, 0.0, 1.0)
	_rush = lerpf(_rush, sprint, minf(1.0, dt * 9.0))
	var strafe := (Basis(Vector3.UP, -p.yaw) * p.velocity).x
	_roll = lerpf(_roll, -strafe * 0.0022, minf(1.0, dt * 6.0))

	# 발은 바로 따라가고 높이만 부드럽게 따라가야 계단 같은 땅에서도 화면이 튀지 않는다
	_anchor.x = p.position.x
	_anchor.z = p.position.z
	_anchor.y = lerpf(_anchor.y, p.position.y, minf(1.0, dt * 14.0)) if dt > 0.0 else p.position.y
	var turn := Basis(Vector3.UP, p.yaw) * Basis(Vector3.RIGHT, p.pitch)
	var head := _anchor + Vector3(0, p.tall * 0.5 + lerpf(0.78, 0.62, _aim), 0)
	var side := Basis(Vector3.UP, p.yaw).x * lerpf(0.95, 0.72, _aim)
	var want := lerpf(4.3 if p.hero.id != &"swordsman" else 5.0, 2.3, _aim) + _rush * 0.5 + maxf(0.0, -p.pitch) * 0.9
	var reach := _clear_distance(head + side, turn.z, want)
	_far = reach if reach < _far else lerpf(_far, reach, minf(1.0, dt * 6.0)) if dt > 0.0 else reach
	var at := head + side + turn.z * _far
	at.y = maxf(at.y, _arena.terrain.height(at.x, at.z) + 0.45)

	var s := _trauma * _trauma
	var wave := func(k: float) -> float: return _noise.get_noise_2d(_clock * 26.0, k * 50.0)
	camera.position = at + turn * Vector3(wave.call(1.0), wave.call(2.0), 0) * s * 0.55
	camera.basis = turn * Basis.from_euler(Vector3(_kick * 0.055 + wave.call(3.0) * s * 0.07, wave.call(4.0) * s * 0.07, _roll + wave.call(5.0) * s * 0.06))
	camera.fov = lerpf(_FOV, _AIM_FOV, _aim) + _rush * 7.0 + _kick * 2.0
	p.rig.visible = not p.dead and _far > 0.85


## 벽과 언덕에 막히지 않는 거리. 평평한 땅에 걸리는 것은 막힌 것으로 보지 않는다.
## 위를 올려다볼 때마다 카메라가 뒤통수에 달라붙기 때문에, 그때는 거리를 지키고 높이만 땅 위로 올린다.
func _clear_distance(from: Vector3, back: Vector3, want: float) -> float:
	var wall := Terrain.GATE_Z - 0.5
	if back.z > 0.01 and from.z + back.z * want > wall:
		want = maxf(0.5, (wall - from.z) / back.z)
	for i in range(1, 9):
		var p := from + back * want * i / 8.0
		var floor_y := _arena.terrain.height(p.x, p.z)
		if floor_y > from.y - 0.5 or _behind_pillar(p, floor_y):
			return maxf(0.6, want * (i - 1) / 8.0)
	return want


func _behind_pillar(p: Vector3, floor_y: float) -> bool:
	for c in _arena.pillars:
		if p.y < floor_y + c.w and Vector2(p.x - c.x, p.z - c.y).length_squared() < (c.z + 0.3) * (c.z + 0.3):
			return true
	return false
