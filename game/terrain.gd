class_name Terrain
extends Node3D
## 전장의 땅. 높이를 식으로 만들어 두고 누구나 height()로 묻는다.
## 물리 엔진 없이도 걷고, 탄이 박히고, 바닥 표시가 땅에 붙는다.

## 걸어 다닐 수 있는 네모(x, z).
const FIELD := Rect2(-25, -47, 50, 80)
const GATE_Z := 33.0

const _HALF := Vector2i(52, 68)
const _CORNER := 9.0
const _PATH_HALF := 2.5

var paths: Array[PackedVector2Array] = []

var _w := _HALF.x * 2 + 1
var _h := _HALF.y * 2 + 1
var _heights := PackedFloat32Array()
## 길의 정도(0~1).
var _trail := PackedFloat32Array()
var _noise := FastNoiseLite.new()


func setup(stage: StageData) -> void:
	paths = stage.paths()
	_noise.seed = stage.map_seed
	_noise.frequency = 0.045
	_noise.fractal_octaves = 3
	_build_grid()
	_build_mesh(stage)


## 놀이터 가장자리까지의 거리. 안쪽이 양수.
func inside(x: float, z: float) -> float:
	var c := FIELD.get_center()
	var q := Vector2(absf(x - c.x), absf(z - c.y)) - FIELD.size / 2 + Vector2(_CORNER, _CORNER)
	return _CORNER - Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() - minf(maxf(q.x, q.y), 0.0)


func height(x: float, z: float) -> float:
	var fx := clampf(x + _HALF.x, 0.0, _w - 1.001)
	var fz := clampf(z + _HALF.y, 0.0, _h - 1.001)
	var i := int(fx)
	var j := int(fz)
	fx -= i
	fz -= j
	var k := j * _w + i
	return lerpf(lerpf(_heights[k], _heights[k + 1], fx), lerpf(_heights[k + _w], _heights[k + _w + 1], fx), fz)


func at(x: float, z: float) -> Vector3:
	return Vector3(x, height(x, z), z)


func normal(x: float, z: float) -> Vector3:
	return Vector3(height(x - 0.5, z) - height(x + 0.5, z), 1.0, height(x, z - 0.5) - height(x, z + 0.5)).normalized()


func trail(x: float, z: float) -> float:
	var i := clampi(roundi(x) + _HALF.x, 0, _w - 1)
	var j := clampi(roundi(z) + _HALF.y, 0, _h - 1)
	return _trail[j * _w + i]


func path_distance(p: Vector2) -> float:
	var best := INF
	for line in paths:
		for i in line.size() - 1:
			best = minf(best, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])))
	return sqrt(best)


## 반지름 r인 몸이 밖으로 나가지 않게 밀어 넣는다.
func clamp_inside(p: Vector3, r: float) -> Vector3:
	var d := inside(p.x, p.z) - r
	if d < 0.0:
		var e := 0.25
		var g := Vector2(inside(p.x + e, p.z) - inside(p.x - e, p.z), inside(p.x, p.z + e) - inside(p.x, p.z - e)).normalized()
		p.x -= g.x * d
		p.z -= g.y * d
	return p


## 땅에 부딪히는 곳까지의 거리. 안 부딪히면 INF.
func raycast(from: Vector3, dir: Vector3, reach: float) -> float:
	var t := 0.0
	while t < reach:
		var p := from + dir * t
		var gap := p.y - height(p.x, p.z)
		if gap <= 0.0:
			return t
		t += maxf(0.12, gap * 0.5)
	return INF


func _build_grid() -> void:
	_heights.resize(_w * _h)
	_trail.resize(_w * _h)
	for j in _h:
		for i in _w:
			var x := float(i - _HALF.x)
			var z := float(j - _HALF.y)
			var n := _noise.get_noise_2d(x, z)
			var d := path_distance(Vector2(x, z))
			var wobble := _noise.get_noise_2d(x * 6.0 + 90.0, z * 6.0) * 1.1
			var on := 1.0 - smoothstep(_PATH_HALF - 0.7, _PATH_HALF + 0.9, d + wobble)
			# 성문 앞과 포털 앞은 넓게 다져진 마당
			on = maxf(on, 1.0 - smoothstep(6.5, 9.0, Vector2(x, z).distance_to(Vector2(0, 31)) + wobble))
			var k := j * _w + i
			_trail[k] = on
			var soft := n * 1.5 * (1.0 - smoothstep(6.0, 1.5, d)) - on * 0.14
			var out := -inside(x, z)
			var rise := 0.0
			if z < GATE_Z - 3.0: # 성벽 쪽은 평평하게 둔다
				var steep := smoothstep(0.3, 7.5, out + n * 2.2)
				rise = steep * (5.5 + 4.5 * _noise.get_noise_2d(x * 1.7 - 40.0, z * 1.7)) + maxf(0.0, out - 7.0) * 0.35
			_heights[k] = soft * smoothstep(GATE_Z, GATE_Z - 8.0, z) + rise


func _build_mesh(stage: StageData) -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()
	for j in _h:
		for i in _w:
			var x := i - _HALF.x
			var z := j - _HALF.y
			verts.append(Vector3(x, _heights[j * _w + i], z))
			normals.append(normal(x, z))
			var patch := clampf(0.5 + _noise.get_noise_2d(x * 2.3 + 300.0, z * 2.3) * 0.9, 0.0, 1.0)
			colors.append(Color(_trail[j * _w + i], patch, smoothstep(0.0, 3.0, inside(x, z)), 1.0))
			if i + 1 < _w and j + 1 < _h:
				var a := j * _w + i
				index.append_array([a, a + 1, a + _w, a + 1, a + _w + 1, a + _w])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/ground.gdshader")
	mat.set_shader_parameter(&"ground", stage.ground)
	mat.set_shader_parameter(&"path", stage.path)
	mat.set_shader_parameter(&"cliff", stage.cliff)
	mesh.surface_set_material(0, mat)
	var body := MeshInstance3D.new()
	body.mesh = mesh
	add_child(body)

	# 바닥 표시 셰이더가 땅에 붙을 수 있게 높이를 그림으로 넘긴다
	var image := Image.create_from_data(_w, _h, false, Image.FORMAT_RF, _heights.to_byte_array())
	RenderingServer.global_shader_parameter_set(&"terrain_height", ImageTexture.create_from_image(image))
	RenderingServer.global_shader_parameter_set(&"terrain_half", Vector2(_HALF))
