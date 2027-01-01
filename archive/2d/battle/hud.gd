class_name Hud
extends CanvasLayer
## 전투 화면의 정보와 버튼. 규칙은 읽기만 하고, 누른 것은 신호로 알린다.
## 모서리에 묶어 두어 긴 화면에서도 엄지가 닿는 자리에 있다.

signal hero_picked(hero: Ally)
signal skill_pressed(hero: Ally)
signal ult_pressed
signal pause_pressed
signal speed_pressed
signal start_pressed

const _CARD_STEP := 306.0
const _DANGER := 6

var _battle: Battle
var _root := Control.new()
var _left := Control.new()
var _center := Control.new()
var _right := Control.new()
var _bottom_left := Control.new()
var _bottom_right := Control.new()

var _alarm := TextureRect.new()
var _cards: Array[HeroCard] = []
var _ult := UltButton.new()
var _heart: Sprite2D
var _gate: Label
var _wave: Label
var _wave_bar: Bar
var _gold: Label
var _coin: Sprite2D
var _speed: Label
var _start: TapButton
var _boss := Control.new()
var _boss_bar: Bar
var _boss_stagger: Bar
var _boss_note: Label
var _banner: Control
var _hint: Control

var _shown_gold := 0
var _last_gate := Battle.GATE_MAX
var _heartbeat := 0.0
var _clock := 0.0


func setup(battle: Battle, title: String) -> void:
	_battle = battle
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_alarm.texture = Art.shape(&"vignette")
	_alarm.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_alarm.set_anchors_preset(Control.PRESET_FULL_RECT)
	_alarm.modulate = Color(1.0, 0.125, 0.125, 0.0)
	_alarm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_alarm)
	var base := TextureRect.new()
	base.texture = Art.shape(&"base")
	base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	base.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	base.offset_top = Field.PANEL_Y - Field.HEIGHT - 4.0
	_root.add_child(base) # 패널이 터치를 막아 뒤의 전장을 누르지 않게 한다
	_pin(_left, 0.0, 0.0)
	_pin(_center, 0.5, 0.0)
	_pin(_right, 1.0, 0.0)
	_pin(_bottom_left, 0.0, 1.0)
	_pin(_bottom_right, 1.0, 1.0)
	_build_top(title)
	_build_bottom()
	_build_boss()
	_start = TapButton.new(Vector2(220, 452), Vector2(380, 124), "전투 시작", &"btn-gold", 52)
	_start.pressed.connect(start_pressed.emit)
	_center.add_child(_start)
	get_viewport().size_changed.connect(_fit)
	_fit()


func _pin(node: Control, x: float, y: float) -> void:
	node.anchor_left = x
	node.anchor_right = x
	node.anchor_top = y
	node.anchor_bottom = y
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(node)


func _fit() -> void:
	var margin := Kit.safe_margins(get_viewport())
	var width := get_viewport().get_visible_rect().size.x
	_left.offset_left = margin.x
	_left.offset_right = margin.x
	for c: Control in [_right, _bottom_right]:
		c.offset_left = -margin.y
		c.offset_right = -margin.y
	# 카드 묶음은 왼쪽 끝과 궁극기 사이의 가운데에 둔다
	var spare := maxf(0.0, width - margin.x - margin.y - Field.WIDTH)
	_bottom_left.offset_left = margin.x + spare / 2
	_bottom_left.offset_right = _bottom_left.offset_left


func _build_top(title: String) -> void:
	Kit.panel(_left, Vector2(205, 56), Vector2(370, 86))
	Kit.label(_left, Vector2(205, 54), title, { size = 38, bold = true, outline = 10 })

	Kit.panel(_center, Vector2(0, 62), Vector2(580, 102))
	_heart = Kit.picture(_center, Vector2(-232, 61), Art.shape(&"heart"))
	_gate = Kit.label(_center, Vector2(-192, 59), "", { size = 46, bold = true, outline = 12, align = -1 })
	_wave = Kit.label(_center, Vector2(82, 41), "", { size = 32, bold = true, outline = 10, color = Kit.GOLD })
	_wave_bar = Bar.new(Vector2(82, 80), Vector2(350, 24), Color("4aa8ff"))
	_center.add_child(_wave_bar)

	Kit.panel(_right, Vector2(-494, 56), Vector2(262, 86))
	_coin = Kit.picture(_right, Vector2(-582, 56), Art.tex(&"icon-coins"))
	_coin.scale = Vector2.ONE * 0.7
	_gold = Kit.label(_right, Vector2(-388, 54), "0", { size = 40, bold = true, outline = 12, align = 1 })
	var fast := TapButton.new(Vector2(-230, 62), Vector2(112, 112))
	Kit.picture(fast, Vector2(56, 56), Art.tex(&"btn-forward"))
	_speed = Kit.label(fast, Vector2(86, 86), "x1", { size = 30, bold = true, outline = 12 })
	fast.pressed.connect(speed_pressed.emit)
	_right.add_child(fast)
	var pause := TapButton.new(Vector2(-90, 62), Vector2(112, 112))
	Kit.picture(pause, Vector2(56, 56), Art.tex(&"btn-pause"))
	pause.pressed.connect(pause_pressed.emit)
	_right.add_child(pause)


