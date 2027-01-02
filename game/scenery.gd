class_name Scenery
extends Node3D
## 전장의 풍경: 하늘, 해, 안개, 성벽, 포털, 숲, 풀, 날씨.

const _GRASS_CELL := 10.0
## 성문 가운데에서 첫 성벽이 시작되는 곳까지.
const _GATE_HALF := 6.0

var sun := DirectionalLight3D.new()

var _arena: Arena
var _stage: StageData
var _gate: Node3D
var _gate_shake := 0.0
var _portals: Array[ShaderMaterial] = []
var _portal_heat: Array[float] = []
var _weather := 0.0
var _rng := RandomNumberGenerator.new()


func setup(arena: Arena) -> void:
	_arena = arena
	_stage = arena.stage
	_rng.seed = _stage.map_seed * 7919
	arena.fx.dust = _average(_stage.path).lightened(0.25)
	arena.fx.set_fog(_stage.fog, _stage.fog_density)
	_build_air()
	_build_castle()
	_build_portals()
	_build_props()
	_build_grass()


func _average(t: Texture2D) -> Color:
	var im := t.get_image()
	if im.is_compressed():
		im.decompress()
	im.resize(1, 1, Image.INTERPOLATE_LANCZOS)
	return im.get_pixel(0, 0)


func _build_air() -> void:
	sun.rotation_degrees = Vector3(_stage.sun_angle.x, _stage.sun_angle.y, 0)
	sun.light_color = _stage.sun_color
	sun.light_energy = _stage.sun_energy
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 75.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if not OS.has_feature("mobile") else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_blur = 0.8
	sun.shadow_normal_bias = 1.2
	add_child(sun)
	var sky := ShaderMaterial.new()
	sky.shader = preload("res://shaders/sky.gdshader")
	sky.set_shader_parameter(&"top", _stage.sky_top)
	sky.set_shader_parameter(&"horizon", _stage.sky_horizon)
	var gloom := clampf(0.25 + _stage.sky_top.get_luminance() * 3.0, 0.3, 1.0) # 어두운 하늘에는 구름도 어둡게
	sky.set_shader_parameter(&"cloud", Color.WHITE.lerp(_stage.sky_horizon, 0.45) * Color(gloom, gloom, gloom))
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = _stage.ambient
	env.ambient_light_energy = 0.75
	env.fog_enabled = true
	env.fog_light_color = _stage.fog
	env.fog_density = _stage.fog_density
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.05
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.04
	if not OS.has_feature("mobile"):
		env.ssao_enabled = true
		env.ssao_radius = 1.2
		env.ssao_intensity = 1.6
	var holder := WorldEnvironment.new()
	holder.environment = env
	add_child(holder)


# ------------------------------------------------------------------ 성


func _build_castle() -> void:
	_gate = Prop.make(&"gatehouse")
	_gate.position = Vector3(0, -0.15, Terrain.GATE_Z + 1.7)
	_gate.rotation.y = PI
	add_child(_gate)
	for side: float in [-1.0, 1.0]:
		for i in 6:
			var wall := Prop.make(&"rampart_a" if i % 2 == 0 else &"rampart_b")
			wall.position = Vector3(side * (_GATE_HALF + 8.0 * (i + 0.5)), -0.15, Terrain.GATE_Z + 1.2)
			wall.rotation.y = PI
			add_child(wall)
	for spot: Array in [[Vector3(-29, 0, 50), 19.0, 2.8], [Vector3(27, 0, 54), 23.0, 3.4], [Vector3(-1, 0, 62), 33.0, PI]]:
		var keep := Prop.make(&"keep", spot[1])
		keep.position = spot[0]
		keep.rotation.y = spot[2]
		add_child(keep)
	for side: float in [-1.0, 1.0]:
		var at := _arena.terrain.at(side * 5.6, Terrain.GATE_Z - 2.6)
		var fire := Prop.make(&"brazier", 1.7)
		fire.position = at
		add_child(fire)
		_arena.pillars.append(Vector4(at.x, at.z, 0.5, 1.7))
		var light := OmniLight3D.new()
		light.light_color = Color("ffb060")
		light.omni_range = 7.0
		light.light_energy = 1.5
		light.position = at + Vector3(0, 2.0, 0)
		add_child(light)


func gate_hit(amount: float) -> void:
	_gate_shake = minf(1.0, _gate_shake + 0.3 + amount * 0.1)


func gate_fall() -> void:
	_arena.fx.run(Node3D.new(), 1.6, func(k: float) -> void:
		_gate.rotation.x = k * k * 0.12
		_gate.position.y = -0.1 - 3.0 * k * k
		if randf() < 0.5:
			_arena.fx.puff(_gate.position + Vector3(randf_range(-4, 4), randf_range(1, 5), -2), 2.2, Color(0.7, 0.66, 0.6, 0.9), 1, 2.0, 1.0))


# ------------------------------------------------------------------ 포털


