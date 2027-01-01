class_name SkillRing
extends Control
## 스킬이나 궁극기 하나. 차오르는 고리와 아이콘, 누를 키를 보여 준다.

var full := false

var _icon: Sprite2D
var _zoom := 1.0
var _r := 60.0
var _color := Color.WHITE
var _value := 0.0
var _text: Label
var _pop := 0.0
var _clock := 0.0


func _init(radius: float, icon: Texture2D, color: Color, key: String) -> void:
	_r = radius
	_color = color
	size = Vector2.ONE * radius * 2
	pivot_offset = size / 2
	mouse_filter = MOUSE_FILTER_IGNORE
	_icon = Kit.picture(self, size / 2, icon, radius * 1.35)
	_zoom = _icon.scale.x
	_text = Kit.label(self, size / 2, "", { size = int(radius * 0.72), bold = true, outline = 12 })
	if key:
		var chip := Panel.new()
		chip.mouse_filter = MOUSE_FILTER_IGNORE
		chip.add_theme_stylebox_override(&"panel", Radar._plate())
		chip.size = Vector2(46, 42)
		chip.position = Vector2(radius - 23, radius * 2 - 14)
		add_child(chip)
		Kit.label(chip, chip.size / 2, key, { size = 26 })


## value는 0~1로 찬 정도, left는 남은 초(0이면 안 보인다).
func tick(dt: float, value: float, left: float) -> void:
	_clock += dt
	if value >= 1.0 and not full:
		_pop = 1.0
	full = value >= 1.0
	_value = value
	_pop *= exp(-dt * 6.0)
	_text.text = str(ceili(left)) if left > 0.0 else ""
	_icon.modulate = Color.WHITE if full else Color(0.45, 0.48, 0.6)
	_icon.scale = Vector2.ONE * _zoom * (1.0 + _pop * 0.35 + (0.05 * sin(_clock * 6.0) if full else 0.0))
	queue_redraw()


func _draw() -> void:
	var c := size / 2
	if full:
		draw_texture_rect(Art.shape(&"glow"), Rect2(c - Vector2.ONE * _r * 1.75, Vector2.ONE * _r * 3.5), false, Color(_color, 0.55 + 0.2 * sin(_clock * 6.0)))
	draw_circle(c, _r, Color(0.05, 0.08, 0.18, 0.82))
	draw_arc(c, _r - 5, 0, TAU, 64, Color(0.2, 0.25, 0.4, 0.9), 9.0, true)
	if _value > 0.0:
		draw_arc(c, _r - 5, -PI / 2, -PI / 2 + TAU * minf(_value, 0.9999), 64, _color if full else Color(_color.darkened(0.25), 0.9), 9.0, true)
	draw_arc(c, _r, 0, TAU, 64, Color("d8b878") if full else Color(0.4, 0.42, 0.5), 3.0, true)
