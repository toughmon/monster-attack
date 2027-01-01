class_name Monster
extends Actor
## 포털에서 나와 길을 따라 성문으로 가는 몬스터. 가까이 온 플레이어에게는 달려든다.
## 공격은 모두 예비 동작이 있고, 그동안 피할 수 있다.

enum Phase { EMERGE, MARCH, WINDUP, ACT, RECOVER, STUN }

## 몸짓의 타격 시점. Moves의 몬스터 동작은 모두 이 시각에 맞는다.
const _BEAT := 0.47
const _ANIM: Dictionary[int, StringName] = {
	MonsterData.Move.MELEE: &"swipe", MonsterData.Move.LEAP: &"pounce", MonsterData.Move.SLAM: &"smash", MonsterData.Move.BOLT: &"hex",
	MonsterData.Move.SPIT: &"spit", MonsterData.Move.DIVE: &"claw", MonsterData.Move.CHARGE: &"lunge", MonsterData.Move.BOSS: &"smash",
}
const _GATE_RANGE := 2.6

var data: MonsterData
var phase := Phase.EMERGE
var damage := 1.0
## 이 레인의 길과 지금 향하는 점.
var path: PackedVector2Array
var path_index := 1
var burn := 0.0
var slow_t := 0.0
var boss := false
## 머리 위에 체력 막대를 보여 줄 남은 시간.
var marked := 0.0

var _t := 0.0
var _cooldown := 0.0
var _burn_tick := 0.0
var _stun := 0.0
var _shove := Vector3.ZERO
var _fall := 0.0
var _lane_offset := 0.0
var _target := Vector3.ZERO
var _chasing := false
var _act_dir := Vector3.FORWARD
var _act_hit := false
var _summon_t := 5.0
var _death_t := 0.0
var _spin := 0.0
var _hover := 0.0
var _step := 0.0
var _warning: Node3D


func setup(d: MonsterData, line: PackedVector2Array, hp_scale: float, damage_scale: float) -> void:
	data = d
	path = line
	max_hp = d.hp * hp_scale
	hp = max_hp
	damage = d.damage * damage_scale
	radius = d.radius
	tall = d.height
	boss = d.move == MonsterData.Move.BOSS
	_hover = d.hover
	_lane_offset = randf_range(-1.5, 1.5) if not boss else 0.0
	_cooldown = randf_range(0.4, 1.2)
	_summon_t = d.summon_every * 0.5
	rig = Rig.new(&"slime" if d.id == &"slimelet" else d.id, d.height)
	rig.flying = d.hover > 1.0
	rig.flash_gain = 0.35 if boss else 0.65 if d.elite else 1.0
	add_child(rig)


func tick(dt: float) -> void:
	if dead:
		_tick_death(dt)
		return
	_t += dt
	_cooldown -= dt
	slow_t -= dt
	marked -= dt
	_tick_burn(dt)
	if dead:
		return
	var pace := 0.55 if slow_t > 0.0 else 1.0
	match phase:
		Phase.EMERGE:
			_emerge(dt)
		Phase.STUN:
			velocity = velocity.lerp(Vector3.ZERO, minf(1.0, dt * 8.0))
			_stun -= dt
			if _stun <= 0.0 and grounded:
				_enter(Phase.MARCH)
		Phase.MARCH:
			_march(dt, pace)
		Phase.WINDUP:
			_windup(dt)
		Phase.ACT:
			_act(dt)
		Phase.RECOVER:
			velocity = velocity.lerp(Vector3.ZERO, minf(1.0, dt * 8.0))
			if _t > 0.45:
				_enter(Phase.MARCH)
	_settle(dt)
	_pose(dt, pace)


func _enter(p: Phase) -> void:
	phase = p
	_t = 0.0


func _emerge(dt: float) -> void:
	# 포털에서 밀려 나온다
	var out := Vector3(path[1].x - path[0].x, 0, path[1].y - path[0].y).normalized()
	velocity = out * (3.2 + data.speed * 0.4)
	turn_to(out, 20.0, dt)
	if _t > 0.7:
		_enter(Phase.MARCH)


