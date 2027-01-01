class_name HeroKit
extends RefCounted
## 영웅마다의 기본 공격, 스킬, 궁극기. 강화(Boons)는 모두 여기서 계산에 들어간다.

const _CHARGE_PER_DAMAGE := 0.011

var player: Player
var hero: HeroData
var base := 20.0

var _cool := 0.0
var _fighting := 0.0
var _combo := 0
var _combo_t := 0.0
var _buffer := 0.0
var _spin_t := 0.0
## 조준한 곳. 매 프레임 한 번만 계산한다.
var aim_at := Vector3.ZERO
var aim_target: Monster


func _init(p: Player, data: HeroData, level: int) -> void:
	player = p
	hero = data
	base = data.damage * HeroData.level_scale(level)


func fighting() -> bool:
	return _fighting > 0.0


func move_scale() -> float:
	return 0.82 if _fighting > 0.45 and hero.id != &"elf-archer" else 1.0


func cancel() -> void:
	_buffer = 0.0
	_spin_t = 0.0
	player.rig.stop()


func tick(dt: float) -> void:
	_cool -= dt
	_fighting -= dt
	_combo_t -= dt
	_buffer -= dt
	_aim()
	if player._dodge_t > 0.0:
		return
	if Controls.hit(&"fire"):
		_buffer = 0.2
	if (Controls.down(&"fire") or _buffer > 0.0) and _cool <= 0.0:
		_buffer = 0.0
		_cool = 1.0 / (hero.rate * player.arena.boons.rate())
		_fighting = 0.7
		_primary()
	if Controls.hit(&"skill") and player.skill_t <= 0.0:
		player.skill_t = skill_time()
		_fighting = 0.9
		_skill()
	if Controls.hit(&"ult") and player.ult >= 100.0:
		player.ult = 0.0
		_fighting = 1.2
		_ult()
	if _spin_t > 0.0:
		_spin_t -= dt
		player.rig.rotation.y += dt * 26.0


func skill_time() -> float:
	return hero.skill_cooldown * player.arena.boons.cooldown()


func _aim() -> void:
	var arena := player.arena
	var from := arena.camera.global_position
	var dir := -arena.camera.global_basis.z
	# 카메라와 영웅 사이에 있는 것은 겨누지 않는다
	var skip := from.distance_to(player.chest())
	var hit := arena.aim_ray(from, dir, 90.0, skip)
	aim_at = hit.at
	aim_target = hit.target


func _muzzle() -> Vector3:
	var rig := player.rig
	var tip := rig.point("weapon_tip")
	match hero.id:
		&"elf-archer":
			tip = rig.point("foreL", 0.25)
		&"swordsman":
			tip = player.chest()
	# 무기가 벽이나 적의 몸속에 박혀 있으면 가슴에서 쏜다
	return tip if tip.distance_to(player.chest()) < player.tall * 1.2 else player.chest()


## 피해 한 번의 세기와 부가 효과. scale은 기본 공격력의 배수.
func strike(target: Monster, at: Vector3, dir: Vector3, scale: float, o := {}) -> void:
	var arena := player.arena
	var boons := arena.boons
	var amount := base * scale * boons.damage()
	var head: bool = o.get("heads", true) and at.y > target.position.y + target.tall * target.data.head
	var crit := randf() < boons.crit_chance()
	if head or crit:
		amount *= boons.crit_power()
	amount *= randf_range(0.93, 1.07)
	var info := { dir = dir, at = at, knock = o.get("knock", 1.5), lift = o.get("lift", 0.0), head = head, crit = head or crit, pure = o.get("pure", false), stun = o.get("stun", 0.0) }
	player.charge(minf(amount, target.hp) * _CHARGE_PER_DAMAGE * (0.35 if o.get("ult", false) else 1.0))
	target.hurt(amount, info)
	if boons.count(&"burn") > 0:
		target.burn = maxf(target.burn, base * 0.6 * boons.count(&"burn"))
	if boons.count(&"frost") > 0:
		target.slow(0.8 + 0.8 * boons.count(&"frost"))
	if not o.get("chained", false) and randf() < 0.14 * boons.count(&"chain"):
		arena.chain_lightning(target, base * 0.9 * boons.damage(), 3)


func _blast(at: Vector3, r: float, scale: float, o := {}) -> void:
	for m in player.arena.monsters_near(at, r):
		var gap := m.chest() - at
		var near := 1.0 - 0.45 * clampf(Vector2(gap.x, gap.z).length() / r, 0.0, 1.0)
		o.heads = false
		strike(m, m.chest(), Vector3(gap.x, 0.0, gap.z).normalized(), scale * near, o)


# ------------------------------------------------------------------ 기본 공격


func _primary() -> void:
	match hero.id:
		&"elf-archer":
			_shoot_arrow()
		&"mage":
			_shoot_fire()
		&"dwarf-cannoneer":
			_shoot_cannon()
		&"swordsman":
			_cut()