func _build_bottom() -> void:
	var heroes := _battle.heroes()
	for i in heroes.size():
		var card := HeroCard.new(heroes[i])
		card.position = Vector2(12.0 + i * _CARD_STEP, -187.0)
		card.face_tapped.connect(func() -> void: hero_picked.emit(card.hero))
		card.skill_tapped.connect(func() -> void: skill_pressed.emit(card.hero))
		_bottom_left.add_child(card)
		_cards.append(card)
	_ult.position = Vector2(-168, -142) - UltButton.SIZE / 2
	_ult.tapped.connect(ult_pressed.emit)
	_bottom_right.add_child(_ult)


func _build_boss() -> void:
	_boss.position = Vector2(0, 176)
	_boss.visible = false
	_center.add_child(_boss)
	_boss_bar = Bar.new(Vector2.ZERO, Vector2(780, 36), Color("e02c34"))
	_boss.add_child(_boss_bar)
	_boss_stagger = Bar.new(Vector2(0, 32), Vector2(780, 16), Color("ffd34a"))
	_boss.add_child(_boss_stagger)
	Kit.picture(_boss, Vector2(-420, 0), Art.tex(&"icon-skull")).scale = Vector2.ONE * 0.9
	Kit.label(_boss, Vector2(0, -36), "마왕군 대장군", { size = 32, bold = true, outline = 12 })
	_boss_note = Kit.label(_boss, Vector2(0, 68), "", { size = 30, bold = true, outline = 12, color = Kit.GOLD })


# ------------------------------------------------------------------ 갱신


func tick(dt: float, selected: Ally) -> void:
	_clock += dt
	var b := _battle
	var pulse := 0.5 + sin(_clock * 7.0) * 0.5
	_tick_top(dt)
	for c in _cards:
		c.tick(dt, pulse, b.skill_ready(c.hero))
	_ult.charge = b.ult
	_ult.usable = b.ult_ready(selected)
	_ult.tick(dt, pulse)
	_start.visible = b.phase == Battle.Phase.READY
	_tick_boss()


func _tick_top(dt: float) -> void:
	var b := _battle
	if b.gate < _last_gate:
		_heartbeat = 1.0
	_last_gate = b.gate
	_heartbeat *= exp(-dt * 6.0)
	var danger := b.gate <= _DANGER
	_heart.scale = Vector2.ONE * (0.95 + _heartbeat * 0.45 + (absf(sin(_clock * 5.0)) * 0.12 if danger else 0.0))
	_gate.text = str(b.gate)
	_gate.add_theme_color_override(&"font_color", Kit.RED if danger else Kit.CREAM)
	_alarm.modulate.a *= exp(-dt * 4.4)
	if danger and b.phase == Battle.Phase.FIGHT:
		_alarm.modulate.a = maxf(_alarm.modulate.a, 0.14 + sin(_clock * 5.0) * 0.08)
	_coin.scale = Vector2.ONE * lerpf(_coin.scale.x, 0.7, 1.0 - exp(-dt * 12.0))

	var done := float(maxi(0, b.wave))
	match b.phase:
		Battle.Phase.READY:
			_wave.text = "배치 시간"
		Battle.Phase.REST:
			_wave.text = "다음 웨이브 %d/%d" % [b.wave + 2, b.wave_count()]
			done = b.wave + 1.0
		_:
			_wave.text = "웨이브 %d/%d" % [b.wave + 1, b.wave_count()]
			done += maxf(0.0, 1.0 - float(b.remaining()) / b.stage.waves[b.wave].total())
	_wave_bar.value = done / b.wave_count()


func _tick_boss() -> void:
	var boss: Mob = null
	for m in _battle.mobs:
		if m.is_boss:
			boss = m
	_boss.visible = boss != null
	if boss == null:
		return
	_boss_bar.value = boss.hp_ratio()
	var winding := boss.windup > 0.0
	_boss_stagger.visible = winding
	_boss_stagger.value = 1.0 - boss.taken / boss.need
	_boss_note.text = "성문 강타 %.1f초 - 집중 공격으로 막으세요!" % boss.windup if winding else "분노 상태" if boss.enraged else ""


func select(hero: Ally) -> void:
	for c in _cards:
		c.set_selected(c.hero == hero)
	_ult.set_hero(hero.hero)


func set_speed(times: int) -> void:
	_speed.text = "x%d" % times
	_speed.add_theme_color_override(&"font_color", Kit.GOLD if times > 1 else Kit.CREAM)


func add_gold(amount: int) -> void:
	_shown_gold += amount
	_gold.text = Kit.comma(_shown_gold)
	_coin.scale = Vector2.ONE * 0.95


## 금화가 날아들 자리. 이 레이어의 좌표다.
func coin_target() -> Vector2:
	return _coin.get_global_transform().origin


