class_name Fx
extends Node3D
## 타격, 폭발, 연기, 궤적. 입자는 모두 한 묶음으로 그리고,
## 나머지 짧은 연출은 노드 하나와 0~1로 흐르는 함수로 적는다.

## 카메라를 흔들어 달라는 요청(0~1).
signal shaken(power: float, at: Vector3)

enum Cell { PUFF, IMPACT, STREAK, GLOW, ORB, LEAF, FLAKE, SHARD, BLAST, FLAME, FIREBALL, RING, BOLT, ICE, HEART, RAY }

const _MAX := 900
const _QUAD_CELLS := 14


class Bit:
	var at := Vector3.ZERO
	var velocity := Vector3.ZERO
	var gravity := 0.0
	var drag := 0.0
	var life := 0.5
	var age := 0.0
	var size := 0.3
	var size_end := 0.0
	var color := Color.WHITE
	var color_end := Color.WHITE
	var cell := Cell.PUFF
	var turn := 0.0
	var spin := 0.0
	var stretch := 1.0
	var glow := 0.0
	## 땅에 닿으면 튀는 정도. 0이면 땅을 모른다.
	var bounce := 0.0


class Live:
	var node: Node3D
	var age := 0.0
	var time := 1.0
	var step: Callable


var terrain: Terrain
var dust := Color("c8a878")

var _bits: Array[Bit] = []
var _live: Array[Live] = []
var _multi := MultiMesh.new()
var _mat := ShaderMaterial.new()
var _flat: PlaneMesh
var _mark_shader := preload("res://shaders/mark.gdshader")


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_mat.shader = preload("res://shaders/particle.gdshader")
	_mat.set_shader_parameter(&"sheet", preload("res://assets/fx/particles.png"))
	_mat.render_priority = 2
	quad.material = _mat
	_multi.transform_format = MultiMesh.TRANSFORM_3D
	_multi.use_colors = true
	_multi.use_custom_data = true
	_multi.mesh = quad
	_multi.instance_count = _MAX
	_multi.visible_instance_count = 0
	var body := MultiMeshInstance3D.new()
	body.multimesh = _multi
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.custom_aabb = AABB(Vector3(-80, -20, -80), Vector3(160, 80, 160))
	add_child(body)
	_flat = PlaneMesh.new()
	_flat.size = Vector2(2, 2)
	_flat.subdivide_width = _QUAD_CELLS
	_flat.subdivide_depth = _QUAD_CELLS


## 입자에 입힐 안개. 전장의 안개와 같은 값을 준다.
func set_fog(color: Color, density: float) -> void:
	_mat.set_shader_parameter(&"fog_color", color)
	_mat.set_shader_parameter(&"fog_density", density)


func tick(dt: float) -> void:
	_tick_bits(dt)
	var batch := _live
	_live = []
	for f in batch:
		f.age += dt
		if not is_instance_valid(f.node):
			continue
		if not f.step.is_valid(): # 이 연출을 부탁한 몬스터가 사라졌다
			f.node.queue_free()
			continue
		if f.age < f.time:
			if f.age >= 0.0:
				f.node.visible = true
				f.step.call(f.age / f.time)
			_live.append(f)
		else:
			f.step.call(1.0)
			f.node.queue_free()


func _tick_bits(dt: float) -> void:
	var n := 0
	var kept: Array[Bit] = []
	for b in _bits:
		b.age += dt
		if b.age >= b.life:
			continue
		kept.append(b)
		if b.age < 0.0:
			continue
		b.velocity.y -= b.gravity * dt
		b.velocity *= maxf(0.0, 1.0 - b.drag * dt)
		b.at += b.velocity * dt
		b.turn += b.spin * dt
		if b.bounce > 0.0:
			var floor_y := terrain.height(b.at.x, b.at.z) + 0.05
			if b.at.y < floor_y:
				b.at.y = floor_y
				b.velocity = Vector3(b.velocity.x * 0.6, absf(b.velocity.y) * b.bounce, b.velocity.z * 0.6)
				b.spin *= 0.5
		if n < _MAX:
			var k := b.age / b.life
			var e := Ease.cubic_out(k)
			var s := maxf(0.001, lerpf(b.size, b.size_end, e))
			_multi.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(s, s, s)), b.at))
			_multi.set_instance_color(n, b.color.lerp(b.color_end, k))
			_multi.set_instance_custom_data(n, Color(b.cell, b.turn, b.stretch, b.glow))
			n += 1
	_bits = kept
	_multi.visible_instance_count = n


