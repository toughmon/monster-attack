class_name UnitView
extends Node2D
## 전투의 유닛 하나를 화면에 세운다. 규칙(Ally, Mob)은 읽기만 한다.
## 예비 동작, 타격, 되돌아오기로 이어지는 공격의 박자를 여기서 잡는다.

## 발이 땅을 디뎠다.
signal stepped(at: Vector2, weight: float)
## 예비 동작이 끝나고 무기가 나가는 순간.
signal struck(view: UnitView, pose: StringName)

const _HERO_HEIGHT := 186.0
const _BEAR_HEIGHT := 150.0
const _FLY_HEIGHT := 96.0

## 공격마다 [당기기, 치기, 되돌아오기] 시간(초).
const _MELEE: Array[float] = [0.1, 0.2, 0.13]
const _HEAVY: Array[float] = [0.17, 0.26, 0.18]
const _RANGED: Array[float] = [0.05, 0.22, 0.14]
const _SKILL: Array[float] = [0.08, 0.46, 0.16]

const _HIT_FLASH := Color(0.25, 0.22, 0.165)
const _GREEN := Color("67d84a")
const _ORANGE := Color("f0a030")

var unit: Body
## 유닛이 아군이면 ally, 몬스터면 mob만 값이 있다.
var ally: Ally
var mob: Mob
## 발에서 몸 가운데까지의 높이. 효과를 겨눌 때 쓴다.
var mid := 80.0
var depth_scale := 1.0
var body_size := Vector2(100, 100)
## 스테이지의 빛. 몸 색에 곱한다.
var light := Color.WHITE
## 죽어서 몸만 남긴 뒤에는 true.
var gone := false

var _puppet: Puppet
var _bubble: Sprite2D
var _aura: Sprite2D
var _bar: Bar
var _prefix := ""
var _base: StringName
var _unit_scale := 1.0
var _melee := true

var _action := &""
var _action_t := 0.0
var _times := _MELEE
var _hurt_t := 0.0
var _hurt_cd := 0.0
var _flash_t := 0.0
## 맞고 밀려난 정도. 금방 줄어든다.
var _recoil := 0.0
var _settle := 0.0
var _clock := randf() * 10.0
var _age := 0.0
var _stride := randf() * 6.0
var _walk := 0.0
var _speed := 0.0
var _last_x := INF
var _fall := 0.0
var _move_from := Vector2.ZERO
## 암살자의 순간이동. 남은 시간 동안 이 자리에 그린다.
var _blink_at := Vector2.ZERO
var _blink_t := 0.0
var _motion := Puppet.Motion.new()


func _init(body: Body, stage_light: Color) -> void:
	unit = body
	light = stage_light
	ally = body as Ally
	mob = body as Mob
	var height := _BEAR_HEIGHT
	_prefix = "hero-druid-bear"
	if mob:
		_prefix = "monster-%s" % mob.data.id
		height = mob.data.height
		_melee = not mob.data.sniper and not mob.data.breath
	elif ally.hero:
		_prefix = "hero-%s" % ally.hero.id
		height = _HERO_HEIGHT
		_melee = ally.hero.reach < 300.0
	_base = Art.rest_frame(_prefix)
	_puppet = Puppet.new(_base)
	_unit_scale = height / _puppet.size.y
	_motion.dir = -1.0 if mob else 1.0
	_puppet.shadow.z_as_relative = false
	_puppet.shadow.z_index = 3

	if mob and mob.is_boss:
		_aura = Sprite2D.new()
		_aura.texture = Art.shape(&"glow")
		_aura.modulate = Color("ff2a14")
		_aura.material = Art.additive
		add_child(_aura)
	add_child(_puppet)
	_bubble = Sprite2D.new()
	_bubble.texture = Art.shape(&"bubble")
	_bubble.modulate = Color("9fd8ff")
	_bubble.visible = false
	add_child(_bubble)
	var w := clampf(50.0 + mob.data.hp / 14.0, 60.0, 130.0) if mob else 92.0
	_bar = Bar.new(Vector2.ZERO, Vector2(w, 11), Color("f0503c") if mob else _GREEN)
	_bar.z_as_relative = false
	_bar.visible = false
	add_child(_bar)
	tick(0.0)


func pose(id: StringName) -> void:
	_action = id
	_action_t = 0.0
	if id == &"skill":
		_times = _SKILL
	elif not _melee:
		_times = _RANGED
	else:
		_times = _HEAVY if mob and mob.data.hp > 600.0 else _MELEE


func hit(strong: bool) -> void:
	_flash_t = 0.07
	_recoil = maxf(_recoil, 1.0 if strong else 0.45)
	if strong and _hurt_cd <= 0.0 and not _action:
		_hurt_t = 0.22
		_hurt_cd = 0.8


## 규칙이 자리를 옮기기 직전에 불러서 출발점을 기억한다.
func start_walk() -> void:
	_move_from = position


