class_name Bar
extends Control
## 둥근 게이지. 테두리, 홈, 윤이 나는 채움으로 그린다.

@export var color := Color("67d84a"):
	set(v):
		if v != color:
			color = v
			queue_redraw()
@export_range(0, 1) var value := 1.0:
	set(v):
		v = clampf(v, 0.0, 1.0)
		if v != value:
			value = v
			queue_redraw()

var _edge := StyleBoxFlat.new()


func _init(at := Vector2.ZERO, bar_size := Vector2(100, 12), fill := Color("67d84a")) -> void:
	size = bar_size
	position = at - bar_size / 2
	color = fill
	mouse_filter = MOUSE_FILTER_IGNORE
	_edge.bg_color = Color("0a1026")
	_edge.set_corner_radius_all(ceili(bar_size.y / 2))


func _draw() -> void:
	draw_style_box(_edge, Rect2(Vector2.ZERO, size))
	var inner := Rect2(Vector2.ZERO, size).grow(-maxf(2.0, roundf(size.y * 0.14)))
	draw_texture_rect(Art.shape(&"bar_back"), inner, false)
	inner.size.x *= value
	draw_texture_rect(Art.shape(&"bar_fill"), inner, false, color)
