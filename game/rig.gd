class_name Rig
extends Node3D
## 뼈대가 있는 3D 몸. 걸음, 숨, 공격, 피격을 식과 자세표(moves.gd)로 만들고
## 망토와 꼬리는 스프링에 매단다. 몸은 -z를 본다.
## 모델의 뼈는 기본 방향이 모두 축에 맞춰져 있어서(tools/gen3d/rig.py) 회전을 그대로 넣으면 된다.
## 모델 좌표는 +z가 앞, +x가 캐릭터의 왼쪽이다.

const _CLOTH := ["cape", "robe", "tail", "leaf", "sack", "flame", "neck"]
## 천마다 [뻣뻣함, 감쇠, 달릴 때 들림, 바람, 바람 빠르기].
const _SPRING: Dictionary[String, Array] = {
	"cape": [55.0, 7.0, 0.085, 0.07, 2.1], "robe": [70.0, 8.0, 0.045, 0.05, 1.8], "tail": [40.0, 5.0, 0.02, 0.16, 2.4],
	"leaf": [60.0, 4.0, 0.06, 0.08, 2.2], "sack": [90.0, 7.0, 0.01, 0.0, 1.0], "flame": [60.0, 5.0, 0.08, 0.16, 7.0], "neck": [26.0, 5.0, 0.01, 0.13, 1.5],
}

static var _scenes: Dictionary[StringName, PackedScene] = {}
static var _paints: Dictionary[StringName, Texture2D] = {}
static var _ink: ShaderMaterial


class Bone:
	var index := 0
	var id := ""
	## 이름에서 숫자와 좌우를 뗀 종류.
	var kind := ""
	var order := 1
	var side := 0.0
	var parent: Bone
	var rest := Vector3.ZERO
	## 기본 자세에서 뼈가 뻗은 방향.
	var along := Vector3.DOWN
	var local := Quaternion.IDENTITY
	var global := Quaternion.IDENTITY
	var shift := Vector3.ZERO
	var scale := Vector3.ONE
	var angle := Vector2.ZERO
	var spin := Vector2.ZERO
	var phase := randf() * TAU


var skeleton: Skeleton3D
var material: ShaderMaterial
var height := 1.7

# 매 프레임 밖에서 넣어 주는 값
## 몸 기준 속도(m/s). -z가 앞.
var velocity := Vector3.ZERO
var airborne := false
var flying := false
## 위아래로 겨누는 각도(라디안).
var aim_pitch := 0.0
## 0이면 편히, 1이면 무기를 겨눈 자세.
var guard := 0.0
## 0이면 굳는다(얼음, 석화).
var energy := 1.0
var half_rate := false
## 맞을 때 번쩍이는 정도. 쉴 새 없이 맞는 큰 몸은 낮춘다.
var flash_gain := 1.0

var _bones: Array[Bone] = []
var _by_id: Dictionary[String, Bone] = {}
var _clock := randf() * 10.0
var _stride := randf() * TAU
var _walk := 0.0
var _dir := Vector3(0, 0, 1)
var _last_velocity := Vector3.ZERO
var _turn_rate := 0.0
var _last_yaw := 0.0
var _unit := 1.0
var _skip := randi() % 2

var _move: Array = []
var _move_t := 0.0
var _move_rate := 1.0
var _stance: Dictionary = {}
var _flinch := 0.0
var _flinch_dir := Vector3.ZERO
var _squash := 0.0
var _flash := 0.0
var _flash_color := Color.WHITE
var _gait := "human"


func _init(id: StringName, tall: float) -> void:
	height = tall
	if id not in _scenes:
		_scenes[id] = load("res://models/%s.glb" % id)
		_paints[id] = load("res://models/%s.png" % id)
	var body: Node3D = _scenes[id].instantiate()
	body.rotation.y = PI
	body.scale = Vector3.ONE * tall
	add_child(body)
	_unit = tall
	skeleton = body.find_children("*", "Skeleton3D", true, false)[0]
	material = ShaderMaterial.new()
	material.shader = preload("res://shaders/toon.gdshader")
	material.set_shader_parameter(&"paint", _paints[id])
	if _ink == null:
		_ink = ShaderMaterial.new()
		_ink.shader = preload("res://shaders/outline.gdshader")
	material.next_pass = _ink
	for m: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		m.material_override = material
		m.extra_cull_margin = tall
	_read_bones()
	_stance = Moves.stance(id)
	if "body" in _by_id:
		_gait = "blob"
	elif "legL" not in _by_id:
		_gait = "float"
	elif "legLB" in _by_id:
		_gait = "beast"