func _march(dt: float, pace: float) -> void:
	var player := arena.player
	var gap := flat_to(player.position)
	var near := gap.length()
	_chasing = not player.dead and data.aggro > 0.0 and near < data.aggro * (1.35 if _chasing else 1.0)
	_summon(dt)
	if _chasing:
		var reach := _attack_range()
		if _cooldown <= 0.0 and near < reach and _sees(player):
			_begin_attack(player.position)
			return
		var keep := reach * (0.75 if data.move in [MonsterData.Move.BOLT, MonsterData.Move.SPIT] else 0.35)
		_walk(gap.normalized() if near > keep else Vector3.ZERO, dt, pace, gap)
		return
	var gate := arena.gate_point()
	var to_gate := flat_to(gate)
	if to_gate.length() < _GATE_RANGE + radius or position.z > gate.z - 1.0:
		velocity = velocity.lerp(Vector3.ZERO, minf(1.0, dt * 8.0))
		turn_to(to_gate, 6.0, dt)
		if _cooldown <= 0.0:
			_strike_gate()
		return
	_walk(_path_dir(), dt, pace, Vector3.ZERO)


func _walk(dir: Vector3, dt: float, pace: float, look: Vector3) -> void:
	dir += arena.crowd_push(self) * 0.9
	var want := dir.limit_length(1.0) * data.speed * pace
	velocity = velocity.lerp(want, minf(1.0, dt * 7.0))
	turn_to(look if look != Vector3.ZERO else velocity, 7.0, dt)


func _path_dir() -> Vector3:
	var here := Vector2(position.x, position.z)
	while path_index < path.size() - 1 and (here.distance_to(path[path_index]) < 2.6 or _passed(here)):
		path_index += 1
	var a := path[path_index - 1]
	var b := path[path_index]
	var side := (b - a).normalized().orthogonal() * _lane_offset
	var to := b + side * (0.3 if path_index == path.size() - 1 else 1.0) - here
	return Vector3(to.x, 0, to.y).normalized()


func _passed(here: Vector2) -> bool:
	var a := path[path_index - 1]
	var b := path[path_index]
	return (here - b).dot(b - a) > 0.0


## 성문까지 남은 길이. 탑이 누구를 먼저 쏠지 정한다.
func distance_left() -> float:
	var here := Vector2(position.x, position.z)
	var d := here.distance_to(path[path_index])
	for i in range(path_index, path.size() - 1):
		d += path[i].distance_to(path[i + 1])
	return d


func _sees(p: Player) -> bool:
	return absf(p.position.y - position.y) < 9.0


func _attack_range() -> float:
	match data.move:
		MonsterData.Move.SLAM:
			return data.reach * 0.95
		MonsterData.Move.MELEE:
			return data.reach + arena.player.radius
	return data.reach


# ------------------------------------------------------------------ 공격


func _begin_attack(at: Vector3) -> void:
	_target = at
	_act_dir = flat_to(at).normalized()
	_act_hit = false
	_enter(Phase.WINDUP)
	var anim := &"bite" if data.id == &"mimic" else _ANIM[data.move]
	rig.play(anim, Moves.TABLE[anim][-1][0] * data.windup / _BEAT)
	match data.move:
		MonsterData.Move.SLAM:
			_target = position + _act_dir * minf(flat_to(at).length(), data.reach * 0.6)
			_warning = arena.fx.warn_circle(_target, data.reach * 0.85, data.windup)
		MonsterData.Move.CHARGE:
			_warning = arena.fx.warn_line(position, _act_dir, data.reach + 2.0, radius * 2.6, data.windup)
		MonsterData.Move.LEAP:
			_warning = arena.fx.warn_circle(at, 1.0, data.windup + 0.35, Color(1.0, 0.5, 0.1, 0.5))


func _windup(dt: float) -> void:
	velocity = velocity.lerp(Vector3.ZERO, 0.25)
	if data.move not in [MonsterData.Move.SLAM, MonsterData.Move.CHARGE]:
		_act_dir = flat_to(arena.player.position).normalized()
	turn_to(_act_dir, 8.0, dt)
	if _t >= data.windup:
		_cooldown = data.interval * randf_range(0.85, 1.2)
		_enter(Phase.ACT)
		_release()


