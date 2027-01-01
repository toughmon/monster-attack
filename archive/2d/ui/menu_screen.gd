class_name MenuScreen
extends Control
## 메뉴 화면의 바탕. 1920x1080 판을 화면 한가운데 두고, 배경 그림은 화면을 꽉 채운다.

## 글자와 버튼을 올리는 판.
var board := Control.new()
## 배경 그림을 올리는 판. 1920x1080 좌표를 그대로 쓴다.
var backdrop := Node2D.new()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	board.size = Vector2(Field.WIDTH, Field.HEIGHT)
	board.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(backdrop)
	add_child(board)
	resized.connect(_fit)


func _ready() -> void:
	_fit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		go_back()


## 안드로이드의 뒤로 가기와 Esc.
func go_back() -> void:
	pass


func toast(text: String, y := 800.0, hold := 1.0) -> void:
	Kit.toast(board, Vector2(Field.WIDTH / 2, y), text, hold)


func paint(texture: Texture2D, tint := Color.WHITE) -> void:
	var s := Kit.picture(backdrop, Vector2(Field.WIDTH, Field.HEIGHT) / 2, texture)
	s.scale = Vector2.ONE * maxf(Field.WIDTH / texture.get_width(), Field.HEIGHT / texture.get_height())
	s.modulate = tint


func _fit() -> void:
	var design := Vector2(Field.WIDTH, Field.HEIGHT)
	board.position = (size - design) / 2
	var k := maxf(size.x / design.x, size.y / design.y)
	backdrop.scale = Vector2.ONE * k
	backdrop.position = (size - design * k) / 2