func _build_portals() -> void:
	for line in _arena.terrain.paths:
		var a := line[0]
		var dir := (line[1] - a).normalized()
		var root := Node3D.new()
		root.position = _arena.terrain.at(a.x, a.y)
		root.rotation.y = atan2(dir.x, dir.y)
		add_child(root)
		var stone := Prop.make(&"portal", 6.4)
		root.add_child(stone)
		var disc := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(4.9, 5.1)
		disc.mesh = quad
		disc.position = Vector3(0, 2.75, 0)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/portal.gdshader")
		disc.material_override = mat
		root.add_child(disc)
		_portals.append(mat)
		_arena.pillars.append(Vector4(a.x, a.y, 6.5, 0.0)) # 나오는 자리를 막고 서 있지 못하게 한다
		_portal_heat.append(0.0)
		var light := OmniLight3D.new()
		light.light_color = Color("b070ff")
		light.omni_range = 11.0
		light.light_energy = 2.2
		light.position = Vector3(0, 2.6, 1.6)
		root.add_child(light)


## 몬스터가 나올 때 소용돌이가 번쩍인다.
func portal_pulse(index: int) -> void:
	_portal_heat[index] = 1.0


# ------------------------------------------------------------------ 숲과 풀


func _free_spot(p: Vector2, path_gap: float, pad_gap: float) -> bool:
	if _arena.terrain.path_distance(p) < path_gap:
		return false
	for pad in _stage.pads:
		if pad.distance_to(p) < pad_gap:
			return false
	return p.distance_to(Vector2(0, 28)) > 9.0


func _pick_spots(tries: int, want: int, gap: float, ok: Callable) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in tries:
		if out.size() >= want:
			break
		var p := Vector2(_rng.randf_range(-46, 46), _rng.randf_range(-64, 28))
		if not ok.call(p):
			continue
		var clear := true
		for q in out:
			if q.distance_squared_to(p) < gap * gap:
				clear = false
				break
		if clear:
			out.append(p)
	return out


func _build_props() -> void:
	var terrain := _arena.terrain
	# 바깥 언덕의 숲. 놀이터에 가까울수록 작게 두어 시야를 막지 않는다
	var rim := _pick_spots(2600, 170, 2.7, func(p: Vector2) -> bool: return terrain.inside(p.x, p.y) < -1.6 and terrain.path_distance(p) > 4.5)
	var groups: Dictionary[StringName, Array] = {}
	for p in rim:
		var id := _stage.tall[_rng.randi() % _stage.tall.size()]
		var far := clampf(-terrain.inside(p.x, p.y) / 9.0, 0.0, 1.0)
		_put(groups, id, p, _size_of(id) * _rng.randf_range(0.8, 1.15) * lerpf(0.75, 1.25, far))
	# 놀이터 안의 바위와 그루터기. 엄폐물 겸 길잡이가 된다
	var inner := _pick_spots(900, 26, 5.0, func(p: Vector2) -> bool: return terrain.inside(p.x, p.y) > 0.5 and _free_spot(p, 4.6, 4.0))
	for p in inner:
		var id := _stage.small[_rng.randi() % _stage.small.size()]
		var tree := id in [&"oak", &"pine", &"snowpine", &"deadtree"]
		var tall := _size_of(id) * _rng.randf_range(0.55, 0.85)
		if not tree:
			tall = minf(tall, _rng.randf_range(1.5, 2.2)) # 싸움터를 가리지 않을 만큼만
		_put(groups, id, p, tall)
		var box := Prop.mesh(id).get_aabb().size
		_arena.pillars.append(Vector4(p.x, p.y, minf(1.6, (box.x + box.z) * 0.25 * tall * (0.25 if tree else 0.85)), tall))
	for id in groups:
		var spots: Array[Transform3D] = []
		spots.assign(groups[id])
		add_child(Prop.scatter(id, spots))


func _put(groups: Dictionary[StringName, Array], id: StringName, p: Vector2, tall: float) -> void:
	var at := _arena.terrain.at(p.x, p.y) - Vector3(0, tall * 0.035, 0)
	var lean := Basis.from_euler(Vector3(_rng.randf_range(-0.06, 0.06), _rng.randf() * TAU, _rng.randf_range(-0.06, 0.06)))
	groups.get_or_add(id, []).append(Transform3D(lean.scaled(Vector3.ONE * tall), at))


func _size_of(id: StringName) -> float:
	return {
		&"oak": 7.5, &"pine": 9.0, &"snowpine": 8.5, &"mesa": 10.0, &"deadtree": 6.0, &"icerock": 3.2, &"obsidian": 5.5,
		&"bush": 1.4, &"rocks": 1.5, &"boulder": 1.9, &"stump": 1.4, &"cactus": 2.6,
	}.get(id, 2.0)


