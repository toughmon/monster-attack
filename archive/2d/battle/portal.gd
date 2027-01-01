class_name Portal
extends Node2D
## 레인 끝의 포털. 다음에 나올 위협을 색으로 예고한다.

const _SHADER := preload("res://shaders/vortex.gdshader")
const _QUIET := Color("6a4f98")

var _vortex := Sprite2D.new()
var _glow := Sprite2D.new()
var _tag: Label
var _spin := randf() * 9.0
var _clock := 0.0


## painted면 배경에 이미 그려진 포털이라 소용돌이만 얹는다.
func _init(at: Vector2, stretch: Vector2, painted: bool) -> void:
	position = at
	z_index = 2 if painted else 60 + int(at.y / 10)
	if not painted:
		var frame := Sprite2D.new()
		frame.texture = Art.tex(&"portal")
		frame.centered = false
		frame.offset = -Art.frame(&"portal").pivot
		frame.scale = stretch
		add_child(frame)
	var height := 186.0 * stretch.y
	var middle := Vector2(0, -height * 0.48)

	var f := Art.frame(&"portal-swirl")
	var page: Texture2D = f.page
	var mat := ShaderMaterial.new()
	mat.shader = _SHADER
	var spot: Vector2 = f.rect.position / page.get_size()
	var extent: Vector2 = f.rect.size / page.get_size()
	mat.set_shader_parameter(&"region", Vector4(spot.x, spot.y, extent.x, extent.y))
	_vortex.texture = page
	_vortex.material = mat
	_vortex.scale = Vector2(92, 182) * stretch / page.get_size()
	_vortex.position = middle
	add_child(_vortex)

	_glow.texture = Art.shape(&"glow")
	_glow.material = Art.additive
	_glow.scale = Vector2(1.1, 1.5) * height / 128.0
	_glow.position = middle
	add_child(_glow)
	_tag = Kit.label(self, middle, "", { size = 38, bold = true, outline = 12 })
	_tag.z_as_relative = false
	_tag.z_index = 3800


## threat가 -1이면 조용한 레인.
func tick(dt: float, threat: int, announce: bool) -> void:
	_clock += dt
	_spin += dt * (1.5 if threat >= 0 else 0.6)
	var color := MonsterData.THREAT_COLOR[threat] if threat >= 0 else _QUIET
	var beat := 0.5 + sin(_clock * 3.0 + position.y) * 0.5
	_vortex.material.set_shader_parameter(&"spin", _spin)
	_vortex.modulate = Color(color, 1.0 if threat >= 0 else 0.75)
	_glow.modulate = Color(color, 0.2 + beat * 0.2 if threat >= 0 else 0.05)
	_tag.text = MonsterData.THREAT_LABEL[threat] if announce and threat >= 0 else ""