# ------------------------------------------------------------------ 연출


## 성문이 맞았을 때 화면 가장자리가 붉어진다.
func alarm() -> void:
	_alarm.modulate.a = 0.55


func flash(color: Color) -> void:
	var r := _full_rect(color)
	var t := r.create_tween()
	t.tween_property(r, ^"modulate:a", 0.0, 0.26)
	t.tween_callback(r.queue_free)


func toast(text: String) -> void:
	Kit.toast(_center, Vector2(0, 800), text, 0.8)


func banner(title: String, subtitle := "") -> void:
	if is_instance_valid(_banner):
		_banner.queue_free() # 새 소식이 앞의 것을 밀어낸다
	var box := Control.new()
	box.position = Vector2(0, 330)
	box.scale = Vector2.ONE * 1.5
	box.modulate.a = 0.0
	_center.add_child(box)
	Kit.label(box, Vector2.ZERO, title, { size = 84, bold = true, outline = 24, color = Kit.GOLD })
	Kit.label(box, Vector2(0, 74), subtitle, { size = 40, outline = 14 })
	_banner = box
	var t := box.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(box, ^"modulate:a", 1.0, 0.2)
	t.parallel().tween_property(box, ^"scale", Vector2.ONE, 0.2)
	t.tween_interval(0.8)
	t.tween_property(box, ^"modulate:a", 0.0, 0.25)
	t.tween_callback(box.queue_free)


## 시간이 느려진 동안 궁극기를 쓰는 영웅을 크게 보여 준다.
func cut_in(hero: HeroData) -> void:
	var shade := _full_rect(Color(0.02, 0.03, 0.094, 0.55))
	_root.move_child(shade, 1)
	var fade := shade.create_tween()
	fade.tween_interval(0.43)
	fade.tween_property(shade, ^"modulate:a", 0.0, 0.2)
	fade.tween_callback(shade.queue_free)

	var width := get_viewport().get_visible_rect().size.x + 1300.0
	var box := Control.new()
	box.position = Vector2(-500, 400)
	box.modulate.a = 0.0
	_center.add_child(box)
	for strip: Array in [[-105.0, 210.0, Color(hero.color, 0.88)], [-108.0, 6.0, Color("ffe9b0")], [102.0, 6.0, Color("ffe9b0")]]:
		var r := ColorRect.new()
		r.color = strip[2]
		r.position = Vector2(-width / 2, strip[0])
		r.size = Vector2(width, strip[1])
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(r)
	Kit.picture(box, Vector2(-430, 0), Art.tex("face-%s" % hero.id), 198.0)
	Kit.label(box, Vector2(-290, 0), hero.ult_title, { size = 104, bold = true, outline = 28, align = -1 })
	var t := box.create_tween()
	t.tween_property(box, ^"position:x", 0.0, 0.13).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(box, ^"modulate:a", 1.0, 0.13)
	t.tween_property(box, ^"position:x", 40.0, 0.36)
	t.tween_property(box, ^"position:x", 600.0, 0.13)
	t.parallel().tween_property(box, ^"modulate:a", 0.0, 0.13)
	t.tween_callback(box.queue_free)


func show_placing_hint() -> void:
	_hint = Kit.label(_center, Vector2(220, 350), "영웅을 누른 뒤 원하는 자리를 누르면 위치를 바꿀 수 있어요", { size = 32, outline = 12 })


## 첫 영웅의 스킬 버튼을 가리킨다.
func show_skill_hint() -> void:
	hide_hint()
	var box := Control.new()
	box.position = _bottom_left.get_global_transform().affine_inverse() * _cards[0].skill_center() + Vector2(110, -168)
	_bottom_left.add_child(box)
	Kit.panel(box, Vector2.ZERO, Vector2(470, 84))
	Kit.label(box, Vector2(0, -2), "금색으로 빛나면 스킬 준비 완료!", { size = 32, color = Kit.GOLD })
	var arrow := Polygon2D.new()
	arrow.polygon = [Vector2(-132, 42), Vector2(-88, 42), Vector2(-110, 72)]
	arrow.color = Kit.GOLD
	box.add_child(arrow)
	_hint = box
	var y := box.position.y
	var t := box.create_tween().set_loops(6).set_trans(Tween.TRANS_SINE)
	t.tween_property(box, ^"position:y", y + 12.0, 0.42)
	t.tween_property(box, ^"position:y", y, 0.42)
	t.finished.connect(box.queue_free)


func hide_hint() -> void:
	if is_instance_valid(_hint):
		_hint.queue_free()
	_hint = null


func _full_rect(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(r)
	return r


## 일시정지나 결과처럼 가운데 뜨는 창. 내용은 돌려준 판에 1920x1080 좌표로 올린다.
func open_dialog(dimensions: Vector2) -> Control:
	var shade := _full_rect(Color(0.02, 0.03, 0.094, 0.68))
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	var board := Control.new()
	board.set_anchors_preset(Control.PRESET_CENTER)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(board)
	Kit.panel(board, Vector2.ZERO, dimensions)
	return board