## 예비 동작이 끝나고 공격이 나가는 순간.
func _release() -> void:
	var player := arena.player
	var fx := arena.fx
	match data.move:
		MonsterData.Move.MELEE:
			var gap := flat_to(player.position)
			fx.slash(chest() + _act_dir * 0.4, global_basis, data.reach * 1.1, Color(1.0, 0.85, 0.7, 0.9), randf_range(-0.6, 0.6), 0.16)
			if gap.length() < data.reach + player.radius + 0.5 and gap.normalized().dot(_act_dir) > 0.35:
				player.hurt(damage, _act_dir, 4.0)
			_enter(Phase.RECOVER)
		MonsterData.Move.SLAM:
			fx.ring(_target, data.reach * 1.2, Color(1.0, 0.7, 0.4, 0.9), 0.35)
			fx.puff(_target + Vector3(0, 0.2, 0), 1.0, Color(fx.dust, 0.9), 12, 4.0, 1.0)
			fx.debris(_target, 9, Color("8a7a6a"), 6.0)
			fx.scorch(_target, data.reach * 0.7)
			arena.shake(0.5 if not boss else 0.8, _target)
			Sfx.play(&"boom", position)
			if flat_to_point(_target, player.position) < data.reach * 0.85 + player.radius * 0.5 and player.position.y < position.y + 1.3:
				player.hurt(damage, (player.position - _target).normalized(), 9.0, 5.0)
			_enter(Phase.RECOVER)
		MonsterData.Move.BOLT:
			_fire(0.0, 15.0, 0.24)
			_enter(Phase.RECOVER)
		MonsterData.Move.SPIT:
			for a: float in [-0.2, 0.0, 0.2]:
				_fire(a, 13.0, 0.3)
			_enter(Phase.RECOVER)
		MonsterData.Move.LEAP:
			var to := flat_to(player.position)
			var far := minf(to.length() + 0.4, data.reach * 1.5)
			velocity = to.normalized() * far / 0.48 + Vector3(0, 5.2, 0)
			grounded = false
		MonsterData.Move.DIVE:
			_target = player.position + player.velocity * 0.25 + Vector3(0, 0.9, 0)
			_act_dir = (_target - position).normalized()
			velocity = _act_dir * 15.0
			Sfx.play(&"skill", position)
		MonsterData.Move.CHARGE:
			velocity = _act_dir * 21.0
			Sfx.play(&"skill", position)


func _fire(turn: float, pace: float, size: float) -> void:
	var from := rig.point("weapon_tip") if rig.has_bone("weapon_tip") else chest() + _act_dir * (radius + 0.3)
	if data.move == MonsterData.Move.SPIT:
		from = rig.point("head") + _act_dir * 0.5
	var player := arena.player
	var lead := player.chest() + player.velocity * from.distance_to(player.chest()) / pace * 0.55
	var dir := (lead - from).normalized().rotated(Vector3.UP, turn)
	var s := arena.shoot(Shot.Look.ORB if data.move == MonsterData.Move.BOLT else Shot.Look.FIRE, from, dir * pace, size, data.color)
	s.hostile = true
	s.life = 3.0
	# 탄이 닿기 전에 쏜 몬스터가 사라질 수 있으니 자신을 붙잡지 않는다
	var hit := damage
	var battle := arena
	var tint := data.color
	s.on_hit = func(target: Actor, at: Vector3, d: Vector3) -> void:
		battle.fx.impact(at, 0.9, -d, tint)
		if target:
			battle.player.hurt(hit, d, 3.0)
	Sfx.play(&"arrow", position)


func _act(dt: float) -> void:
	var player := arena.player
	match data.move:
		MonsterData.Move.LEAP:
			if not _act_hit and not player.dead and chest().distance_to(player.chest()) < radius + player.radius + 0.55:
				_act_hit = true
				player.hurt(damage, velocity.normalized(), 4.0)
			if grounded and _t > 0.1:
				arena.fx.puff(position, 0.5, Color(arena.fx.dust, 0.8), 4, 1.4, 0.4)
				_enter(Phase.RECOVER)
		MonsterData.Move.DIVE:
			if not _act_hit and not player.dead and position.distance_to(player.chest()) < radius + player.radius + 0.6:
				_act_hit = true
				player.hurt(damage, _act_dir, 4.0)
			if _t > 0.75 or position.y < arena.terrain.height(position.x, position.z) + 0.5:
				_enter(Phase.RECOVER)
		MonsterData.Move.CHARGE:
			arena.fx.step_dust(position, 0.6)
			if fmod(_t, 0.05) < dt:
				arena.fx.bit(Fx.Cell.GLOW, chest(), 1.6, 0.25, Color(data.color, 0.5), { glow = 1.0 })
			if not _act_hit and not player.dead and flat_to(player.position).length() < radius + player.radius + 0.7:
				_act_hit = true
				player.hurt(damage, _act_dir, 11.0, 4.0)
			if _t > (data.reach + 2.0) / 21.0:
				velocity *= 0.2
				_enter(Phase.RECOVER)
		_:
			_enter(Phase.RECOVER)


