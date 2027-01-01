class_name BattleWorld
extends Node2D
## 멈춘 배경 그림을 살아 있는 전장으로 만든다. 나무와 깃발이 흔들리고
## 횃불, 구름 그림자, 빛줄기, 날씨가 움직인다.

## 배경 그림은 폭 1936으로 그린다.
const _ART_WIDTH := 1936.0
const _ORIGIN := Vector2((Field.WIDTH - _ART_WIDTH) / 2, Field.BG_Y)

var _torches: Array[Sprite2D] = []
var _clouds: Array[Sprite2D] = []
var _rays: Array[Sprite2D] = []
var _motes: Array[Motes] = []
var _rim: Sprite2D
var _clock := 0.0


func setup(stage: StageData) -> void:
	var mood := stage.mood
	var art := _sprite(stage.background, 0)
	art.centered = false
	art.position = _ORIGIN
	art.scale = Vector2.ONE * _ART_WIDTH / stage.background.get_width()
	var sky := art.duplicate() # 태블릿처럼 위가 남는 화면에서는 하늘을 뒤집어 잇는다
	sky.flip_v = true
	sky.position.y -= stage.background.get_height() * art.scale.y
	add_child(sky)
	var fade := TextureRect.new() # 뒤집힌 성벽은 밤하늘로 덮는다
	fade.texture = _night_fade()
	fade.position = Vector2(-20, Field.BG_Y - 1500.0)
	fade.size = Vector2(Field.WIDTH + 40, 1500)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	for i in mood.trees.size():
		_sway(stage.background, mood.trees[i], mood.tree_sway[i], false)
	for i in mood.cloths.size():
		_sway(stage.background, mood.cloths[i], mood.cloth_sway[i], true)
	if stage.has_ice():
		_ice(stage.ice_from, stage.ice_to)

	for at in mood.torches:
		_torches.append(_light(_ORIGIN + at, 2, mood.torch, Vector2(230, 230)))
		_torches.append(_light(_ORIGIN + at - Vector2(0, 4), 2, Color("fff2b0"), Vector2(40, 56)))
	if mood.cloud_shadows:
		for i in 3:
			var c := _sprite(Art.shape(&"shadow"), 2)
			c.position = Vector2(i * 900 - 200, 560 + i * 110)
			c.scale = Vector2(900 + i * 160, 240) / 128.0
			c.modulate.a = 0.38
			_clouds.append(c)
	if mood.rays.a > 0.0:
		for i in 4:
			var r := _sprite(Art.shape(&"ray"), 2850)
			r.material = Art.additive
			r.modulate = mood.rays
			r.offset.y = 256
			r.position = Vector2(520 + i * 300, -60)
			r.scale = Vector2((190.0 + i * 40) / 128.0, 980.0 / 512.0)
			r.rotation = 0.38
			_rays.append(r)
	for near: bool in [false, true]:
		var m := Motes.new(mood, near)
		add_child(m)
		_motes.append(m)

	# 위쪽 하늘빛을 얇게 입히고 가장자리를 눌러 깊이를 준다
	var haze := ColorRect.new()
	haze.color = mood.haze
	haze.material = Art.additive
	haze.position = Vector2(-20, -2000)
	haze.size = Vector2(Field.WIDTH + 40, 3080)
	haze.z_index = 2860
	haze.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(haze)
	_rim = _sprite(Art.shape(&"vignette"), 2870)
	_rim.modulate = Color(0.024, 0.04, 0.11, 0.36)
	fit(0.0)


## 화면 맨 위가 전장의 어디인지 받아 가장자리 그늘을 화면에 맞춘다.
func fit(top: float) -> void:
	top = minf(top, 0.0) - 125.0
	const BOTTOM := 1085.0
	_rim.position = Vector2(Field.WIDTH / 2, (top + BOTTOM) / 2)
	_rim.scale = Vector2(Field.WIDTH * 1.05 / 480.0, (BOTTOM - top) / 270.0)


static func _night_fade() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = [0.0, 0.82, 1.0]
	g.colors = [Color(0.03, 0.055, 0.15, 1.0), Color(0.03, 0.055, 0.15, 1.0), Color(0.03, 0.055, 0.15, 0.0)]
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_to = Vector2(0, 1)
	t.width = 4
	t.height = 512
	return t


func tick(dt: float) -> void:
	_clock += dt
	for i in _torches.size():
		var seed_t := float(i / 2 * 3)
		var flick := 1.0 + sin(_clock * 13.0 + seed_t) * 0.07 + sin(_clock * 29.0 + seed_t * 3.0) * 0.06
		_torches[i].modulate.a = (0.45 if i % 2 else 0.5) * flick
		if i % 2 == 0:
			_torches[i].scale = Vector2.ONE * 230.0 / 128.0 * flick
	for c in _clouds:
		c.position.x = wrapf(c.position.x + dt * 26.0, -560.0, Field.WIDTH + 560.0)
	for i in _rays.size():
		_rays[i].modulate.a = 0.05 + 0.045 * sin(_clock * 0.45 + i * 1.7)
	for m in _motes:
		m.tick(dt)


func _sprite(texture: Texture2D, z: int) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = texture
	s.z_index = z
	add_child(s)
	return s


func _light(at: Vector2, z: int, tint: Color, dimensions: Vector2) -> Sprite2D:
	var s := _sprite(Art.shape(&"glow"), z)
	s.position = at
	s.modulate = tint
	s.material = Art.additive
	s.scale = dimensions / 128.0
	return s


func _sway(texture: Texture2D, area: Rect2, amp: float, cloth: bool) -> void:
	var patch := SwayPatch.new(texture, _ART_WIDTH, area, amp, cloth)
	patch.position = _ORIGIN
	patch.z_index = 1
	add_child(patch)


func _ice(from: float, to: float) -> void:
	for lane in 3:
		var s := _sprite(Art.shape(&"bubble"), 2)
		s.position = Vector2((from + to) / 2, Field.LANE_Y[lane] + 6.0)
		s.scale = Vector2(to - from, 74.0 * Field.LANE_SCALE[lane]) / 200.0
		s.modulate = Color(0.5, 0.816, 1.0, 0.9)
		var t := s.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		t.tween_property(s, ^"modulate:a", 0.55, 1.5)
		t.tween_property(s, ^"modulate:a", 0.9, 1.5)