func _read_bones() -> void:
	for i in skeleton.get_bone_count():
		var b := Bone.new()
		b.index = i
		b.id = skeleton.get_bone_name(i)
		b.kind = b.id.rstrip("0123456789ABCFLR")
		b.order = maxi(1, b.id.to_int())
		b.side = 1.0 if "L" in b.id else -1.0 if "R" in b.id else 0.0
		b.rest = skeleton.get_bone_rest(i).origin
		var p := skeleton.get_bone_parent(i)
		if p >= 0:
			b.parent = _bones[p]
		_bones.append(b)
		_by_id[b.id] = b
	for b in _bones:
		if b.parent and b.rest.length_squared() > 0.0001 and b.parent.kind in ["arm", "leg", "cape", "tail", "neck", "robe"] and (b.parent.kind == b.kind or b.kind in ["fore", "shin"]):
			b.parent.along = b.rest.normalized()
	for b in _bones:
		if b.kind in ["fore", "shin"]:
			b.along = b.parent.along
		elif b.kind in ["weapon", "shield"]:
			b.along = Moves.weapon_axis(skeleton, b.index)


func has_bone(id: String) -> bool:
	return id in _by_id


## 뼈가 있는 자리(월드). ahead는 뼈가 뻗은 쪽으로 더 간 거리(m).
func point(id: String, ahead := 0.0) -> Vector3:
	var b := _by_id.get(id) as Bone
	if b == null:
		return global_position + Vector3(0, height * 0.6, 0)
	var t := skeleton.global_transform * skeleton.get_bone_global_pose(b.index)
	return t.origin + (t.basis * b.along).normalized() * ahead


## 자세표의 동작 하나를 튼다. time이 0보다 크면 그 길이에 맞춘다.
func play(id: StringName, time := 0.0) -> void:
	_move = Moves.TABLE[id]
	_move_t = 0.0
	var length: float = _move[-1][0]
	_move_rate = length / time if time > 0.0 else 1.0


func stop() -> void:
	_move = []


func busy() -> bool:
	return not _move.is_empty() and _move_t < _move[-1][0]


## 맞아서 움찔한다. dir은 월드에서 밀려나는 쪽.
func flinch(dir: Vector3, power: float) -> void:
	_flinch = maxf(_flinch, clampf(power, 0.15, 1.0))
	_flinch_dir = global_basis.inverse() * dir
	flash(Color(1.0, 0.94, 0.85), (0.34 + power * 0.3) * flash_gain)


func flash(color: Color, amount := 1.0) -> void:
	_flash = maxf(_flash, amount)
	_flash_color = color
	material.set_shader_parameter(&"flash", Color(color, _flash))


func squash(amount: float) -> void:
	_squash = amount


func tint(color: Color) -> void:
	material.set_shader_parameter(&"tint", color)


