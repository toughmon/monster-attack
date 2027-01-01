class_name HeroPick
extends TapButton
## 편성 화면의 영웅 카드 한 장.

const _SIZE := Vector2(262, 306)

var _box := StyleBoxFlat.new()
var _level: Label
var _badge := Panel.new()
var _number: Label


func _init(at: Vector2, hero: HeroData) -> void:
	super(at, _SIZE)
	_box.set_corner_radius_all(14)
	_box.anti_aliasing = true
	for s: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		add_theme_stylebox_override(s, _box)
	Kit.picture(self, _SIZE / 2 - Vector2(0, 42), Art.tex("face-%s" % hero.id), 206.0)
	_level = Kit.label(self, _SIZE / 2 + Vector2(98, 40), "", { size = 30, bold = true, outline = 12, align = 1 })
	Kit.label(self, _SIZE / 2 + Vector2(0, 88), hero.title, { size = 34, bold = true })
	Kit.label(self, _SIZE / 2 + Vector2(0, 126), hero.role, { size = 24, color = Kit.MUTED })
	var disc := StyleBoxFlat.new()
	disc.bg_color = Color("ffd34a")
	disc.border_color = Color("3a2200")
	disc.set_border_width_all(4)
	disc.set_corner_radius_all(32)
	_badge.add_theme_stylebox_override(&"panel", disc)
	_badge.size = Vector2(62, 62)
	_badge.position = Vector2(-4, -4)
	_badge.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_badge)
	_number = Kit.label(_badge, Vector2(31, 30), "", { size = 34, bold = true, color = Color("3a2200") })


## order는 파티에서의 순서. 파티에 없으면 -1.
func show_state(order: int, level: int, focused: bool) -> void:
	_badge.visible = order >= 0
	_number.text = str(order + 1)
	_level.text = "Lv.%d" % level
	_box.bg_color = Color("2c4288") if order >= 0 else Color("14224f")
	_box.border_color = Color.WHITE if focused else Color("ffd34a") if order >= 0 else Color("3d548f")
	_box.set_border_width_all(7 if focused else 5)