## 포기마다 흔들리는 풀. 10m 칸으로 나눠 안 보이는 칸은 그리지 않는다.
func _build_grass() -> void:
	if _stage.grass_colors.is_empty():
		return
	var tuft := _tuft_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/grass.gdshader")
	var thick := 9.0 * _stage.grass_density * (0.5 if OS.has_feature("mobile") else 1.0)
	var terrain := _arena.terrain
	for cx in range(-3, 3):
		for cz in range(-6, 4):
			var spots: Array[Transform3D] = []
			var tints: Array[Color] = []
			for i in int(_GRASS_CELL * _GRASS_CELL * thick):
				var x := (cx + _rng.randf()) * _GRASS_CELL
				var z := (cz + _rng.randf()) * _GRASS_CELL
				if terrain.trail(x, z) > 0.25 or z > Terrain.GATE_Z - 1.0:
					continue
				var n := terrain.normal(x, z)
				if n.y < 0.85:
					continue
				var tall := _rng.randf_range(0.22, 0.46)
				spots.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(_rng.randf_range(0.8, 1.3), tall / 0.4, 1.0)), terrain.at(x, z) - Vector3(0, 0.03, 0)))
				tints.append(_stage.grass_colors[_rng.randi() % _stage.grass_colors.size()])
			if spots.is_empty():
				continue
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.use_colors = true
			multi.mesh = tuft
			multi.instance_count = spots.size()
			for i in spots.size():
				multi.set_instance_transform(i, spots[i])
				multi.set_instance_color(i, tints[i])
			var node := MultiMeshInstance3D.new()
			node.multimesh = multi
			node.material_override = mat
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = 52.0
			node.visibility_range_end_margin = 8.0
			node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			add_child(node)


## 휜 잎 다섯 장.
func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var a := TAU * i / 5 + 0.4 * (i % 2)
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * 0.028
		var root := out * 0.05
		var mid := out * 0.10 + Vector3(0, 0.22 + 0.03 * (i % 3), 0)
		var tip := out * 0.22 + Vector3(0, 0.36 + 0.05 * (i % 2), 0)
		for p: Array in [[root - side, 0.0], [root + side, 0.0], [mid + side * 0.8, 0.6], [root - side, 0.0], [mid + side * 0.8, 0.6], [mid - side * 0.8, 0.6], [mid - side * 0.8, 0.6], [mid + side * 0.8, 0.6], [tip, 1.0]]:
			st.set_uv(Vector2(0.5, p[1]))
			st.add_vertex(p[0])
	return st.commit()


# ------------------------------------------------------------------ 시간


func tick(dt: float) -> void:
	_gate_shake = maxf(0.0, _gate_shake - dt * 3.0)
	if _gate_shake > 0.0 and _arena.state != Arena.State.OVER:
		_gate.position.x = sin(_arena.clock * 70.0) * 0.06 * _gate_shake
	var busy := _arena.director.busy_portals()
	for i in _portals.size():
		_portal_heat[i] = maxf(0.0, _portal_heat[i] - dt * 2.5)
		_portals[i].set_shader_parameter(&"heat", _portal_heat[i])
		_portals[i].set_shader_parameter(&"open", 1.0 if i in busy else 0.35)
	for side: float in [-1.0, 1.0]: # 화로의 불
		if randf() < dt * 26.0:
			_arena.fx.bit(Fx.Cell.FLAME, _arena.terrain.at(side * 5.6, Terrain.GATE_Z - 2.6) + Vector3(0, 1.75, 0) + Fx.scatter(0.14), 0.7, 0.42, Color.WHITE, { velocity = Vector3(0, 2.0, 0), turn = 0.0, glow = 0.5, size_end = 0.15 })
	_tick_weather(dt)


func _tick_weather(dt: float) -> void:
	_weather += dt * { "leaf": 5.0, "flake": 42.0, "ember": 20.0, "dust": 14.0 }[_stage.weather]
	var fx := _arena.fx
	while _weather > 1.0:
		_weather -= 1.0
		var at := _arena.player.position + Vector3(randf_range(-16, 16), randf_range(1, 9), randf_range(-20, 10))
		match _stage.weather:
			"leaf":
				fx.bit(Fx.Cell.LEAF, at, 0.2, 5.0, Color("a8d860"), { velocity = Vector3(0.9, -0.55, 0.3), spin = randf_range(-2, 2), size_end = 0.2, color_end = Color("a8d860") })
			"flake":
				fx.bit(Fx.Cell.FLAKE, at, randf_range(0.07, 0.16), 4.5, Color.WHITE, { velocity = Vector3(0.7, -1.5, 0.2), spin = 1.0, size_end = 0.1, color_end = Color(1, 1, 1, 0.2) })
			"ember":
				fx.bit(Fx.Cell.GLOW, at - Vector3(0, 2, 0), randf_range(0.08, 0.2), 3.6, Color("ff8a3a"), { velocity = Vector3(randf_range(-0.4, 0.4), 1.1, 0), glow = 1.0, color_end = Color("c02010") })
			"dust":
				fx.bit(Fx.Cell.GLOW, at - Vector3(0, 1, 0), randf_range(0.05, 0.12), 4.0, Color(1.0, 0.85, 0.6, 0.8), { velocity = Vector3(1.6, 0.1, 0.4), glow = 0.6 })