func _strike_gate() -> void:
	_cooldown = maxf(2.2, data.interval) * randf_range(0.9, 1.1)
	var anim := &"bite" if data.id == &"mimic" else &"pounce" if data.move == MonsterData.Move.LEAP else &"smash" if data.move == MonsterData.Move.SLAM else &"swipe"
	rig.play(anim, Moves.TABLE[anim][-1][0] * 0.5 / _BEAT)
	arena.after(0.5, func() -> void:
		if not dead and phase != Phase.STUN:
			arena.hurt_gate(data.gate_damage, chest() + facing() * (radius + 0.6)))


func _summon(dt: float) -> void:
	if data.summon_count <= 0:
		return
	_summon_t -= dt
	if _summon_t > 0.0 or arena.monsters.size() > 26:
		return
	_summon_t = data.summon_every
	rig.play(&"raise")
	for i in data.summon_count:
		var at := position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / data.summon_count) * 2.2
		arena.fx.warn_circle(at, 0.8, 0.7, Color(data.color, 0.7))
		arena.after(0.7, func() -> void:
			if not dead:
				var m := arena.spawn(data.summon, path, at)
				m.path_index = path_index
				arena.fx.vanish(at + Vector3(0, 0.6, 0), 1.2, data.color))


# ------------------------------------------------------------------ 몸


func _settle(dt: float) -> void:
	_shove = _shove.lerp(Vector3.ZERO, minf(1.0, dt * 6.0))
	var diving := phase == Phase.ACT and data.move == MonsterData.Move.DIVE
	position += (velocity + _shove) * dt
	position = arena.terrain.clamp_inside(position, radius) if phase != Phase.EMERGE and position.z > Terrain.FIELD.position.y else position
	position.z = minf(position.z, Terrain.GATE_Z - radius - 0.4)
	var floor_y := arena.terrain.height(position.x, position.z)
	if data.hover > 0.0 and not diving and grounded:
		_hover = lerpf(_hover, data.hover, minf(1.0, dt * 1.6))
		position.y = lerpf(position.y, floor_y + _hover, minf(1.0, dt * 5.0))
		return
	if diving:
		_hover = position.y - floor_y
		return
	if grounded:
		position.y = floor_y
		return
	_fall -= 20.0 * dt
	if phase == Phase.ACT:
		velocity.y -= 20.0 * dt
		_fall = 0.0
	position.y += _fall * dt
	if position.y <= floor_y:
		position.y = floor_y
		grounded = true
		_fall = 0.0
		velocity.y = 0.0
		rig.play(&"land")
		if data.mass > 2.0:
			arena.fx.puff(position, 0.8, Color(arena.fx.dust, 0.8), 6, 2.4, 0.4)


func _pose(dt: float, pace: float) -> void:
	rig.velocity = global_basis.inverse() * velocity
	rig.airborne = not grounded
	rig.energy = 0.25 if phase == Phase.STUN else pace
	rig.half_rate = arena.monsters.size() > 14 and not boss
	rig.tick(dt)
	if data.mass > 2.0 and grounded and not rig.flying and velocity.length() > 0.6:
		_step += dt * velocity.length() / tall
		if _step > 0.55: # 무거운 몸은 발소리가 땅을 울린다
			_step = 0.0
			arena.fx.step_dust(position + Fx.scatter(0.3), 0.5 * tall * 0.4)
			arena.shake(0.05 * data.mass * 0.4, position)


func _tick_burn(dt: float) -> void:
	if burn <= 0.0:
		return
	_burn_tick += dt
	if _burn_tick < 0.35:
		return
	_burn_tick = 0.0
	var bite := minf(burn, maxf(3.0, burn * 0.25))
	burn -= bite
	arena.fx.bit(Fx.Cell.FLAME, chest() + Fx.scatter(radius), 0.5, 0.4, Color.WHITE, { velocity = Vector3(0, 1.6, 0), turn = 0.0, glow = 0.4 })
	hurt(bite, { dir = Vector3.ZERO, at = chest(), quiet = true, color = Color("ff9a3a") })


