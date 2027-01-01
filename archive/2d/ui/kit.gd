class_name Kit
extends RefCounted
## 모든 화면이 함께 쓰는 글자, 패널, 알림의 모양.

const BOLD := preload("res://assets/fonts/BlackHanSans-Regular.ttf")
const CREAM := Color("fff3d6")
const GOLD := Color("ffd873")
const MUTED := Color("a9b8dd")
const GREEN := Color("9dff9a")
const RED := Color("ff8a7a")
const INK := Color("0a1026")

static var _styles: Dictionary[StringName, StyleBoxTexture] = {}


## at을 기준으로 자라는 글자. 길이가 바뀌어도 기준점이 움직이지 않는다.
## 옵션은 size, color, bold, outline, align(-1 왼쪽, 0 가운데, 1 오른쪽), wrap(줄바꿈 너비), spacing(줄 간격).
static func label(parent: Node, at: Vector2, text: String, o := {}) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override(&"font_size", o.get("size", 30))
	l.add_theme_color_override(&"font_color", o.get("color", CREAM))
	l.add_theme_constant_override(&"line_spacing", o.get("spacing", 6))
	if o.get("bold", false):
		l.add_theme_font_override(&"font", BOLD)
	if o.get("outline", 0) > 0:
		l.add_theme_constant_override(&"outline_size", o.outline)
		l.add_theme_color_override(&"font_outline_color", INK)
	var align: int = o.get("align", 0)
	l.horizontal_alignment = [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_RIGHT][align + 1]
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.grow_horizontal = [Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN][align + 1]
	l.grow_vertical = Control.GROW_DIRECTION_BOTH
	var half: float = o.get("wrap", 0.0) / 2.0
	if half > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.offset_left = at.x - half
	l.offset_right = at.x + half
	l.offset_top = at.y
	l.offset_bottom = at.y
	parent.add_child(l)
	return l


## 금테를 두른 남색 판. at은 가운데.
static func panel(parent: Node, at: Vector2, dimensions: Vector2, skin := &"panel") -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override(&"panel", style(skin))
	p.size = dimensions
	p.position = at - dimensions / 2
	parent.add_child(p)
	return p


## 아틀라스의 판 그림을 늘여 쓰는 스타일. 모서리 30px은 늘어나지 않는다.
static func style(skin: StringName) -> StyleBoxTexture:
	if skin not in _styles:
		var f := Art.frame(skin)
		var s := StyleBoxTexture.new()
		s.texture = f.page
		s.region_rect = f.rect
		s.set_texture_margin_all(30)
		s.set_content_margin_all(0)
		_styles[skin] = s
	return _styles[skin]


## 그림 하나. extent가 0이면 원래 크기, 아니면 긴 변을 여기에 맞춘다.
static func picture(parent: Node, at: Vector2, texture: Texture2D, extent := 0.0) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = texture
	s.position = at
	if extent > 0.0:
		s.scale = Vector2.ONE * extent / maxf(texture.get_width(), texture.get_height())
	parent.add_child(s)
	return s


## 메뉴에 세우는 멈춘 유닛. at은 발 위치이고 box 안에 들어가게 줄인다.
static func unit(parent: Node, at: Vector2, prefix: StringName, box: Vector2) -> Sprite2D:
	var id := Art.rest_frame(prefix)
	var s := picture(parent, at, Art.tex(id))
	s.centered = false
	s.offset = -Art.frame(id).pivot
	var size := s.texture.get_size()
	s.scale = Vector2.ONE * minf(box.x / size.x, box.y / size.y)
	return s


static func gold_counter(parent: Node, at: Vector2, value: int) -> Label:
	panel(parent, at, Vector2(270, 76))
	picture(parent, at - Vector2(98, 0), Art.tex(&"icon-coins")).scale = Vector2.ONE * 0.68
	return label(parent, at + Vector2(108, -1), comma(value), { size = 36, bold = true, align = 1 })


static func star(parent: Node, at: Vector2, zoom: float, lit: bool) -> Sprite2D:
	var s := picture(parent, at, Art.tex(&"icon-star"))
	s.scale = Vector2.ONE * zoom
	if not lit:
		s.material = ShaderMaterial.new()
		s.material.shader = preload("res://shaders/silhouette.gdshader")
	return s


## 잠깐 떴다 사라지는 알림. at은 가운데.
static func toast(parent: Node, at: Vector2, text: String, hold := 1.0) -> void:
	for old in parent.get_children():
		if old.is_in_group(&"toast"):
			old.queue_free() # 잇달아 뜨면 겹치지 않고 바뀐다
	var box := Control.new()
	box.add_to_group(&"toast")
	box.position = at
	box.modulate.a = 0.0
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	var l := label(box, Vector2.ZERO, text, { size = 34 })
	var p := panel(box, Vector2.ZERO, Vector2(l.get_minimum_size().x + 90.0, 84))
	box.move_child(p, 0)
	var t := box.create_tween()
	t.tween_property(box, ^"modulate:a", 1.0, 0.16)
	t.parallel().tween_property(box, ^"position:y", at.y - 20.0, 0.16)
	t.tween_interval(hold)
	t.tween_property(box, ^"modulate:a", 0.0, 0.26)
	t.tween_callback(box.queue_free)


static func comma(n: int) -> String:
	var s := str(n)
	var i := s.length() - 3
	while i > 0:
		s = s.insert(i, ",")
		i -= 3
	return s


## 노치와 둥근 모서리를 피할 좌우 여백.
static func safe_margins(viewport: Viewport) -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	var window := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	var k := viewport.get_visible_rect().size.x / window.x
	return Vector2(maxf(0.0, safe.position.x), maxf(0.0, window.x - safe.end.x)) * k