func tick(dt: float) -> void:
	_clock += dt * energy
	_flinch *= exp(-dt * 9.0)
	_squash *= exp(-dt * 8.0)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt * 9.0)
		material.set_shader_parameter(&"flash", Color(_flash_color, _flash))
	_move_t += dt * _move_rate
	_skip += 1
	if half_rate and _skip % 2 == 0:
		return
	if half_rate:
		dt *= 2.0
	var yaw := global_rotation.y
	_turn_rate = lerpf(_turn_rate, angle_difference(_last_yaw, yaw) / maxf(dt, 0.001), minf(1.0, dt * 12.0))
	_last_yaw = yaw
	var flat := Vector3(-velocity.x, 0, -velocity.z) # 모델 좌표: +z 앞, +x 왼쪽
	var pace := flat.length()
	_walk = lerpf(_walk, clampf(pace / 2.2, 0.0, 1.0) * (0.25 if airborne else 1.0), minf(1.0, dt * 12.0))
	if pace > 0.3:
		_dir = _dir.lerp(flat / pace, minf(1.0, dt * 14.0)).normalized() if _dir.dot(flat / pace) > -0.95 else flat / pace
	_stride += 4.9 * pow(pace / _unit, 0.85) * dt * energy

	for b in _bones:
		b.local = Quaternion.IDENTITY
		b.shift = Vector3.ZERO
		b.scale = Vector3.ONE
	match _gait:
		"blob":
			_pose_blob()
		"beast":
			_pose_beast()
		"float":
			_pose_torso(0.35)
		_:
			_pose_torso(1.0)
			_pose_legs()
	_pose_wings()
	_pose_cloth(dt, flat)
	for b in _bones:
		b.global = b.parent.global * b.local if b.parent else b.local
	if not _stance.is_empty() and guard > 0.01:
		_apply(_stance, guard)
	if busy():
		_apply_move()
	_react()
	_last_velocity = velocity
	for b in _bones:
		skeleton.set_bone_pose_rotation(b.index, b.local)
		if b.shift != Vector3.ZERO or b.kind in ["hips", "body"]:
			skeleton.set_bone_pose_position(b.index, b.rest + b.shift)
		if b.scale != Vector3.ONE or b.kind in ["hips", "body", "jaw"]:
			skeleton.set_bone_pose_scale(b.index, b.scale)


# ------------------------------------------------------------------ 기본 움직임


func _bone(id: String) -> Bone:
	return _by_id.get(id)


func _euler(pitch: float, yaw := 0.0, roll := 0.0) -> Quaternion:
	return Quaternion.from_euler(Vector3(pitch, yaw, roll))


func _pose_torso(steps: float) -> void:
	var s := sin(_stride)
	var breath := sin(_clock * 2.3)
	var w := _walk * steps
	var forward := _dir.z
	var hips := _bone("hips")
	if hips:
		hips.shift.y = (0.012 - absf(s) * 0.062) * w + breath * 0.004 * (1.0 - w) # 다리가 벌어질 때 몸이 내려가야 발이 땅에 닿는다
		if _gait == "float" or flying:
			hips.shift.y += sin(_clock * 2.0) * 0.03
		hips.shift.x = sin(_clock * 0.9) * 0.008 * (1.0 - w)
		hips.local = _euler(0.10 * w * forward, s * 0.16 * w + clampf(_dir.x * forward, -1, 1) * 0.35 * w, -_dir.x * 0.10 * w - clampf(_turn_rate * 0.02, -0.2, 0.2))
	var chest := _bone("chest")
	if chest:
		chest.local = _euler(0.10 * w * forward + breath * 0.018 - aim_pitch * 0.45, -s * 0.26 * w - clampf(_dir.x * forward, -1, 1) * 0.3 * w, 0.0)
		chest.scale = Vector3(1.0 + breath * 0.008, 1.0 + breath * 0.012, 1.0 + breath * 0.012)
	var head := _bone("head")
	if head:
		head.local = _euler(-0.12 * w * forward - breath * 0.012 - aim_pitch * 0.35, s * 0.08 * w + sin(_clock * 0.7) * 0.05 * (1.0 - w), sin(_clock * 1.1) * 0.02)
	for side: float in [-1.0, 1.0]:
		var l := "L" if side > 0.0 else "R"
		var arm := _bone("arm" + l)
		var fore := _bone("fore" + l)
		if arm:
			arm.local = _euler(s * side * 0.62 * w + breath * 0.02, 0.0, side * (0.05 + 0.05 * w + breath * 0.012))
		if fore:
			fore.local = _euler(-0.42 * w - maxf(0.0, -s * side) * 0.3 * w, 0.0, 0.0)
		if airborne and arm:
			arm.local = _euler(-0.3, 0.0, side * 0.7) * arm.local


func _pose_legs() -> void:
	# 발이 움직이는 쪽으로 나가도록 회전축을 이동 방향에 맞춘다. 옆걸음과 뒷걸음도 같은 식이다
	var axis := Vector3(-_dir.z, 0, _dir.x).normalized()
	for side: float in [-1.0, 1.0]:
		var l := "L" if side > 0.0 else "R"
		var phase := _stride + (0.0 if side > 0.0 else PI)
		var leg := _bone("leg" + l)
		var shin := _bone("shin" + l)
		if leg == null:
			continue
		var swing := sin(phase)
		var lift := maxf(0.0, cos(phase))
		if flying:
			leg.local = _euler(0.5 + sin(_clock * 3.0 + side) * 0.08)
			if shin:
				shin.local = _euler(0.6)
			continue
		leg.local = Quaternion(axis, swing * 0.78 * _walk) * _euler(-lift * 0.35 * _walk)
		leg.shift.y = lift * 0.03 * _walk
		if shin:
			shin.local = _euler((lift * 1.05 + 0.12) * _walk)
		if airborne:
			leg.local = _euler(-0.55 if side > 0.0 else 0.25) * leg.local
			if shin:
				shin.local = _euler(0.8 if side > 0.0 else 0.5)