## node를 time 동안 살려 두고 매 프레임 step(0~1)을 부른다.
func run(node: Node3D, time: float, step: Callable, delay := 0.0) -> void:
	var f := Live.new()
	f.node = node
	f.time = time
	f.age = -delay
	f.step = step
	if not node.is_inside_tree():
		add_child(node)
	node.visible = delay <= 0.0
	if delay <= 0.0:
		step.call(0.0)
	_live.append(f)


## 입자 하나. 옵션은 Bit의 변수 이름 그대로다.
func bit(cell: Cell, at: Vector3, size: float, life: float, color: Color, o := {}) -> Bit:
	var b := Bit.new()
	b.cell = cell
	b.at = at
	b.size = size
	b.life = life
	b.color = color
	b.color_end = Color(color, 0.0)
	b.turn = randf() * TAU
	for k: StringName in o:
		b.set(k, o[k])
	_bits.append(b)
	return b


static func scatter(power: float, lift := 0.0) -> Vector3:
	return Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized() * randf_range(0.5, 1.0) * power + Vector3(0, lift, 0)


# ------------------------------------------------------------------ 바닥 표시


func _mark(at: Vector3, extent: Vector2, color: Color, form: int, yaw := 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = _flat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.extra_cull_margin = 4.0
	var mat := ShaderMaterial.new()
	mat.shader = _mark_shader
	mat.set_shader_parameter(&"color", color)
	mat.set_shader_parameter(&"shape", form)
	m.material_override = mat
	m.transform = Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(extent.x, 1, extent.y)), at)
	add_child(m)
	return m


## 위험을 알리는 원. 다 차오르는 순간 맞는다.
func warn_circle(at: Vector3, r: float, time: float, color := Color(1.0, 0.16, 0.08, 0.75)) -> Node3D:
	var m := _mark(at, Vector2(r, r), color, 0)
	_fill(m, time)
	return m


## 부채꼴 예고. dir 쪽으로 half(라디안)만큼 벌어진다.
func warn_cone(at: Vector3, dir: Vector3, r: float, half: float, time: float) -> Node3D:
	var m := _mark(at, Vector2(r, r), Color(1.0, 0.16, 0.08, 0.75), 1, atan2(-dir.x, -dir.z))
	m.material_override.set_shader_parameter(&"arc", half)
	_fill(m, time)
	return m


## 돌진할 길 예고.
func warn_line(from: Vector3, dir: Vector3, length: float, width: float, time: float) -> Node3D:
	var m := _mark(from + dir * length / 2, Vector2(width / 2, length / 2), Color(1.0, 0.16, 0.08, 0.75), 2, atan2(-dir.x, -dir.z))
	_fill(m, time)
	return m


func _fill(m: MeshInstance3D, time: float) -> void:
	var mat: ShaderMaterial = m.material_override
	run(m, time, func(k: float) -> void: mat.set_shader_parameter(&"fill", k))


func ring(at: Vector3, r: float, color: Color, time := 0.4) -> void:
	var m := _mark(at, Vector2(r, r), color, 0)
	var mat: ShaderMaterial = m.material_override
	mat.set_shader_parameter(&"fill", 0.0)
	run(m, time, func(k: float) -> void:
		var e := 0.15 + 0.85 * Ease.cubic_out(k)
		m.scale = Vector3(r * e, 1, r * e)
		mat.set_shader_parameter(&"color", Color(color, color.a * (1.0 - k))))


func scorch(at: Vector3, r: float, time := 3.0) -> void:
	var m := _mark(at, Vector2(r, r), Color.WHITE, 3, randf() * TAU)
	var mat: ShaderMaterial = m.material_override
	mat.set_shader_parameter(&"picture", preload("res://assets/shapes/scorch.png"))
	run(m, time, func(k: float) -> void: mat.set_shader_parameter(&"color", Color(1, 1, 1, minf(1.0, (1.0 - k) * 2.5))))


