class_name Prop
extends RefCounted
## 뼈가 없는 모델(성, 나무, 바위, 탑). tools/gen3d의 castle, rocks, plants, towers가 짓는다.
## 재질 이름마다 무늬를 이어 붙인다. 성문과 성벽은 실제 크기, 나머지는 키가 1이고 발밑 가운데가 원점이다.

const _PAINT: Dictionary[StringName, Array] = {
	&"stone": ["wall", Color.WHITE], &"roof": ["roof", Color.WHITE], &"wood": ["planks", Color.WHITE], &"rock": ["cliff", Color(1.08, 1.06, 1.04)],
	&"violet": ["cliff", Color(0.80, 0.62, 0.96)], &"red": ["redrock", Color.WHITE], &"ice": ["ice", Color.WHITE], &"basalt": ["basalt", Color(1.05, 0.98, 1.08)],
	&"moss": ["grass", Color(0.92, 0.98, 0.80)], &"snow": ["snow", Color.WHITE], &"cobble": ["cobble", Color.WHITE], &"bark": ["bark", Color.WHITE],
	&"rings": ["rings", Color.WHITE], &"leaf": ["leaf", Color.WHITE], &"needle": ["needle", Color.WHITE],
}
const _PLAIN: Dictionary[StringName, Color] = {
	&"iron": Color("474b5c"), &"gold": Color("f0b53c"), &"cloth": Color("2f62c8"), &"red_cloth": Color("c8352c"), &"dark": Color("14121c"), &"cream": Color("f6ecd2"),
	&"cap": Color("d8402e"), &"petal": Color("f0689e"), &"cactus": Color("5f9a4a"), &"bronze": Color("b8763a"), &"silver": Color("bcc6da"),
}
## 스스로 빛나는 것.
const _GLOW: Dictionary[StringName, Color] = { &"crystal": Color("a050ff"), &"lava": Color("ff6a1e"), &"glowice": Color("7fdcff") }
## 바람에 흔들리는 정도.
const _SWAY: Dictionary[StringName, float] = { &"leaf": 0.018, &"needle": 0.012 }

static var _meshes: Dictionary[StringName, Mesh] = {}
static var _materials: Dictionary[StringName, ShaderMaterial] = {}
static var _white: ImageTexture


static func mesh(id: StringName) -> Mesh:
	if id not in _meshes:
		var carved := "res://models/props/%s.glb" % id # 캐릭터 모델에서 떼어 낸 것. 무늬가 따로 있다
		var own := ResourceLoader.exists(carved)
		var scene: Node = (load(carved if own else "res://models/built/%s.glb" % id) as PackedScene).instantiate()
		var m := (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.duplicate() as ArrayMesh
		scene.free()
		for i in m.get_surface_count():
			if own:
				m.surface_set_material(i, _dress(load("res://models/props/%s.png" % id), Color.WHITE, 1.7))
			else:
				m.surface_set_material(i, material(m.surface_get_material(i).resource_name))
		_meshes[id] = m
	return _meshes[id]


static func material(id: StringName) -> ShaderMaterial:
	if id not in _materials:
		var m: ShaderMaterial
		if id in _PAINT:
			m = _dress(load("res://assets/ground/%s.webp" % _PAINT[id][0]), _PAINT[id][1], 1.5, _SWAY.get(id, 0.0))
			m.set_shader_parameter(&"rim_power", 0.0)
		else:
			m = _dress(white(), _PLAIN.get(id, _GLOW.get(id, Color.MAGENTA)), 1.5)
			m.set_shader_parameter(&"rim_power", 0.3)
			if id in _GLOW:
				m.set_shader_parameter(&"glow", 0.9)
		_materials[id] = m
	return _materials[id]


static func _dress(paint: Texture2D, tint: Color, line: float, sway := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/toon.gdshader")
	m.set_shader_parameter(&"paint", paint)
	m.set_shader_parameter(&"tint", tint)
	m.set_shader_parameter(&"sway", sway)
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://shaders/outline.gdshader")
	ink.set_shader_parameter(&"width", line)
	ink.set_shader_parameter(&"ratio", 1.0)
	ink.set_shader_parameter(&"most", 0.012 if sway > 0.0 else 0.026)
	if sway > 0.0: # 잎은 낱장이 작아서 검은 선을 두르면 얼룩이 된다
		ink.set_shader_parameter(&"ink", Color(0.10, 0.20, 0.08))
	ink.set_shader_parameter(&"sink", 0.0)
	ink.set_shader_parameter(&"sway", sway)
	m.next_pass = ink
	return m


static func white() -> ImageTexture:
	if _white == null:
		var im := Image.create(4, 4, false, Image.FORMAT_RGB8)
		im.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(im)
	return _white


static func make(id: StringName, size := 1.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh(id)
	m.scale = Vector3.ONE * size
	return m


## 달아오른 하나. 함께 쓰는 재질을 건드리지 않게 온 몸을 새 재질로 덮는다.
static func burning(id: StringName, size: float, tint: Color, flash: Color) -> MeshInstance3D:
	var m := make(id, size)
	var mat := (m.mesh.surface_get_material(0) as ShaderMaterial).duplicate() as ShaderMaterial
	mat.set_shader_parameter(&"tint", tint)
	mat.set_shader_parameter(&"flash", flash)
	m.material_override = mat
	return m


## 같은 모델을 여러 곳에 한꺼번에 놓는다.
static func scatter(id: StringName, spots: Array[Transform3D]) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh(id)
	multi.instance_count = spots.size()
	for i in spots.size():
		multi.set_instance_transform(i, spots[i])
	var n := MultiMeshInstance3D.new()
	n.multimesh = multi
	return n
