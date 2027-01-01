extends Node
## 아틀라스 그림을 이름으로 꺼내는 곳. 좌표는 tools/build_assets.py가 만든 json에 있다.

const _PAGES := {
	&"fx": [preload("res://assets/fx/fx-0.webp")],
	&"ui": [preload("res://assets/ui/ui-0.webp")],
}
const _MAPS := {
	&"fx": preload("res://assets/fx/fx.json"),
	&"ui": preload("res://assets/ui/ui.json"),
}

## 빛나는 효과에 쓰는 더하기 섞기.
var additive := _make_additive()

## 이름마다 { page: Texture2D, rect: Rect2, pivot: Vector2 }.
var _frames: Dictionary[StringName, Dictionary] = {}
var _textures: Dictionary[StringName, Texture2D] = {}


func _init() -> void:
	for group: StringName in _MAPS:
		var map: Dictionary = _MAPS[group].data
		for key: String in map:
			var f: Array = map[key]
			_frames[StringName(key)] = {
				page = _PAGES[group][int(f[0])], rect = Rect2(f[1], f[2], f[3], f[4]), pivot = Vector2(f[5], f[6]),
			}


func _make_additive() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m


func has(id: StringName) -> bool:
	return id in _frames


func frame(id: StringName) -> Dictionary:
	return _frames[id]


func tex(id: StringName) -> Texture2D:
	if id not in _textures:
		var t := AtlasTexture.new()
		t.atlas = _frames[id].page
		t.region = _frames[id].rect
		_textures[id] = t
	return _textures[id]


## assets/shapes의 낱장 그림(효과와 HUD).
func shape(id: StringName) -> Texture2D:
	if id not in _textures:
		_textures[id] = load("res://assets/shapes/%s.png" % id)
	return _textures[id]
