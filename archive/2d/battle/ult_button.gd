class_name UltButton
extends Control
## 궁극기 버튼. 게이지가 고리를 채우고, 다 차면 빛살이 돈다.

signal tapped

const SIZE := Vector2(300, 300)
const _RADIUS := 128.0

var usable := false
var charge := 0.0

var _art := Sprite2D.new()
var _art_scale := 1.0
var _name: Label
var _glow: Sprite2D
var _rays: Array[Sprite2D] = []
var _gauge := Control.new()
var _clock := 0.0


func _init() -> void:
	size = SIZE
	pivot_offset = SIZE / 2
	_glow = Kit.picture(self, SIZE / 2, Art.shape(&"glow"), 480.0)
	_glow.modulate = Color("ffb040")
	_glow.material = Art.additive
	for i in 6:
		var r := Kit.picture(self, SIZE / 2, Art.shape(&"streak"))
		r.offset.x = 64
		r.scale = Vector2(1.5, 3.2)
		r.modulate = Color("ffe08a")
		r.material = Art.additive
		_rays.append(r)
	Kit.picture(self, SIZE / 2, Art.shape(&"ult_ring"))
	_art.position = SIZE / 2 - Vector2(0, 14)
	add_child(_art)
	_gauge.mouse_filter = MOUSE_FILTER_IGNORE
	_gauge.size = SIZE
	_gauge.draw.connect(_draw_gauge)
	add_child(_gauge)
	_name = Kit.label(self, SIZE / 2 + Vector2(0, 76), "", { size = 33, bold = true, outline = 14 })


func _gui_input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	var click := event as InputEventMouseButton
	if not (touch and touch.pressed and touch.index > 0) and not (click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	scale = Vector2.ONE * 0.94
	create_tween().tween_property(self, ^"scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if charge < 100.0:
		Sfx.play(&"deny")
	tapped.emit()


func set_hero(hero: HeroData) -> void:
	_art.texture = Art.tex(hero.ult_icon)
	_art_scale = minf(178.0 / _art.texture.get_width(), 158.0 / _art.texture.get_height())
	_name.text = hero.ult_title


func tick(dt: float, pulse: float) -> void:
	_clock += dt
	_glow.visible = usable
	_glow.modulate.a = 0.4 + pulse * 0.45
	for i in _rays.size():
		_rays[i].visible = usable
		_rays[i].rotation = i * PI / 3.0 + _clock * 0.5
		_rays[i].modulate.a = 0.35 + pulse * 0.25
	_art.modulate.a = 1.0 if usable else 0.5
	_art.scale = Vector2.ONE * _art_scale * (1.04 + pulse * 0.07 if usable else 1.0)
	_gauge.queue_redraw()


func _draw_gauge() -> void:
	if charge <= 0.0:
		return
	var full := charge >= 100.0
	var from := -PI / 2
	var to := from + TAU * minf(0.9999, charge / 100.0)
	_gauge.draw_arc(SIZE / 2, _RADIUS, from, to, 72, Color("ffb52e") if full else Color("2f8cf0"), 18.0, true)
	_gauge.draw_arc(SIZE / 2, _RADIUS + 3.0, from, to, 72, Color("fff0b0") if full else Color("9fd8ff"), 6.0, true)
