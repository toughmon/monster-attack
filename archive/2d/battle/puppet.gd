class_name Puppet
extends Node2D
## 그림 한 장을 뼈대로 움직이는 몸과, 같은 몸으로 만든 그림자.
## 걷기, 날갯짓, 숨쉬기, 예비 동작을 식으로 만들고 천과 머리카락은 스프링에 매단다.

const _SHADER := preload("res://shaders/unit.gdshader")
## 천마다 [흔들림, 빠르기, 뻣뻣함, 감쇠, 바람 저항].
const _CLOTH: Dictionary[int, Array] = {
	UnitSkin.Kind.CAPE: [0.13, 2.3, 42.0, 6.0, 0.0024],
	UnitSkin.Kind.HAIR: [0.085, 2.7, 70.0, 7.0, 0.0016],
	UnitSkin.Kind.TAIL: [0.11, 2.1, 46.0, 7.0, 0.001],
	UnitSkin.Kind.DRAPE: [0.085, 2.5, 60.0, 7.0, 0.0014],
	UnitSkin.Kind.SKIRT: [0.05, 1.9, 60.0, 8.0, 0.001],
	UnitSkin.Kind.FLAME: [0.16, 9.0, 90.0, 7.0, 0.003],
}


## 이번 프레임에 몸이 하는 일. 거리는 확대하기 전 그림의 px이다.
class Motion:
	var dt := 0.0
	var clock := 0.0
	## 오른쪽을 보면 1, 왼쪽을 보면 -1.
	var dir := 1.0
	## 걸음의 위상(라디안). 움직인 거리만큼 흐른다.
	var stride := 0.0
	## 0 서 있음 .. 1 걷는 중.
	var walk := 0.0
	var fly := false
	var speed := 0.0
	## -1 무기를 뒤로 당김 .. 0 쉼 .. 1 휘두른 뒤.
	var swing := 0.0
	var lean := 0.0
	var squash := Vector2.ONE
	var shake := 0.0
	## 0이면 멈춘다(속박, 기절).
	var energy := 1.0


## 한 유닛이 가진 뼈의 현재 상태.
class Bone:
	var def: UnitSkin.BoneDef
	var rot := 0.0
	var angle := 0.0
	var velocity := 0.0
	var world := Transform2D.IDENTITY


var body := MeshInstance2D.new()
var shadow := MeshInstance2D.new()
var frame_id: StringName
var size := Vector2.ONE
## 무리가 많을 때는 뼈를 두 프레임에 한 번만 푼다. 위치는 매 프레임 움직여서 눈에 띄지 않는다.
var half_rate := false

var _bones: Array[Bone] = []
## 자세를 바꿨다 돌아와도 천이 튀지 않게 그림마다 뼈 상태를 남겨 둔다.
var _kept: Dictionary[StringName, Array] = {}
var _last_speed := 0.0
var _unposed := 0.0
var _turn := randi() % 2
var _basis: PackedVector4Array = []
var _origin: PackedVector2Array = []


func _init(first_frame: StringName) -> void:
	_basis.resize(UnitSkin.MAX_BONES)
	_origin.resize(UnitSkin.MAX_BONES)
	for part: MeshInstance2D in [shadow, body]:
		part.material = ShaderMaterial.new()
		part.material.shader = _SHADER
		add_child(part)
	shadow.material.set_shader_parameter(&"shadow", true)
	set_frame(first_frame)


func set_frame(id: StringName) -> void:
	if id == frame_id:
		return
	frame_id = id
	_turn = 1 # 바뀐 자세는 바로 푼다
	var skin := Art.skin(id)
	size = skin.size
	if id not in _kept:
		var list: Array[Bone] = []
		for d in skin.bones:
			var b := Bone.new()
			b.def = d
			list.append(b)
		_kept[id] = list
	_bones = _kept[id]
	for part: MeshInstance2D in [shadow, body]:
		part.mesh = skin.mesh
		part.texture = skin.texture
		part.material.set_shader_parameter(&"size", size)
		part.material.set_shader_parameter(&"rigged", not _bones.is_empty())


func set_tint(tint: Color, flash := Color.BLACK) -> void:
	body.material.set_shader_parameter(&"tint", tint)
	body.material.set_shader_parameter(&"flash", flash)


func move(m: Motion) -> void:
	_turn += 1
	_unposed += m.dt
	if not _bones.is_empty() and (not half_rate or _turn % 2 == 0):
		_pose_bones(m, minf(_unposed, 0.033))
		_last_speed = m.speed
		_unposed = 0.0
	var pose := Vector4(m.dir, m.lean * m.dir * size.y, m.shake * 3.5 * sin(m.clock * 90.0), m.energy)
	for part: MeshInstance2D in [shadow, body]:
		var mat: ShaderMaterial = part.material
		mat.set_shader_parameter(&"pose", pose)
		mat.set_shader_parameter(&"squash", m.squash)
		if _bones.is_empty():
			mat.set_shader_parameter(&"clock", m.clock)
		else:
			mat.set_shader_parameter(&"bone_basis", _basis)
			mat.set_shader_parameter(&"bone_origin", _origin)