## 네발짐승: 대각선 다리가 함께 나간다. 이름은 legLF(앞) legLB(뒤).
func _pose_beast() -> void:
	var s := sin(_stride)
	var breath := sin(_clock * 1.8)
	var hips := _bone("hips")
	if hips:
		hips.shift.y = absf(s) * 0.02 * _walk + breath * 0.005
		if flying:
			hips.shift.y += sin(_clock * 6.5) * 0.035
		hips.local = _euler(-aim_pitch * 0.3, 0.0, s * 0.05 * _walk)
	var chest := _bone("chest")
	if chest:
		chest.local = _euler(breath * 0.02, -s * 0.07 * _walk)
	var head := _bone("head")
	if head:
		head.local = _euler(sin(_stride * 2.0) * 0.05 * _walk + breath * 0.03 - aim_pitch * 0.5, sin(_clock * 0.8) * 0.08)
	for b in _bones:
		if b.kind != "leg" and b.kind != "shin":
			continue
		var back := b.id.ends_with("B")
		var phase := _stride + (0.0 if (b.side > 0.0) == back else PI)
		if flying:
			b.local = _euler(0.35 if b.kind == "leg" else 0.5)
		elif b.kind == "leg":
			b.local = _euler(-sin(phase) * 0.55 * _walk)
			b.shift.y = maxf(0.0, cos(phase)) * 0.025 * _walk
		else:
			b.local = _euler(maxf(0.0, cos(phase)) * 0.6 * _walk)


## 덩어리: 웅크렸다가 늘어나며 뛴다.
func _pose_blob() -> void:
	var k := fposmod(_stride * 0.5, TAU) / TAU
	var air := sin(minf(1.0, k / 0.62) * PI) * _walk
	var splat := sin((k - 0.62) / 0.38 * PI) * _walk if k > 0.62 else 0.0
	var wobble := sin(_clock * 4.5) * 0.03
	var b := _bone("body")
	b.shift.y = air * 0.34
	var tall := 1.0 + air * 0.20 - splat * 0.26 - wobble
	b.scale = Vector3(1.0 / sqrt(tall), tall, 1.0 / sqrt(tall))
	b.local = _euler(cos(k * TAU) * 0.10 * _walk, 0.0, sin(_clock * 2.0) * 0.02)


func _pose_wings() -> void:
	for b in _bones:
		if b.kind != "wing":
			continue
		var beat := _clock * (8.5 if flying else 1.6) - (b.order - 1) * 0.9
		var size := 0.55 if flying else 0.06
		b.local = _euler(0.0, 0.0, b.side * (sin(beat) * size * (1.0 if b.order == 1 else 0.8) + (0.12 if flying else 0.0)))


func _pose_cloth(dt: float, flat: Vector3) -> void:
	var jolt := (velocity - _last_velocity) * 0.25
	for b in _bones:
		if b.kind not in _SPRING:
			continue
		var c := _SPRING[b.kind]
		var gain := 0.55 + b.order * 0.28
		var gust := sin(_clock * c[4] - b.order * 0.9 + b.phase * 0.15)
		# x: 뒤로 들림, y: 옆으로 기움
		var aim := Vector2(clampf(flat.z * c[2], -0.25, 0.75) + (0.35 if airborne else 0.0) + gust * c[3], -flat.x * c[2] * 0.7 - _turn_rate * 0.05 + gust * c[3] * 0.6) * gain
		if b.kind == "neck":
			aim = Vector2(gust * c[3], sin(_clock * 1.1 + b.phase) * c[3])
		b.spin += ((aim - b.angle) * c[0] - b.spin * c[1]) * minf(dt, 0.033)
		b.spin.x += jolt.y * 0.6 * gain
		b.angle = (b.angle + b.spin * minf(dt, 0.033)).clamp(Vector2(-0.35, -0.7), Vector2(0.95, 0.7))
		b.local = _euler(b.angle.x, 0.0, b.angle.y)


