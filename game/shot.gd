class_name Shot
extends Node3D
## 날아가는 것 하나: 화살, 불덩이, 폭탄, 마법탄. 부딪힐 때의 일은 쏜 쪽이 함수로 넘긴다.

enum Look { ARROW, FIRE, BIG_FIRE, BOMB, WAVE, ORB, BALL, BOLT, ICE }

var arena: Arena
var velocity := Vector3.ZERO
var gravity := 0.0
var size := 0.15
var life := 2.0
## 적이 쏜 것이면 true. 플레이어와 성문을 노린다.
var hostile := false
## 앞으로 더 뚫을 수 있는 적의 수.
var pierce := 0
## 땅에서 튀는 정도. 0이면 땅에 닿을 때 끝난다.
var bounce := 0.0
## 땅을 따라 구른다.
var roll := false
var color := Color.WHITE
## func(target: Actor 또는 null, at: Vector3, dir: Vector3)
var on_hit: Callable
var done := false

var _look := Look.ARROW
var _hit: Array[Actor] = []
var _trail := 0.0
var _age := 0.0


func setup(look: Look, tint: Color) -> void:
	_look = look
	color = tint
	match look:
		Look.ARROW, Look.BOLT:
			_add_arrow(0.95 if look == Look.ARROW else 1.5)
		Look.BOMB, Look.BALL:
			var m := MeshInstance3D.new()
			var s := SphereMesh.new()
			s.radius = size
			s.height = size * 2.0
			s.radial_segments = 20
			s.rings = 10
			m.mesh = s
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://shaders/toon.gdshader")
			mat.set_shader_parameter(&"paint", Prop.white())
			mat.set_shader_parameter(&"tint", Color(0.24, 0.23, 0.28))
			mat.set_shader_parameter(&"rim_power", 2.5)
			m.material_override = mat
			add_child(m)
	if look in [Look.FIRE, Look.BIG_FIRE, Look.ORB]:
		var l := OmniLight3D.new()
		l.light_color = tint
		l.omni_range = 4.0 if look != Look.BIG_FIRE else 8.0
		l.light_energy = 1.6
		add_child(l)


static var _shaft: ArrayMesh


func _add_arrow(length: float) -> void:
	var m := MeshInstance3D.new()
	if _shaft == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# 대, 촉, 깃. -z가 앞
		for quad: Array in [
			[Vector3(0.012, 0.012, 0), Vector3(0, 0, -0.86), Color("8a6236")],
			[Vector3(-0.012, 0.012, 0), Vector3(0, 0, -0.86), Color("6e4c28")],
			[Vector3(0.055, 0, 0), Vector3(0, 0, -0.2), Color("f4f0e6")],
			[Vector3(0, 0.055, 0), Vector3(0, 0, -0.2), Color("d9d2c2")],
		]:
			st.set_color(quad[2])
			var a: Vector3 = quad[0]
			var b: Vector3 = quad[1]
			for p: Vector3 in [-a, a, a + b, -a, a + b, -a + b]:
				st.add_vertex(p)
		st.set_color(Color("cfd6e0"))
		for side: Vector3 in [Vector3(0.045, 0, 0), Vector3(0, 0.045, 0)]:
			for p: Vector3 in [side + Vector3(0, 0, -0.84), Vector3(0, 0, -1.05), -side + Vector3(0, 0, -0.84)]:
				st.add_vertex(p)
		_shaft = st.commit()
	m.mesh = _shaft
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material_override = mat
	m.scale = Vector3.ONE * length
	m.position.z = 0.5 * length
	add_child(m)


func tick(dt: float) -> void:
	_age += dt
	velocity.y -= gravity * dt
	var from := position
	var to := from + velocity * dt
	var dir := velocity.normalized()
	if roll:
		to.y = arena.terrain.height(to.x, to.z) + size
	if dir.length_squared() > 0.5 and absf(dir.y) < 0.99 and not roll:
		look_at_from_position(from, to, Vector3.UP)
	_hit_actors(from, to, dir)
	if done:
		return
	position = to
	_hit_ground(dir)
	_draw_trail(from, to, dt)
	if _age > life or to.y < -8.0:
		done = true


func _hit_actors(from: Vector3, to: Vector3, dir: Vector3) -> void:
	if hostile:
		var p := arena.player
		if not p.dead and p not in _hit:
			var at := p.swept(from, to, size)
			if at != Vector3.INF and not p.evading():
				_hit.append(p)
				on_hit.call(p, at, dir)
				done = true
		return
	for m in arena.monsters:
		if m.dead or m in _hit:
			continue
		var at := m.swept(from, to, size)
		if at == Vector3.INF:
			continue
		_hit.append(m)
		on_hit.call(m, at, dir)
		if pierce <= 0:
			done = true
			return
		pierce -= 1


func _hit_ground(dir: Vector3) -> void:
	if roll:
		return
	var floor_y := arena.terrain.height(position.x, position.z)
	if position.y > floor_y + (size if bounce > 0.0 else 0.0):
		return
	position.y = floor_y + (size if bounce > 0.0 else 0.0)
	if bounce > 0.0 and _age < life:
		velocity = Vector3(velocity.x * 0.72, absf(velocity.y) * bounce, velocity.z * 0.72)
		arena.fx.step_dust(position)
		return
	on_hit.call(null, position, dir)
	done = true


func _draw_trail(from: Vector3, to: Vector3, dt: float) -> void:
	var fx := arena.fx
	_trail += dt
	match _look:
		Look.ARROW, Look.BOLT:
			fx.streak(from - velocity * dt * 0.6, to, 0.07, Color(color, 0.7), 0.1)
		Look.FIRE, Look.BIG_FIRE:
			var s := size * (2.6 if _look == Look.FIRE else 2.2)
			fx.bit(Fx.Cell.GLOW, to, s * 2.4, 0.05, Color(color, 0.8), { glow = 1.0, size_end = s * 2.4 })
			while _trail > 0.012:
				_trail -= 0.012
				var at := from.lerp(to, randf()) + Fx.scatter(size * 0.35)
				fx.bit(Fx.Cell.PUFF, at, s * randf_range(0.5, 0.8), randf_range(0.14, 0.28), Color("ffe27a") if randf() < 0.5 else color, {
					velocity = -velocity * 0.06 + Fx.scatter(0.6, 0.5), color_end = Color("e8481c"), size_end = 0.02, glow = 0.35,
				})
		Look.BOMB, Look.BALL:
			rotation.x -= dt * 14.0
			if _look == Look.BOMB:
				fx.bit(Fx.Cell.GLOW, position + Vector3(0, size, 0), 0.22, 0.16, Color("ffd06a"), { velocity = Fx.scatter(1.5, 1.5), glow = 1.0 })
			elif _trail > 0.05:
				_trail = 0.0
				fx.puff(position - Vector3(0, size * 0.8, 0), size, Color(fx.dust, 0.9), 1, 1.2, 0.8)
		Look.ORB, Look.ICE:
			fx.bit(Fx.Cell.ORB, to, size * 3.4, 0.045, color, { size_end = size * 3.4, color_end = color, turn = _age * 9.0 })
			fx.bit(Fx.Cell.GLOW, to, size * 6.0, 0.05, Color(color, 0.6), { glow = 1.0, size_end = size * 6.0 })
			if _trail > 0.02:
				_trail = 0.0
				fx.bit(Fx.Cell.GLOW, from, size * 3.0, 0.28, Color(color, 0.7), { glow = 1.0 })