## info: dir 밀리는 쪽, at 맞은 곳, knock 밀리는 힘, lift 띄우는 힘, head 급소인지, crit, quiet(움찔하지 않음), pure(방패와 장갑을 무시), stun(초), color(숫자 색)
func hurt(amount: float, info: Dictionary) -> void:
	if dead:
		return
	var dir: Vector3 = info.get("dir", Vector3.ZERO)
	var at: Vector3 = info.get("at", chest())
	var quiet: bool = info.get("quiet", false)
	var head: bool = info.get("head", false)
	var pure: bool = info.get("pure", false)
	var blocked := false
	if data.block > 0.0 and not pure and not quiet and not head and phase != Phase.STUN and dir.dot(facing()) < -0.35:
		amount *= 1.0 - data.block
		blocked = true
	if data.armor > 0.0 and not pure and not head:
		amount *= 1.0 - data.armor
	hp -= amount
	marked = 2.5
	arena.on_monster_hurt(self, amount, at, info, blocked)
	if not quiet:
		var push: float = info.get("knock", 1.5) / data.mass
		_shove += Vector3(dir.x, 0, dir.z) * push * 2.2
		rig.flinch(dir, clampf(amount / max_hp * 3.0, 0.18, 1.0))
		var lift: float = info.get("lift", 0.0) / maxf(1.0, data.mass)
		if lift > 1.5 and not boss:
			grounded = false
			_fall = lift
			stun(0.5)
		if not boss and amount > max_hp * 0.22:
			stun(0.35)
	if info.get("stun", 0.0) > 0.0:
		stun(info.stun)
	if hp <= 0.0:
		_die(dir, at, info)


func stun(time: float) -> void:
	if boss:
		return
	_stun = maxf(_stun, time)
	if phase != Phase.STUN:
		_enter(Phase.STUN)
		rig.play(&"reel")
	_cancel_warning()


func _cancel_warning() -> void:
	if is_instance_valid(_warning):
		_warning.visible = false
		_warning.queue_free()
	_warning = null


## 갈라져 나온 몸이 옆으로 튄다.
func burst(dir: Vector3) -> void:
	_shove = dir * 6.0
	_fall = 5.0
	grounded = false
	_enter(Phase.MARCH)


func slow(time: float) -> void:
	slow_t = maxf(slow_t, time)


func _die(dir: Vector3, at: Vector3, info: Dictionary) -> void:
	dead = true
	_cancel_warning()
	var power: float = clampf(info.get("knock", 2.0) / data.mass, 0.6, 7.0)
	velocity = Vector3(dir.x, 0, dir.z).normalized() * (2.5 + power * 1.5) + Vector3(0, 3.6 + minf(power, 4.0) * 0.6, 0)
	if data.mass > 4.0:
		velocity *= 0.35
	_spin = randf_range(4.0, 8.0) * (1.0 if data.mass < 3.0 else 0.4)
	_act_dir = Vector3(dir.x, 0, dir.z).normalized() if dir.length_squared() > 0.01 else -facing()
	arena.on_monster_dead(self, at)


## 날아가 구르고, 보랏빛으로 타서 사라진다.
func _tick_death(dt: float) -> void:
	_death_t += dt
	velocity.y -= 17.0 * dt
	position += velocity * dt
	var floor_y := arena.terrain.height(position.x, position.z)
	if position.y < floor_y:
		position.y = floor_y
		if velocity.y < -3.0:
			arena.fx.puff(position, 0.5, Color(arena.fx.dust, 0.8), 3, 1.5, 0.4)
		velocity = Vector3(velocity.x * 0.45, absf(velocity.y) * 0.25, velocity.z * 0.45)
	var fall := minf(1.0, _death_t * 3.2)
	var axis := Vector3.UP.cross(_act_dir).normalized()
	rig.global_basis = Basis(axis, Ease.quad_out(fall) * 1.45) * Basis(Vector3.UP, rotation.y)
	rig.energy = 0.0
	rig.tick(dt)
	rig.material.set_shader_parameter(&"burn", clampf((_death_t - 0.55) / 0.6, 0.0, 1.0))
	if _death_t > 0.5 and _death_t - dt <= 0.5:
		arena.fx.vanish(position + Vector3(0, 0.4, 0), maxf(0.8, tall * 0.55))
	if _death_t > 1.2:
		queue_free()
		arena.forget(self)


static func flat_to_point(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
