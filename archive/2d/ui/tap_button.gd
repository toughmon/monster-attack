class_name TapButton
extends Button
## 누르면 살짝 눌리고 소리가 나는 버튼. skin이 비면 자식만 보이는 투명한 버튼이 된다.

## 눌러도 소용없는 상태면 true로 두어 다른 소리를 낸다.
var deny := false

var _press: Tween


func _init(at: Vector2, dimensions: Vector2, caption := "", skin := &"", font_size := 40) -> void:
	size = dimensions
	position = at - dimensions / 2
	pivot_offset = dimensions / 2
	text = caption
	focus_mode = Control.FOCUS_NONE
	add_theme_font_override(&"font", Kit.BOLD)
	add_theme_font_size_override(&"font_size", font_size)
	add_theme_constant_override(&"outline_size", 10)
	add_theme_color_override(&"font_outline_color", Kit.INK)
	for c: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_disabled_color", &"font_hover_pressed_color"]:
		add_theme_color_override(c, Kit.CREAM)
	set_skin(skin)
	button_down.connect(_squeeze.bind(0.94))
	button_up.connect(_squeeze.bind(1.0))
	pressed.connect(func() -> void: Sfx.play(&"deny" if deny else &"tap"))


func set_skin(skin: StringName) -> void:
	var box: StyleBox = Kit.style(skin) if skin else StyleBoxEmpty.new()
	for s: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"hover_pressed"]:
		add_theme_stylebox_override(s, box)


func set_enabled(on: bool) -> void:
	disabled = not on
	modulate.a = 1.0 if on else 0.55


func _squeeze(to: float) -> void:
	if _press:
		_press.kill()
	_press = create_tween()
	_press.tween_property(self, ^"scale", Vector2.ONE * to, 0.07)