## 갈래 강화가 있으면 부채꼴로 여러 발을 쏜다.
func _spread(from: Vector3, gap: float) -> Array[Vector3]:
	var dir := (aim_at - from).normalized()
	var n := 1 + player.arena.boons.count(&"split")
	var out: Array[Vector3] = []
	for i in n:
		out.append(dir.rotated(Vector3.UP, (i - (n - 1) / 2.0) * gap))
	return out


func _shoot_arrow() -> void:
	var arena := player.arena
	player.rig.play(&"bow")
	var from := _muzzle()
	for dir in _spread(from, 0.07):
		var s := arena.shoot(Shot.Look.ARROW, from, dir * 62.0, 0.12, Color("d8ffb0"))
		s.gravity = 3.0
		s.pierce = arena.boons.count(&"pierce")
		s.on_hit = func(target: Actor, at: Vector3, d: Vector3) -> void:
			if target:
				strike(target, at, d, 1.0)
			else:
				arena.fx.puff(at, 0.25, Color(arena.fx.dust, 0.8), 2, 0.8, 0.6)
	arena.kick(0.16)
	Sfx.play(&"bow")


func _shoot_fire() -> void:
	var arena := player.arena
	player.rig.play(&"cast")
	arena.after(0.12, func() -> void:
		if player.dead:
			return
		_aim()
		var from := _muzzle()
		for dir in _spread(from, 0.10):
			var s := arena.shoot(Shot.Look.FIRE, from, dir * 36.0, 0.2, Color("ff8a2a"))
			s.pierce = arena.boons.count(&"pierce")
			s.on_hit = func(target: Actor, at: Vector3, d: Vector3) -> void:
				arena.fx.explode(at, 1.5)
				Sfx.play(&"boom", at)
				if target:
					strike(target, at, d, 1.0, { knock = 2.5 })
				for m in arena.monsters_near(at, 2.3):
					if m != target:
						strike(m, m.chest(), (m.chest() - at).normalized(), 0.6, { heads = false, knock = 2.0 })
		arena.fx.impact(from, 0.5, player.look_dir(), Color("ffb060"))
		arena.kick(0.25)
		Sfx.play(&"fire"))


func _shoot_cannon() -> void:
	var arena := player.arena
	_aim()
	player.rig.play(&"cannon")
	var from := _muzzle()
	var dir := (aim_at - from).normalized()
	var hits: Dictionary[Monster, Array] = {}
	var pellets := 9 + 4 * arena.boons.count(&"split")
	for i in pellets:
		var d := (dir + Fx.scatter(0.11)).normalized()
		var hit := arena.aim_ray(from, d, 17.0, 0.0)
		var end: Vector3 = hit.at
		arena.fx.streak(from, end, 0.06, Color("ffd890"), 0.07)
		if hit.target:
			hits.get_or_add(hit.target, []).append(end)
		else:
			arena.fx.puff(end, 0.2, Color(arena.fx.dust, 0.7), 1, 0.6, 0.5)
	for m: Monster in hits:
		var spots: Array = hits[m]
		var far := from.distance_to(m.chest())
		var falloff := clampf(1.25 - far / 17.0, 0.35, 1.0)
		strike(m, spots[0], dir, spots.size() * falloff, { knock = 2.0 + spots.size() * 0.9, lift = 3.6 if far < 4.5 and spots.size() > 5 else 0.0 })
	arena.fx.impact(from, 1.3, dir, Color("ffc860"), true)
	arena.fx.puff(from + dir * 0.4, 0.5, Color(0.92, 0.9, 0.88, 0.85), 5, 2.0, 0.4)
	arena.fx.flash_light(from, Color("ffb050"), 7.0, 0.1)
	arena.kick(0.9)
	arena.shake(0.28, from)
	player._shove -= Vector3(dir.x, 0, dir.z) * 2.2
	Sfx.play(&"cannon")