# ------------------------------------------------------------------ 자세표


func _apply_move() -> void:
	var a: Array = _move[0]
	var b: Array = _move[0]
	for key: Array in _move:
		b = key
		if key[0] >= _move_t:
			break
		a = key
	var k := clampf((_move_t - a[0]) / maxf(0.001, b[0] - a[0]), 0.0, 1.0)
	match b[2] if b.size() > 2 else "":
		"out":
			k = Ease.cubic_out(k)
		"in":
			k = k * k
		_:
			k = Ease.sine_in_out(k)
	var from: Dictionary = a[1]
	var to: Dictionary = b[1]
	for id: String in to:
		_mix(id, from.get(id), to[id], k)
	for id: String in from:
		if id not in to:
			_mix(id, null, from[id], 1.0 - k)


func _apply(pose: Dictionary, amount: float) -> void:
	for id: String in pose:
		_mix(id, null, pose[id], amount)


## 값의 뜻: 팔, 다리, 무기는 뻗을 방향(Vector3). hips, chest, head는 더할 각도(앞뒤, 좌우, 기욺).
## lift는 몸을 띄우는 높이, squash는 눌리는 정도. from이 null이면 지금 자세에서 시작한다.
func _mix(id: String, from: Variant, to: Variant, k: float) -> void:
	if id == "lift" or id == "push":
		var hips := _bone("hips") if "hips" in _by_id else _bone("body")
		if hips:
			var v: float = lerpf(from if from != null else 0.0, to, k)
			hips.shift += Vector3(0, v, 0) if id == "lift" else Vector3(0, 0, v)
		return
	if id == "hips" and "hips" not in _by_id:
		id = "body"
	if id == "squash":
		_squash = lerpf(from if from != null else 0.0, to, k)
		return
	var b := _bone(id)
	if b == null:
		return
	if b.kind in ["hips", "chest", "head", "jaw", "body", "neck"]:
		var start: Vector3 = from if from != null else Vector3.ZERO
		var e := start.lerp(to, k)
		b.local = b.local * Quaternion.from_euler(e)
		_refresh(b)
		return
	var aim_up := Quaternion(Vector3.RIGHT, -aim_pitch * 0.55) if b.kind in ["arm", "fore", "weapon"] else Quaternion.IDENTITY
	var goal := aim_up * Quaternion(b.along, (to as Vector3).normalized())
	var start_q := b.global
	if from != null:
		start_q = aim_up * Quaternion(b.along, (from as Vector3).normalized())
	b.global = start_q.slerp(goal, k)
	b.local = (b.parent.global.inverse() * b.global if b.parent else b.global).normalized()
	_refresh(b, true)


## 부모가 바뀌었으니 아래 뼈들의 방향을 다시 잇는다.
func _refresh(from: Bone, skip_self := false) -> void:
	if not skip_self:
		from.global = (from.parent.global * from.local if from.parent else from.local).normalized()
	for i in range(from.index + 1, _bones.size()):
		var b := _bones[i]
		if b.parent:
			b.global = (b.parent.global * b.local).normalized()


func _react() -> void:
	var root := _bone("hips") if "hips" in _by_id else _bone("body")
	if root == null:
		return
	if _flinch > 0.02:
		var lean := Vector3(-_flinch_dir.z, 0, _flinch_dir.x) * _flinch * 0.55 # 밀리는 쪽으로 윗몸이 젖혀진다
		root.local = Quaternion.from_euler(Vector3(lean.x, _flinch * 0.15, -lean.z) * 0.6) * root.local
		root.shift += Vector3(-_flinch_dir.x, 0, -_flinch_dir.z) * _flinch * 0.06
		var chest := _bone("chest")
		if chest:
			chest.local = Quaternion.from_euler(Vector3(lean.x, 0, -lean.z)) * chest.local
	if absf(_squash) > 0.005:
		var tall := 1.0 - _squash
		root.scale *= Vector3(1.0 / sqrt(tall), tall, 1.0 / sqrt(tall))
