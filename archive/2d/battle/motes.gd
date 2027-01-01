class_name Motes
extends Node2D
## 바람에 떠다니는 잎, 눈, 불씨. 한 노드가 모두 그린다.
## near면 카메라 가까이를 지나가는 크고 빠른 것들이다.

const _SPACE := Rect2(-40, -40, Field.WIDTH + 80, 940)


class Mote:
	var at := Vector2.ZERO
	var velocity := Vector2.ZERO
	var size := Vector2.ZERO
	var tint := Color.WHITE
	var turn := 0.0
	var spin := 0.0
	var phase := 0.0


var _list: Array[Mote] = []
var _texture: Texture2D
var _glow := false
var _alpha := 0.9
var _clock := 0.0


func _init(mood: StageMood, near: bool) -> void:
	z_index = 2900 if near else 90
	_texture = Art.shape(StringName(mood.weather_shape))
	_glow = mood.weather_glow
	_alpha = 0.75 if near else 0.9
	if _glow:
		material = Art.additive
	var leaf := mood.weather_shape == "leaf"
	for i in mood.weather_count:
		if (i % 5 == 0) != near:
			continue
		var m := Mote.new()
		var diameter := randf_range(mood.weather_size.x, mood.weather_size.y) * (1.7 if near else 1.0)
		m.size = Vector2(diameter * (1.6 if leaf else 1.0), diameter)
		m.at = _SPACE.position + _SPACE.size * Vector2(randf(), randf())
		m.velocity = mood.weather_velocity * (1.6 if near else 1.0) * Vector2(randf_range(0.7, 1.3), randf_range(0.7, 1.3))
		m.tint = mood.weather_tints[i % mood.weather_tints.size()]
		m.spin = randf_range(-2, 2) if leaf else 0.0
		m.phase = randf() * 9.0
		_list.append(m)


func tick(dt: float) -> void:
	_clock += dt
	for m in _list:
		var p := m.at + (m.velocity + Vector2(sin(_clock * 1.1 + m.phase) * 22.0, sin(_clock * 1.7 + m.phase * 2.0) * 12.0)) * dt
		m.at = Vector2(wrapf(p.x, _SPACE.position.x, _SPACE.end.x), wrapf(p.y, _SPACE.position.y, _SPACE.end.y))
		m.turn += m.spin * dt
	queue_redraw()


func _draw() -> void:
	for m in _list:
		draw_set_transform(m.at, m.turn)
		var alpha := 0.45 + 0.4 * sin(_clock * 3.0 + m.phase * 4.0) if _glow else _alpha
		draw_texture_rect(_texture, Rect2(-m.size / 2, m.size), false, Color(m.tint, maxf(0.0, alpha)))