# ------------------------------------------------------------------ 타격


## 뾰족한 별과 튀는 선. dir은 맞은 몸이 밀려나는 쪽.
func impact(at: Vector3, size: float, dir: Vector3, color := Color.WHITE, hard := false) -> void:
	bit(Cell.IMPACT, at, size * 0.5, 0.11, color, { size_end = size * 1.25, color_end = Color(color, 0.9), glow = 0.55 })
	bit(Cell.GLOW, at, size * 1.8, 0.14, Color(color, 0.7), { glow = 1.0, size_end = size * 2.4 })
	for i in 9 if hard else 4:
		var v := (dir + scatter(0.75)).normalized() * randf_range(5, 11) * (1.4 if hard else 1.0)
		bit(Cell.GLOW, at, size * 0.16, randf_range(0.16, 0.34), Color("ffd98a") if i % 2 else color, { velocity = v, gravity = 12.0, drag = 3.0, glow = 1.0 })


func puff(at: Vector3, size: float, color: Color, count := 1, spread := 1.0, lift := 0.8) -> void:
	for i in count:
		bit(Cell.PUFF, at + scatter(size * 0.3), size * randf_range(0.5, 0.8), randf_range(0.35, 0.6), color, {
			velocity = scatter(spread, lift), drag = 3.0, size_end = size * randf_range(0.9, 1.3), spin = randf_range(-1.5, 1.5), color_end = Color(color, 0.0),
		})


func step_dust(at: Vector3, size := 0.3) -> void:
	puff(at + Vector3(0, 0.08, 0), size, Color(dust, 0.75), 1, 0.5, 0.5)


func debris(at: Vector3, count: int, color: Color, power := 5.0, size := 0.16) -> void:
	for i in count:
		bit(Cell.SHARD, at + Vector3(0, 0.2, 0), size * randf_range(0.5, 1.2), randf_range(0.6, 1.1), color, {
			velocity = scatter(power, power * 0.8), gravity = 18.0, spin = randf_range(-14, 14), bounce = 0.35, color_end = color, size_end = size * 0.2,
		})


## 섬광, 불, 연기, 돌, 그을음이 차례로 온다.
func explode(at: Vector3, r: float, tint := Color("ff9a2a")) -> void:
	var big := r > 3.0
	bit(Cell.GLOW, at, r * 3.0, 0.16, Color(1.0, 0.9, 0.6, 0.9), { glow = 1.0, size_end = r * 3.8 })
	bit(Cell.IMPACT, at, r * 0.8, 0.12, Color("fff2c0"), { glow = 0.6, size_end = r * 1.9, color_end = Color("ffd070") })
	bit(Cell.BLAST, at + Vector3(0, r * 0.15, 0), r * 0.8, 0.3, Color(1, 1, 1, 0.95), { size_end = r * 2.0, turn = randf_range(-0.3, 0.3) })
	for i in 14 if big else 7:
		var v := scatter(r * 2.3, r * 0.9)
		bit(Cell.PUFF, at, r * randf_range(0.35, 0.6), randf_range(0.26, 0.5), Color("ffdb4a") if i % 2 else tint, {
			velocity = v, drag = 4.0, size_end = r * 0.15, color_end = Color("e8481c"), spin = randf_range(-3, 3), glow = 0.25,
		})
	for i in 8 if big else 4:
		bit(Cell.PUFF, at + scatter(r * 0.4), r * 0.4, randf_range(0.7, 1.3), Color(0.33, 0.3, 0.36, 0.85), {
			age = -randf_range(0.06, 0.2), velocity = scatter(r * 0.6, r * 0.7), drag = 1.6, size_end = r * randf_range(0.7, 1.1), color_end = Color(0.6, 0.58, 0.64, 0.0), spin = randf_range(-1, 1),
		})
	debris(at, 10 if big else 4, Color("8a705c"), r * 2.2)
	ring(at, r * 1.25, Color(1.0, 0.75, 0.35, 0.9), 0.32)
	scorch(at, r * 0.95)
	shaken.emit(clampf(r * 0.16, 0.12, 1.0), at)
	flash_light(at + Vector3(0, 1, 0), tint, r * 3.0, 0.25)


