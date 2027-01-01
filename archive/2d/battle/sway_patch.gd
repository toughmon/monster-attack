class_name SwayPatch
extends MeshInstance2D
## 배경 그림에서 네모 하나를 떼어 같은 자리에 다시 그리고 바람에 흔든다.
## 테두리가 고정되어 이음매가 보이지 않는다. 움직임은 셰이더가 맡는다.

const _SHADER := preload("res://shaders/sway.gdshader")


## area는 폭이 art_width인 그림 좌표다.
func _init(source: Texture2D, art_width: float, area: Rect2, amp: float, cloth: bool) -> void:
	var k := source.get_width() / art_width
	var cells := Vector2i(4, 8) if cloth else Vector2i(7, 7)
	var bounds := Rect2(Vector2.ZERO, source.get_size() / k)
	var points: PackedVector2Array = []
	var uvs: PackedVector2Array = []
	var colors: PackedColorArray = []
	var indices: PackedInt32Array = []
	for j in cells.y + 1:
		for i in cells.x + 1:
			var f := Vector2(float(i) / cells.x, float(j) / cells.y)
			var p := (area.position + area.size * f).clamp(bounds.position, bounds.end)
			points.append(p)
			uvs.append(p * k / source.get_size())
			var across := maxf(0.0, sin(f.x * PI))
			var down := maxf(0.0, sin(f.y * PI))
			colors.append(Color(sqrt(across) * down if cloth else pow(across * down, 0.7), 0, 0))
			if i < cells.x and j < cells.y:
				var a := j * (cells.x + 1) + i
				var b := a + cells.x + 1
				indices.append_array([a, a + 1, b, a + 1, b, b + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var grid := ArrayMesh.new()
	grid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	mesh = grid
	texture = source
	var mat := ShaderMaterial.new()
	mat.shader = _SHADER
	mat.set_shader_parameter(&"amp", amp)
	mat.set_shader_parameter(&"cloth", cloth)
	mat.set_shader_parameter(&"speed", 2.6 if cloth else randf_range(1.3, 1.7))
	mat.set_shader_parameter(&"phase", randf() * 6.0)
	material = mat