func _pose_bones(m: Motion, dt: float) -> void:
	var t := m.clock
	var dir := m.dir
	var walk := m.walk
	var stride := m.stride
	var energy := m.energy
	var h := size.y
	var wind := minf(0.0, m.swing) # -1..0
	var blow := maxf(0.0, m.swing) # 공격 그림이 따로 없는 유닛만 쓴다
	var passing := (1.0 - cos(stride)) * 0.5 # 다리가 벌어지면 0, 모이면 1
	var breath := sin(t * 2.4) * energy
	var jolt := (m.speed - _last_speed) * 0.004

	for i in _bones.size():
		var b := _bones[i]
		var d := b.def
		var rot := 0.0
		var shift := Vector2.ZERO
		var stretch := Vector2.ONE
		match d.kind:
			UnitSkin.Kind.HIP:
				if m.fly:
					shift.y = -sin(t * 8.5) * h * 0.028 * energy
				else:
					shift.y = -passing * walk * h * 0.03 + breath * h * 0.008 * (1.0 - walk) - wind * h * 0.035
					rot = sin(stride) * 0.03 * walk
				shift.x = wind * dir * h * 0.03 + sin(t * 1.2) * h * 0.008 * energy * (1.0 - walk) # 기다릴 때는 무게를 옮긴다
			UnitSkin.Kind.CHEST:
				stretch = Vector2(1.0 + breath * 0.013, 1.0 + breath * 0.022)
				rot = sin(stride + 0.6) * 0.055 * walk + sin(t * 1.2 - 0.5) * 0.018 * energy * (1.0 - walk) + wind * dir * 0.2 + blow * dir * 0.16
			UnitSkin.Kind.HEAD:
				rot = -sin(stride + 0.2) * 0.05 * walk + sin(t * 1.3 + 1.0 + d.pivot.x * 0.05) * 0.034 * energy - wind * dir * 0.1
				shift.y = -breath * h * 0.004
			UnitSkin.Kind.ARM:
				# 무기 든 팔은 다리와 엇갈려 흔들리고, 치기 전에 뒤로 당긴다
				if d.main_hand:
					rot = sin(stride) * 0.16 * walk + sin(t * 2.4 + 0.7) * 0.05 * energy + wind * dir * 0.55
				else:
					rot = -sin(stride) * 0.12 * walk + sin(t * 2.4 + 1.6) * 0.04 * energy - wind * dir * 0.16 + blow * dir * 0.34
			UnitSkin.Kind.FORE:
				rot = sin(stride - 0.7) * (0.14 if d.main_hand else -0.14) * walk + wind * dir * 0.25
			UnitSkin.Kind.WEAPON:
				rot = sin(stride - 0.9) * 0.09 * walk + sin(t * 2.4 + 0.2) * 0.02 * energy + wind * dir * 0.3 + blow * dir * 0.25
			UnitSkin.Kind.SACK:
				rot = sin(stride * 2.0 - 1.0) * 0.05 * walk
				shift.y = absf(sin(stride - 0.5)) * -h * 0.018 * walk
			UnitSkin.Kind.PET:
				stretch.y = 1.0 + sin(t * 2.9) * 0.02 * energy
				rot = sin(t * 1.1) * 0.02 * energy
			UnitSkin.Kind.LEG:
				if m.fly:
					rot = sin(t * 4.0 + d.pivot.x) * 0.08 * energy
				else:
					rot = d.side * 0.46 * passing * walk
					shift.y = -_lift(d.side == dir, stride) * walk * h * 0.045
			UnitSkin.Kind.SHIN:
				var leg := _bones[d.parent]
				rot = dir * _lift(leg.def.side == dir, stride) * walk * 0.6 - leg.rot * 0.35
			UnitSkin.Kind.WING:
				var outer := d.index == 2
				var beat := t * 8.5 - (0.95 if outer else 0.0)
				rot = d.side * (sin(beat) * (0.42 if outer else 0.38) + (0.05 if outer else 0.1)) * energy
				stretch.x = 1.0 - (0.1 if outer else 0.04) * (1.0 + cos(beat)) * energy
			UnitSkin.Kind.NECK:
				rot = sin(t * 1.7 + d.index * 2.1) * 0.1 * energy + wind * dir * 0.2
			UnitSkin.Kind.JAW:
				rot = (absf(sin(stride * 1.5)) * 0.16 * walk + (sin(t * 3.0) * 0.5 + 0.5) * 0.05) * energy - wind * 0.24
			UnitSkin.Kind.CAPE, UnitSkin.Kind.HAIR, UnitSkin.Kind.TAIL, UnitSkin.Kind.DRAPE, UnitSkin.Kind.SKIRT, UnitSkin.Kind.FLAME:
				var c := _CLOTH[d.kind]
				var gain := 0.6 + d.index * 0.35 # 끝으로 갈수록 크게 흔들린다
				var aim: float = (c[0] * gain * sin(t * c[1] - d.index * 1.05 + d.pivot.x * 0.02) + clampf(m.speed * c[4], -0.5, 0.5) * gain) * (0.25 + energy * 0.75)
				b.velocity += ((aim - b.angle) * c[2] - b.velocity * c[3] + jolt * 60.0 * gain - wind * dir * 3.0) * dt
				b.angle = clampf(b.angle + b.velocity * dt, -0.9, 0.9)
				rot = b.angle
				if d.kind == UnitSkin.Kind.FLAME:
					stretch.y = 1.0 + sin(t * 13.0 + d.index) * 0.08
		b.rot = rot
		var local := Transform2D(rot, stretch, 0.0, d.pivot + shift).translated_local(-d.pivot)
		b.world = local if d.parent < 0 else _bones[d.parent].world * local
		_basis[i] = Vector4(b.world.x.x, b.world.x.y, b.world.y.x, b.world.y.y)
		_origin[i] = b.world.origin


## 걸음에서 이 다리가 들린 정도.
func _lift(leading: bool, stride: float) -> float:
	return maxf(0.0, -sin(stride) if leading else sin(stride))