func blink(at: Vector2) -> void:
	_blink_at = at
	_blink_t = 0.5
	pose(&"skill")
	_action_t = _SKILL[0] # 찌르는 도중에 나타난다


func _has(pose_id: String) -> bool:
	return Art.has(StringName("%s-%s" % [_prefix, pose_id]))


func tick(dt: float, crowded := false) -> void:
	var dir := _motion.dir
	var held := mob != null and (mob.rooted > 0.0 or mob.stun > 0.0)
	var down := ally != null and ally.dead
	_clock += 0.0 if held or down else dt * (0.6 if mob and mob.slow_t > 0.0 else 1.0)
	_age += dt
	_hurt_cd -= dt
	_hurt_t -= dt
	_flash_t -= dt
	_recoil *= exp(-dt * 9.0)
	_settle *= exp(-dt * 11.0)

	var hop := 0.0
	var dash := 0.0
	var at := Vector2(unit.x, Field.LANE_Y[unit.lane])
	depth_scale = Field.LANE_SCALE[unit.lane]
	if mob:
		if mob.shift_t > 0.0:
			var k := Ease.sine_in_out(mob.shift_progress())
			at.y = lerpf(Field.LANE_Y[mob.from_lane], at.y, k)
			depth_scale = lerpf(Field.LANE_SCALE[mob.from_lane], depth_scale, k)
		if not mob.is_boss:
			at.y += (unit.id * 7) % 17 - 8 # 무리가 한 줄로 겹치지 않게
	elif ally.moving > 0.0:
		var k := Ease.sine_in_out(1.0 - ally.moving / Battle.MOVE_TIME)
		at = _move_from.lerp(at, k)
		hop = sin(k * PI) * 46.0
		dash = sin(k * PI) * signf(unit.x - _move_from.x)
		if ally.moving - dt <= 0.0:
			_settle = 1.0
	_blink_t -= dt
	if _blink_t > 0.0:
		at = _blink_at

	# 움직인 거리가 다리를 굴린다. 발이 땅에서 미끄러지지 않는다
	var s := _unit_scale * depth_scale
	var moved := 0.0 if _last_x == INF else at.x - _last_x
	_last_x = at.x
	position = at
	var raw := moved / dt / s if dt > 0.0 else 0.0
	_speed += (clampf(raw, -900.0, 900.0) - _speed) * minf(1.0, dt * 12.0)
	var fly := mob != null and mob.data.fly
	var slime := mob != null and mob.data.id == &"slime"
	var walking := mob != null and not held and not fly and absf(raw) > 4.0
	_walk += ((1.0 if walking else 0.0) - _walk) * minf(1.0, dt * 10.0)
	if walking:
		var before := floori(_stride / PI)
		_stride += absf(moved) / s / (_puppet.size.y * (0.5 if slime else 0.32)) * TAU
		if floori(_stride / PI) != before and (not slime or before % 2 == 0):
			stepped.emit(at + Vector2((24.0 if before % 2 else -20.0) * depth_scale, 0.0), mob.data.height / 190.0)

	var frame := _base
	var swing := 0.0
	var lean := dash * 0.16 - _recoil * 0.13
	var offset := Vector2(-dir * _recoil * 9.0, -hop)
	var squash := Vector2(1.0 + _settle * 0.09, 1.0 - _settle * 0.1)
	if _action:
		var primed := _action_t < _times[0]
		_action_t += dt
		if primed and _action_t >= _times[0]:
			struck.emit(self, _action)
		var own := String(_action) if _has(_action) else "attack" if _has("attack") else ""
		if _action_t < _times[0]:
			swing = -Ease.quad_out(_action_t / _times[0])
			lean += 0.07 * swing
			offset.x += dir * swing * (12.0 if _melee else 4.0) * depth_scale
		elif _action_t < _times[0] + _times[1]:
			var k := (_action_t - _times[0]) / _times[1]
			var snap := exp(-k * 5.0) * cos(k * 9.0) # 지나쳤다가 자리를 잡는다
			if own:
				frame = StringName("%s-%s" % [_prefix, own])
			else:
				swing = Ease.quart_out(k)
			# 친 자세로 굳어 있지 않고 계속 무게를 싣는다
			lean += (0.03 + k * 0.07 + snap * 0.16 if _melee else -0.05 * (1.0 - k) - snap * 0.12) * (1.0 if own else 1.5)
			squash *= Vector2(1.0 + snap * (0.09 if _melee else -0.04), (1.0 - k * 0.03) * (1.0 - snap * (0.05 if _melee else -0.02)))
			if _melee:
				offset.x += dir * 34.0 * Ease.quad_out(minf(1.0, k * 4.0)) * (1.0 - k * 0.35) * depth_scale
			else:
				offset.x -= dir * 12.0 * exp(-k * 4.0) * depth_scale
		elif _action_t < _times[0] + _times[1] + _times[2]:
			var k := (_action_t - _times[0] - _times[1]) / _times[2]
			swing = -0.35 * (1.0 - k) if own else 1.0 - k
			offset.x += dir * (22.0 if _melee else 0.0) * (1.0 - Ease.sine_in_out(k)) * depth_scale
		else:
			_action = &""
			_settle = maxf(_settle, 0.35)
	elif _hurt_t > 0.0 and _has("hurt"):
		frame = StringName(_prefix + "-hurt")

	if fly:
		offset.y -= _FLY_HEIGHT * depth_scale
		lean += _walk * 0.03
	elif slime:
		# 웅크렸다가 늘어나며 뛰고 철퍼덕 내려앉는다
		var k := fposmod(_stride, TAU) / TAU
		var air := sin(minf(1.0, k / 0.62) * PI) * _walk
		var splat := sin((k - 0.62) / 0.38 * PI) * _walk if k > 0.62 else 0.0
		offset.y -= air * 30.0 * depth_scale
		var wobble := sin(_clock * 5.0) * 0.03
		squash *= Vector2(1.0 - air * 0.13 + splat * 0.17 + wobble, 1.0 + air * 0.16 - splat * 0.2 - wobble)
		lean += cos(k * TAU) * 0.05 * _walk
	var winding := mob != null and mob.windup > 0.0
	if winding:
		swing = -1.0
		offset.y -= 8.0
		squash *= 1.05

	_fall = clampf(_fall + (dt if down else -dt) * 3.2, 0.0, 1.0)
	var fall := Ease.bounce_out(_fall) if down else Ease.quad_in(_fall)
	if fall > 0.0 and _has("hurt"):
		frame = StringName(_prefix + "-hurt")

	_motion.dt = dt
	_motion.clock = _clock
	_motion.stride = _stride
	_motion.walk = _walk
	_motion.fly = fly
	_motion.speed = _speed
	_motion.swing = swing
	_motion.lean = lean
	_motion.squash = squash
	_motion.shake = 0.7 if winding else 0.25 if held else 0.0
	_motion.energy = 0.0 if down else 0.15 if held else 1.0
	_puppet.half_rate = crowded
	_puppet.set_frame(frame)
	_puppet.move(_motion)

	var grow := Ease.cubic_out(minf(1.0, _age / 0.45)) if mob else 1.0
	var body := _puppet.body
	z_index = 100 + int(at.y)
	body.position = offset + Vector2(-fall * 34.0 * dir, -fall * 10.0)
	body.scale = Vector2.ONE * s * (0.6 + 0.4 * grow)
	body.rotation = -dir * fall * 1.35
	body.modulate.a = 0.8 if down else grow
	var shadow := _puppet.shadow
	shadow.position = Vector2(offset.x * 0.8 + (30.0 if fly else 0.0), 3.0)
	shadow.scale = Vector2(s, s * (0.75 if fly else 1.0))
	shadow.modulate.a = (0.2 if fly else 0.34) * grow * (1.0 - fall * 0.7)
	body_size = _puppet.size * s
	mid = body_size.y * 0.48 - offset.y

	_tint(down, winding)
	_show_condition(offset.y, down)


