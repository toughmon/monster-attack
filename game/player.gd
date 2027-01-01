class_name Player
extends Actor
## 플레이어가 조종하는 영웅. 움직임과 회피, 체력을 맡고 공격은 HeroKit에 넘긴다.

const _GRAVITY := 22.0
const _JUMP := 8.4
const _DODGE_TIME := 0.36
const _DODGE_SPEED := 15.0
const _DODGE_REFILL := 1.9
## 땅에 따라 다른 발소리. 없으면 흙과 풀을 밟는 소리.
const _STEPS: Dictionary[StringName, StringName] = { &"snow": &"step_snow", &"lava": &"step_stone" }
const _RESPAWN := 6.0
## 안 맞고 이만큼 지나면 체력이 차오른다.
const _REST := 5.0

var hero: HeroData
var kit: HeroKit
## 보는 방향(라디안).
var yaw := 0.0
var pitch := -0.08
var aiming := false
var respawn := 0.0
var dodges := 2
var skill_t := 0.0
var ult := 0.0
## 죽인 수가 이어지는 동안.
var streak := 0
var streak_t := 0.0

var _fall := 0.0
var _coyote := 0.0
var _jumps := 0
var _dodge_t := 0.0
var _dodge_dir := Vector3.ZERO
var _refill := 0.0
var _rest := 0.0
var _guard := 0.0
var _shove := Vector3.ZERO
var _step := 0.0
var _jump_buffer := 0.0
var _safe := 0.0


func setup(data: HeroData, level: int) -> void:
	hero = data
	max_hp = data.hp * HeroData.level_scale(level)
	hp = max_hp
	tall = data.height
	radius = 0.38
	rig = Rig.new(data.id, data.height)
	add_child(rig)
	kit = HeroKit.new(self, data, level)


func max_dodges() -> int:
	return 2


func evading() -> bool:
	return _dodge_t > 0.06 or _safe > 0.0


func look_dir() -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


func tick(dt: float) -> void:
	skill_t = maxf(0.0, skill_t - dt)
	streak_t -= dt
	_safe -= dt
	if streak_t <= 0.0:
		streak = 0
	_look()
	if dead:
		respawn -= dt
		rig.tick(dt)
		if respawn <= 0.0:
			_revive()
		return
	_rest += dt
	if _rest > _REST:
		hp = minf(max_hp, hp + max_hp * 0.06 * dt)
	_refill += dt * (1.0 + 0.3 * arena.boons.count(&"wind"))
	if dodges < max_dodges() and _refill > _DODGE_REFILL:
		dodges += 1
		_refill = 0.0
	_move(dt)
	kit.tick(dt)
	_pose(dt)


func _look() -> void:
	var v := Controls.take_look()
	var s := 0.0024 * Save.sensitivity * (0.62 if aiming else 1.0)
	yaw = wrapf(yaw - v.x * s, -PI, PI)
	pitch = clampf(pitch - v.y * s, -1.1, 1.0)
	aiming = Controls.down(&"aim") and not dead