func flash_light(at: Vector3, color: Color, reach: float, time: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.omni_range = reach
	l.position = at
	run(l, time, func(k: float) -> void: l.light_energy = 5.0 * (1.0 - k))


## 칼이 지나간 초승달. basis의 -z가 앞이다.
func slash(at: Vector3, facing: Basis, r: float, color: Color, tilt := 0.0, time := 0.2, sweep := 2.5) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _crescent()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/slash.gdshader")
	mat.set_shader_parameter(&"color", color)
	mat.set_shader_parameter(&"sweep", sweep)
	m.material_override = mat
	m.transform = Transform3D(facing * Basis(Vector3.FORWARD, tilt) * Basis.from_scale(Vector3(r, r, r)), at)
	run(m, time, func(k: float) -> void: mat.set_shader_parameter(&"progress", k))


static var _arc_mesh: ArrayMesh


## 반지름 1의 반원 띠. UV.x는 휘두르는 방향, UV.y는 안에서 밖.
static func _crescent() -> ArrayMesh:
	if _arc_mesh:
		return _arc_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGMENTS := 28
	for i in SEGMENTS:
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			var u := (i + corner.x) / SEGMENTS
			var a := lerpf(-PI * 0.62, PI * 0.62, u)
			var r := lerpf(0.42, 1.0, corner.y)
			st.set_uv(Vector2(u, corner.y))
			st.add_vertex(Vector3(sin(a) * r, 0, -cos(a) * r))
	_arc_mesh = st.commit()
	return _arc_mesh


## 두 점을 잇는 번개.
func bolt(from: Vector3, to: Vector3, color := Color("bfe8ff")) -> void:
	var gap := to - from
	var n := maxi(2, int(gap.length() / 0.55))
	var last := from
	for i in range(1, n + 1):
		var p := from + gap * i / n
		if i < n:
			p += scatter(0.32)
		streak(last, p, 0.22, color, 0.16)
		last = p
	impact(to, 0.7, gap.normalized(), color)


## 두 점 사이의 빛줄기.
func streak(from: Vector3, to: Vector3, width: float, color: Color, time := 0.12) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _beam()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/beam.gdshader")
	mat.set_shader_parameter(&"color", color)
	m.material_override = mat
	var gap := to - from
	if gap.length() < 0.01:
		return
	var up := Vector3.UP if absf(gap.normalized().y) < 0.95 else Vector3.RIGHT
	m.transform = Transform3D(Basis.looking_at(gap, up).scaled_local(Vector3(width, width, gap.length())), from)
	run(m, time, func(k: float) -> void: mat.set_shader_parameter(&"fade", 1.0 - k))


static var _beam_mesh: ArrayMesh


## 길이 1의 십자로 겹친 띠 두 장. -z로 뻗는다.
static func _beam() -> ArrayMesh:
	if _beam_mesh:
		return _beam_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: Vector3 in [Vector3(0.5, 0, 0), Vector3(0, 0.5, 0)]:
		for c: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			st.set_uv(Vector2(c.x * 0.5 + 0.5, c.y))
			st.add_vertex(side * c.x + Vector3(0, 0, -c.y))
	_beam_mesh = st.commit()
	return _beam_mesh


func heal(at: Vector3) -> void:
	for i in 10:
		bit(Cell.GLOW, at + Vector3(randf_range(-0.5, 0.5), randf_range(0, 1.4), randf_range(-0.5, 0.5)), 0.22, randf_range(0.5, 0.9), Color("9dff9a"), { velocity = Vector3(0, 1.6, 0), glow = 1.0 })


## 불길한 연기와 함께 사라진다.
func vanish(at: Vector3, size: float, color := Color("b98cff")) -> void:
	puff(at, size * 0.8, Color(0.86, 0.78, 0.95, 0.9), 7, 2.2, 1.2)
	for i in 8:
		bit(Cell.GLOW, at + scatter(size * 0.4), 0.2, randf_range(0.5, 1.0), color, { velocity = scatter(1.2, 2.2), drag = 1.0, glow = 1.0 })