func _tint(down: bool, winding: bool) -> void:
	var tint := light
	if down:
		tint *= Color("7c84a0")
	elif mob and mob.rooted > 0.0:
		tint *= Color("a8d890")
	elif mob and mob.slow_t > 0.0:
		tint *= Color("a9ccff")
	elif mob and (mob.enraged or winding):
		tint *= Color("ffb0a0")
	_puppet.set_tint(tint, _HIT_FLASH if _flash_t > 0.0 else Color.BLACK)


func _show_condition(height_offset: float, down: bool) -> void:
	_bubble.visible = unit.shield > 0.0 and not down
	if _bubble.visible:
		_bubble.position.y = -mid
		_bubble.scale = Vector2.ONE * body_size.y * 1.2 / _bubble.texture.get_width()
		_bubble.modulate.a = 0.65 + sin(_clock * 4.0) * 0.12
	if _aura:
		var beat := sin(_clock * (9.0 if mob.enraged else 2.5))
		_aura.position.y = -mid
		_aura.scale = Vector2(560.0 + beat * 40.0, 660.0) / 128.0 if mob.enraged else Vector2(460, 560) / 128.0
		_aura.modulate.a = 0.8 if mob.enraged else 0.4 + beat * 0.06
		return # 보스 체력은 화면 위에 크게 보인다
	_bar.visible = not down and unit.hp < unit.max_hp
	if _bar.visible:
		_bar.position = Vector2(-_bar.size.x / 2, height_offset - body_size.y - 18.0)
		_bar.z_index = 3000 + int(position.y)
		_bar.value = unit.hp_ratio()
		if ally:
			_bar.color = _ORANGE if unit.hp_ratio() < 0.35 else _GREEN


## 쓰러지는 연출에 쓸 몸만 떼어 주고 나머지는 지운다.
func release(new_parent: Node2D) -> MeshInstance2D:
	gone = true
	var body := _puppet.body
	body.reparent(new_parent)
	body.z_index = z_index
	queue_free()
	return body