func _move(dt: float) -> void:
	var m := Controls.move()
	var wish := Vector3(m.x, 0, m.y).rotated(Vector3.UP, yaw)
	var speed := hero.speed * arena.boons.speed() * (0.6 if aiming else 1.0) * kit.move_scale()
	if Controls.hit(&"dodge") and dodges > 0 and _dodge_t <= 0.0:
		dodges -= 1
		_refill = 0.0
		_dodge_t = _DODGE_TIME
		_dodge_dir = wish.normalized() if wish.length() > 0.1 else Vector3(-sin(yaw), 0, -cos(yaw))
		kit.cancel()
		Sfx.play(&"dodge")
		arena.fx.puff(position + Vector3(0, 0.2, 0), 0.5, Color(arena.fx.dust, 0.85), 5, 1.6, 0.5)
	if _dodge_t > 0.0:
		_dodge_t -= dt
		var k := clampf(_dodge_t / _DODGE_TIME, 0.0, 1.0)
		velocity = Vector3(_dodge_dir.x, 0, _dodge_dir.z) * _DODGE_SPEED * (0.35 + 0.9 * k)
		if fmod(_dodge_t, 0.04) < dt:
			arena.fx.bit(Fx.Cell.GLOW, chest(), 1.0, 0.2, Color(hero.color, 0.35), { glow = 1.0 })
	else:
		velocity = velocity.lerp(wish * speed, minf(1.0, dt * (14.0 if grounded else 5.0)))
	_shove = _shove.lerp(Vector3.ZERO, minf(1.0, dt * 7.0))

	_jump_buffer = 0.12 if Controls.hit(&"jump") else _jump_buffer - dt
	_coyote = 0.1 if grounded else _coyote - dt
	if grounded:
		_jumps = 0
	if _jump_buffer > 0.0 and (_coyote > 0.0 or _jumps < 2):
		_jumps = 1 if _coyote > 0.0 else 2
		_jump_buffer = 0.0
		_coyote = 0.0
		_fall = _JUMP * (1.0 if _jumps == 1 else 0.9)
		grounded = false
		Sfx.play(&"jump")
		arena.fx.puff(position, 0.4, Color(arena.fx.dust, 0.7), 3, 1.2, 0.2)
	_fall -= _GRAVITY * dt
	position += (velocity + _shove) * dt
	position = arena.terrain.clamp_inside(position, radius)
	position = arena.push_out(position, radius)
	var floor_y := arena.terrain.height(position.x, position.z)
	position.y += _fall * dt
	if position.y <= floor_y or (grounded and _fall < 0.0 and position.y < floor_y + 0.35):
		if not grounded and _fall < -6.0:
			rig.play(&"land")
			arena.fx.puff(position, 0.45, Color(arena.fx.dust, 0.8), 4, 1.5, 0.2)
			_step_sound()
		position.y = floor_y
		_fall = 0.0
		grounded = true
	else:
		grounded = false
	if grounded and _dodge_t <= 0.0:
		_step += velocity.length() * dt
		if _step > 1.5:
			_step = 0.0
			arena.fx.step_dust(position)
			_step_sound()


func _step_sound() -> void:
	Sfx.play(_STEPS.get(arena.stage.id, &"step"))


func _pose(dt: float) -> void:
	var busy := kit.fighting()
	_guard = move_toward(_guard, 1.0 if busy or aiming else 0.0, dt * (9.0 if busy or aiming else 2.5))
	# 싸울 때는 조준하는 쪽을, 아닐 때는 가는 쪽을 본다
	if busy or aiming:
		rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, dt * 22.0))
	elif velocity.length() > 0.8:
		turn_to(velocity, 12.0, dt)
	rig.guard = _guard
	rig.aim_pitch = pitch * _guard
	rig.airborne = not grounded
	rig.velocity = global_basis.inverse() * velocity
	rig.tick(dt)
	if _dodge_t > 0.0: # 앞으로 한 바퀴 구른다
		var k := 1.0 - _dodge_t / _DODGE_TIME
		var axis := Vector3.UP.cross(_dodge_dir).normalized()
		var turn := Basis(axis, k * TAU)
		rig.global_transform = Transform3D(turn * Basis(Vector3.UP, atan2(-_dodge_dir.x, -_dodge_dir.z)), position + Vector3(0, tall * 0.42, 0) - turn * Vector3(0, tall * 0.42, 0))
	else:
		rig.transform = Transform3D.IDENTITY


## knock은 밀리는 힘, lift는 띄우는 힘.
func hurt(amount: float, dir: Vector3, knock := 3.0, lift := 0.0) -> void:
	if dead or evading():
		if not dead:
			arena.on_dodged()
		return
	hp -= amount
	_rest = 0.0
	_shove += Vector3(dir.x, 0, dir.z).normalized() * knock
	if lift > 0.0 and grounded:
		_fall = lift
		grounded = false
	rig.flinch(dir, 0.8)
	arena.on_player_hurt(amount, dir)
	if hp <= 0.0:
		_die()


func push(force: Vector3) -> void:
	_shove += force


func heal(amount: float) -> void:
	if not dead:
		hp = minf(max_hp, hp + amount)


func charge(amount: float) -> void:
	if not dead:
		ult = minf(100.0, ult + amount * (1.0 + 0.35 * arena.boons.count(&"rapture")))


func _die() -> void:
	dead = true
	hp = 0.0
	respawn = _RESPAWN
	kit.cancel()
	aiming = false
	rig.visible = false
	arena.fx.vanish(chest(), 1.6, hero.color)
	Sfx.play(&"down")


func _revive() -> void:
	dead = false
	hp = max_hp
	position = arena.start_point()
	velocity = Vector3.ZERO
	_shove = Vector3.ZERO
	_fall = 0.0
	dodges = max_dodges()
	_safe = 2.0
	rig.visible = true
	arena.fx.heal(position)
	Sfx.play(&"heal")
