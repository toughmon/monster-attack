extends CanvasLayer
## 화면 전환. 어두워졌다가 밝아지며 바꾼다.

const TITLE := "res://ui/title.tscn"
const STAGES := "res://ui/stages.tscn"
const PARTY := "res://ui/party.tscn"
const BATTLE := "res://game/battle.tscn"

## 고른 스테이지. 영웅 고르기와 전투 화면이 읽는다.
var stage_index := 0

var _shade := ColorRect.new()
var _busy := false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shade.color = Color(0.03, 0.055, 0.15)
	_shade.modulate.a = 0.0
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_shade)


func go(scene: String) -> void:
	if _busy:
		return
	_busy = true
	var t := create_tween()
	t.tween_property(_shade, ^"modulate:a", 1.0, 0.16)
	await t.finished
	get_tree().change_scene_to_file(scene)
	await get_tree().process_frame
	t = create_tween()
	t.tween_property(_shade, ^"modulate:a", 0.0, 0.2)
	_busy = false