func _cut() -> void:
	var arena := player.arena
	_combo = (_combo + 1) % 3 if _combo_t > 0.0 else 0
	_combo_t = 0.85
	player.rig.play([&"cut1", &"cut2", &"cut3"][_combo], [0.52, 0.5, 0.62][_combo] / arena.boons.rate())
	# 앞의 적에게 달라붙는다
	var near := arena.nearest(player.position + player.look_dir() * 2.0, 4.2)
	var step := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	if near:
		var gap := player.flat_to(near.position)
		if gap.length() > 1.6:
			step = gap.normalized()
			player._shove += step * minf(9.0, gap.length() * 2.6)
	else:
		player._shove += step * 3.0
	arena.after(0.13 / arena.boons.rate(), func() -> void:
		if player.dead:
			return
		var heavy := _combo == 2
		var reach := 3.3 if not heavy else 3.8
		var yaw := Basis(Vector3.UP, player.yaw)
		arena.fx.slash(player.chest(), yaw, reach, Color(1.0, 0.92, 0.72), [0.35, -2.8, 1.5][_combo], 0.2)
		var any := false
		for m in arena.monsters_near(player.position, reach + 0.5):
			var gap := player.flat_to(m.position)
			if gap.length() > m.radius + 0.8 and gap.normalized().dot(-yaw.z) < (0.1 if not heavy else 0.45):
				continue
			any = true
			strike(m, m.chest(), gap.normalized(), 1.0 if not heavy else 1.7, { heads = false, knock = 3.0 if not heavy else 6.0, lift = 0.0 if not heavy else 4.2 })
		if any:
			player.heal(player.max_hp * 0.012)
			arena.hit_stop(0.045 if not heavy else 0.08)
		for dir in _spread(player.chest(), 0.22):
			var s := arena.shoot(Shot.Look.WAVE, player.chest() + dir * 1.2, dir * 30.0, 0.55, Color(0.75, 0.9, 1.0))
			s.life = 0.48 + 0.1 * arena.boons.count(&"pierce")
			s.pierce = 3 + arena.boons.count(&"pierce")
			s.on_hit = func(target: Actor, at: Vector3, d: Vector3) -> void:
				if target:
					strike(target, at, d, 0.45, { heads = false })
		arena.kick(0.2 if not heavy else 0.6)
		Sfx.play(&"slash"))


# ------------------------------------------------------------------ 스킬


func _skill() -> void:
	var arena := player.arena
	match hero.id:
		&"elf-archer":
			player.rig.play(&"bow", 0.5)
			arena.after(0.1, func() -> void:
				_aim()
				var from := _muzzle()
				var dir := (aim_at - from).normalized()
				arena.fx.streak(from, from + dir * 50.0, 0.9, Color(0.6, 1.0, 0.45), 0.35)
				arena.fx.streak(from, from + dir * 50.0, 0.25, Color.WHITE, 0.25)
				for m in arena.monsters.duplicate():
					var at: Vector3 = m.swept(from, from + dir * 50.0, 0.8)
					if at != Vector3.INF:
						strike(m, at, dir, 5.5, { knock = 5.0, pure = true })
				arena.fx.ring(player.position, 2.0, Color(0.6, 1.0, 0.45, 0.8))
				arena.kick(1.0)
				arena.shake(0.35, from)
				Sfx.play(&"pierce"))
		&"mage":
			player.rig.play(&"cast", 0.6)
			arena.after(0.18, func() -> void:
				_aim()
				var from := _muzzle()
				var s := arena.shoot(Shot.Look.BIG_FIRE, from, (aim_at - from).normalized() * 27.0, 0.5, Color("ff7a1a"))
				s.on_hit = func(_target: Actor, at: Vector3, _d: Vector3) -> void:
					arena.fx.explode(at, 4.2)
					_blast(at, 5.0, 4.2, { knock = 7.0, lift = 6.0 })
					arena.hit_stop(0.07)
					Sfx.play(&"bigboom", at)
				arena.kick(1.0)
				Sfx.play(&"fire"))
		&"dwarf-cannoneer":
			player.rig.play(&"throw")
			arena.after(0.2, func() -> void:
				var from := player.chest() + Vector3(0, 0.4, 0) + player.look_dir() * 0.5
				var s := arena.shoot(Shot.Look.BOMB, from, player.look_dir() * 15.0 + Vector3(0, 4.0, 0), 0.24, Color.WHITE)
				s.gravity = 20.0
				s.bounce = 0.55
				s.life = 1.5
				var boom := func(at: Vector3) -> void:
					arena.fx.explode(at, 4.0)
					_blast(at, 4.8, 11.0, { knock = 8.0, lift = 6.5 })
					arena.hit_stop(0.07)
					Sfx.play(&"bigboom", at)
				s.on_hit = func(_target: Actor, at: Vector3, _d: Vector3) -> void: boom.call(at)
				Sfx.play(&"jump"))
		&"swordsman":
			player.rig.play(&"spin")
			_spin_t = 0.45
			for i in 3:
				arena.after(0.06 + i * 0.13, func() -> void:
					arena.fx.slash(player.chest() - Vector3(0, 0.2, 0), Basis(Vector3.UP, player.yaw + i * 2.1), 4.3, Color(1.0, 0.8, 0.45), 0.08, 0.24)
					for m in arena.monsters_near(player.position, 4.4):
						var gap := player.flat_to(m.position)
						strike(m, m.chest(), gap.normalized(), 1.1, { heads = false, knock = 2.0 if i < 2 else 7.0, lift = 0.0 if i < 2 else 6.5, pure = true })
					player.heal(player.max_hp * 0.02)
					Sfx.play(&"slash"))
			arena.fx.puff(player.position + Vector3(0, 0.2, 0), 0.9, Color(arena.fx.dust, 0.9), 10, 4.0, 0.4)
			arena.shake(0.3, player.position)


# ------------------------------------------------------------------ 궁극기


## 조준한 곳을 땅으로 내린 점.
func _ground_target(reach: float) -> Vector3:
	var gap := player.flat_to(aim_at).limit_length(reach)
	return player.arena.terrain.at(player.position.x + gap.x, player.position.z + gap.z)


func _ult() -> void:
	var arena := player.arena
	player.rig.play(&"raise")
	arena.on_ult(hero)
	match hero.id:
		&"elf-archer":
			var at := _ground_target(38.0)
			arena.fx.warn_circle(at, 7.5, 0.7, Color(0.5, 1.0, 0.35, 0.7))
			for i in 90:
				arena.after(0.5 + i * 0.032, func() -> void:
					var p := arena.terrain.at(at.x + randf_range(-7, 7) * 0.9, at.z + randf_range(-7, 7) * 0.9)
					var sky := p + Vector3(-3, 16, 2)
					arena.fx.streak(sky, p, 0.09, Color(0.8, 1.0, 0.6), 0.16)
					arena.fx.impact(p + Vector3(0, 0.1, 0), 0.5, Vector3.UP, Color("e8ffc8"))
					if i % 6 == 0:
						_blast(at, 7.5, 1.35, { ult = true, knock = 0.6 })
						arena.shake(0.14, at)
						Sfx.play(&"arrow", at))
		&"mage":
			var at := _ground_target(40.0)
			arena.fx.warn_circle(at, 8.0, 1.1, Color(1.0, 0.45, 0.1, 0.8))
			arena.after(0.35, func() -> void:
				var rock := arena.falling(&"meteor", at, Vector3(14, 30, 10), 0.75)
				arena.fx.run(rock, 0.75, func(k: float) -> void:
					rock.position = at + Vector3(14, 30, 10) * (1.0 - k * k)
					arena.fx.bit(Fx.Cell.PUFF, rock.position + Fx.scatter(0.8), 2.0, 0.4, Color("ffb040"), { color_end = Color("c03010"), glow = 0.3, size_end = 0.2 })))
			arena.after(1.1, func() -> void:
				arena.fx.explode(at, 7.5)
				arena.fx.debris(at, 24, Color("6a4a3c"), 11.0, 0.4)
				_blast(at, 8.5, 15.0, { ult = true, knock = 10.0, lift = 9.0, pure = true })
				arena.hit_stop(0.14)
				arena.shake(1.0, at)
				Sfx.play(&"bigboom", at))
		&"dwarf-cannoneer":
			arena.after(0.55, func() -> void:
				var dir := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
				var s := arena.shoot(Shot.Look.BALL, player.position + dir * 1.6, dir * 17.0, 1.35, Color.WHITE)
				s.roll = true
				s.life = 2.6
				s.pierce = 999
				s.on_hit = func(target: Actor, at: Vector3, d: Vector3) -> void:
					if target:
						strike(target, at, d, 32.0, { ult = true, heads = false, knock = 12.0, lift = 8.0, pure = true })
						arena.shake(0.35, at)
						Sfx.play(&"boom", at)
				arena.fx.explode(player.position + dir * 1.4, 2.2)
				arena.kick(1.0)
				Sfx.play(&"cannon"))
		&"swordsman":
			var at := _ground_target(24.0)
			arena.fx.warn_circle(at, 7.0, 0.95, Color(1.0, 0.85, 0.35, 0.8))
			arena.after(0.35, func() -> void:
				var sword := arena.falling(&"sword", at, Vector3(0, 26, 0), 2.2)
				arena.fx.run(sword, 2.2, func(k: float) -> void:
					sword.position = at + Vector3(0, 26.0 * (1.0 - minf(1.0, k * 2.2 / 0.5) ** 2.0), 0)
					sword.scale = Vector3.ONE * (1.0 if k < 0.85 else (1.0 - k) / 0.15 + 0.001)))
			arena.after(0.86, func() -> void:
				arena.fx.ring(at, 9.0, Color(1.0, 0.9, 0.5, 1.0), 0.6)
				arena.fx.ring(at, 6.0, Color.WHITE, 0.4)
				arena.fx.debris(at, 18, Color("c8b890"), 9.0, 0.3)
				arena.fx.flash_light(at + Vector3(0, 2, 0), Color("ffe08a"), 22.0, 0.7)
				_blast(at, 7.5, 9.5, { ult = true, knock = 7.0, lift = 7.0, stun = 2.2, pure = true })
				arena.hit_stop(0.14)
				arena.shake(1.0, at)
				Sfx.play(&"bigboom", at))
