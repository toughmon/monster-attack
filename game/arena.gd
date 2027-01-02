class_name Arena
extends Node3D
## 전투 하나. 땅, 영웅, 몬스터, 탑, 성문을 세우고 모두의 시간을 한곳에서 흘린다.
## 그래서 타격 순간에 세상을 잠깐 멈추거나 느리게 만드는 일이 한 줄이면 된다.

signal finished(won: bool)

enum State { PLAY, PICK, OVER }

const GATE_MAX := 100.0
## 웨이브가 넘어갈 때마다 몬스터 체력이 이만큼씩 는다. 강화로 세지는 것과 맞춘다.
const _RAMP := 0.14
const _HEART_CHANCE := 0.07

var stage: StageData
var state := State.PLAY
var terrain := Terrain.new()
var scenery := Scenery.new()
var fx := Fx.new()
var view := CameraRig.new()
var camera: Camera3D
var hud: Hud
var player: Player
var director: Director
var drops: Drops
var boons := Boons.new()
var monsters: Array[Monster] = []
var shots: Array[Shot] = []
var towers: Array[Tower] = []
## 몸이 못 지나가는 둥근 기둥들. (x, z, 반지름, 높이)
var pillars: Array[Vector4] = []
var rng := RandomNumberGenerator.new()

var gate_hp := GATE_MAX
## 탑을 짓는 마석. 몬스터가 떨어뜨린다.
var gems := 120
var kills := 0
var best_streak := 0
var clock := 0.0
## 성문이 맞은 뒤 경보를 띄울 남은 시간.
var gate_alarm := 0.0

var _timers: Array[Dictionary] = []
var _stop := 0.0
var _slow := 0.0
var _ending := 0.0
var _won := false


func _ready() -> void:
	stage = Db.STAGES[Nav.stage_index]
	rng.randomize()
	add_child(terrain)
	terrain.setup(stage)
	add_child(fx)
	fx.terrain = terrain
	fx.shaken.connect(shake)
	add_child(scenery)
	scenery.setup(self)
	for i in stage.pads.size():
		var t := Tower.new()
		add_child(t)
		t.setup(self, stage.pads[i])
		towers.append(t)
	player = Player.new()
	player.arena = self
	add_child(player)
	player.setup(Db.hero(Save.hero), Save.level(Save.hero))
	player.position = start_point()
	add_child(view)
	camera = view.camera
	view.follow(self)
	drops = Drops.new(self)
	director = Director.new(self)
	hud = Hud.new()
	add_child(hud)
	hud.setup(self)
	Controls.active = true


func _exit_tree() -> void:
	Controls.active = false
	Music.play(&"calm")


func _process(delta: float) -> void:
	var real := minf(delta, 0.05)
	if state == State.PICK:
		hud.tick(real)
		return
	var dt := real
	if _stop > 0.0:
		_stop -= real
		dt *= 0.04
	elif _slow > 0.0:
		_slow -= real
		dt *= 0.25
	step(dt)
	view.tick(real)
	hud.tick(real)


## 세상을 dt만큼 진행한다. 자동 테스트는 그리지 않고 이것만 부른다.
func step(dt: float) -> void:
	clock += dt
	gate_alarm -= dt
	_tick_timers(dt)
	if state == State.PLAY:
		player.tick(dt)
	else:
		player.rig.tick(dt)
	for m in monsters.duplicate():
		m.tick(dt)
	for s in shots:
		s.tick(dt)
	for i in range(shots.size() - 1, -1, -1):
		if shots[i].done:
			shots[i].queue_free()
			shots.remove_at(i)
	for t in towers:
		t.tick(dt)
	drops.tick(dt)
	if state == State.PLAY:
		director.tick(dt)
		if state == State.PLAY: # 이 걸음에 승패가 갈렸으면 끝 곡을 덮지 않는다
			Music.play(director.tune())
	scenery.tick(dt)
	fx.tick(dt)
	RenderingServer.global_shader_parameter_set(&"player_spot", player.position)
	if state == State.OVER and _ending > 0.0:
		_ending -= dt
		if _ending <= 0.0:
			finished.emit(_won)


# ------------------------------------------------------------------ 시간


## delay초 뒤에 부른다. 세상이 멈추면 함께 멈춘다.
func after(delay: float, what: Callable) -> void:
	_timers.append({ left = delay, what = what })


func _tick_timers(dt: float) -> void:
	var due: Array[Callable] = []
	for i in range(_timers.size() - 1, -1, -1):
		_timers[i].left -= dt
		if _timers[i].left <= 0.0:
			due.append(_timers[i].what)
			_timers.remove_at(i)
	due.reverse()
	for c in due:
		if c.is_valid(): # 부른 몬스터가 이미 사라졌을 수 있다
			c.call()


## 때리는 순간 세상을 잠깐 멈춘다.
func hit_stop(time: float) -> void:
	_stop = maxf(_stop, time)


func slow_motion(time: float) -> void:
	_slow = maxf(_slow, time)


## 가까이에서 난 일일수록 크게 흔들린다.
func shake(power: float, at: Vector3) -> void:
	view.shake(power * clampf(1.25 - player.position.distance_to(at) / 34.0, 0.0, 1.0))


func kick(power: float) -> void:
	view.kick(power)


# ------------------------------------------------------------------ 자리


func gate_point() -> Vector3:
	return terrain.at(0.0, Terrain.GATE_Z - 0.6)


func start_point() -> Vector3:
	return terrain.at(0.0, 24.0)


## 기둥에 걸린 몸을 밀어낸다.
func push_out(p: Vector3, r: float) -> Vector3:
	for c in pillars:
		var gap := Vector2(p.x - c.x, p.z - c.y)
		var need := c.z + r
		if gap.length_squared() < need * need:
			var out := gap.normalized() * need if gap.length_squared() > 0.0001 else Vector2(need, 0)
			p.x = c.x + out.x
			p.z = c.y + out.y
	return p


## 몬스터끼리 겹치지 않게 미는 힘.
func crowd_push(me: Monster) -> Vector3:
	var push := Vector3.ZERO
	for m in monsters:
		if m == me or m.dead:
			continue
		var gap := Vector3(me.position.x - m.position.x, 0, me.position.z - m.position.z)
		var need := (me.radius + m.radius) * 1.15
		var d := gap.length()
		if d < need:
			push += gap / maxf(d, 0.05) * (1.0 - d / need) * minf(2.0, m.data.mass / me.data.mass)
	return push.limit_length(1.5)


func monsters_near(at: Vector3, r: float) -> Array[Monster]:
	var out: Array[Monster] = []
	for m in monsters:
		if m.dead:
			continue
		var flat := Vector2(m.position.x - at.x, m.position.z - at.z).length()
		if flat < r + m.radius and absf(m.chest().y - at.y) < r + m.tall * 0.6:
			out.append(m)
	return out


func nearest(at: Vector3, r: float) -> Monster:
	var best: Monster
	var best_d := r
	for m in monsters:
		if m.dead:
			continue
		var d := m.chest().distance_to(at) - m.radius
		if d < best_d:
			best_d = d
			best = m
	return best


## 눈에서 뻗은 선이 처음 닿는 것. 앞의 skip 미터는 지나친다.
func aim_ray(from: Vector3, dir: Vector3, reach: float, skip: float) -> Dictionary:
	var start := from + dir * skip
	var far := terrain.raycast(start, dir, reach)
	var target: Monster
	var end := start + dir * minf(far, reach)
	for m in monsters:
		if m.dead:
			continue
		var at := m.swept(start, end, 0.14)
		if at != Vector3.INF and at.distance_squared_to(start) < end.distance_squared_to(start) + 0.01:
			end = at
			target = m
	return { at = end, target = target }


# ------------------------------------------------------------------ 만들기


func shoot(look: Shot.Look, from: Vector3, velocity: Vector3, size: float, color: Color) -> Shot:
	var s := Shot.new()
	s.arena = self
	s.velocity = velocity
	s.size = size
	s.position = from
	add_child(s)
	s.setup(look, color)
	shots.append(s)
	return s


func spawn(id: StringName, path: PackedVector2Array, at: Vector3) -> Monster:
	var data := Db.monster(id)
	var m: Monster = Boss.new() if data.move == MonsterData.Move.BOSS else Monster.new()
	m.arena = self
	add_child(m)
	m.setup(data, path, stage.hp_scale * (1.0 + _RAMP * maxi(0, director.wave - 1)), stage.damage_scale)
	m.position = at
	monsters.append(m)
	if data.elite:
		hud.announce_elite(m)
	return m


func forget(m: Monster) -> void:
	monsters.erase(m)


func alive() -> int:
	var n := 0
	for m in monsters:
		if not m.dead:
			n += 1
	return n


## 하늘에서 떨어지는 큰 것. 움직임은 부른 쪽이 fx.run으로 준다.
func falling(kind: StringName, at: Vector3, offset: Vector3, _time: float) -> Node3D:
	var n := Node3D.new()
	n.position = at + offset
	var body: MeshInstance3D
	if kind == &"meteor":
		body = Prop.burning(&"boulder", 2.6, Color("ff7a3a"), Color(1.0, 0.35, 0.05, 0.55))
		body.rotation = Vector3(randf() * TAU, randf() * TAU, 0)
	else:
		body = Prop.burning(&"sword", 9.0, Color.WHITE, Color(1.0, 0.85, 0.4, 0.35))
	n.add_child(body)
	return n


func chain_lightning(from: Monster, damage: float, hops: int) -> void:
	var seen: Array[Monster] = [from]
	var here := from.chest()
	for i in hops:
		var next: Monster
		var best := 7.0
		for m in monsters:
			if m.dead or m in seen:
				continue
			var d := m.chest().distance_to(here)
			if d < best:
				best = d
				next = m
		if next == null:
			return
		seen.append(next)
		fx.bolt(here, next.chest())
		next.hurt(damage, { dir = (next.chest() - here).normalized(), at = next.chest(), knock = 0.8, color = Color("bfe8ff") })
		here = next.chest()
	Sfx.play(&"zap", here)


# ------------------------------------------------------------------ 일어난 일


func on_monster_hurt(m: Monster, amount: float, at: Vector3, info: Dictionary, blocked: bool) -> void:
	var hard: bool = info.get("crit", false)
	var tower: bool = info.get("tower", false)
	hud.number(at + Vector3(0, 0.3, 0), amount, hard, blocked, info.get("color", Color.WHITE), tower)
	if info.get("quiet", false):
		return
	var dir: Vector3 = info.get("dir", Vector3.ZERO)
	if blocked:
		fx.impact(at, 0.7, -dir, Color("cfe0ff"))
		Sfx.play(&"clang", at)
		return
	fx.impact(at, 1.0 if not hard else 1.6, dir, Color("fff2d0") if not hard else Color("ffcf5a"), hard)
	Sfx.play(&"hit" if not hard else &"crit", at)
	if not tower:
		hud.hit_mark(hard, m.hp <= 0.0)


func on_monster_dead(m: Monster, at: Vector3) -> void:
	kills += 1
	player.streak += 1
	player.streak_t = 4.0
	best_streak = maxi(best_streak, player.streak)
	player.charge(2.0)
	drops.gems(at, maxi(1, roundi(m.data.gold * (1.0 + minf(0.5, player.streak * 0.02)))))
	if randf() < _HEART_CHANCE or m.data.elite:
		drops.heart(at)
	hit_stop(0.035 if m.data.mass < 2.0 else 0.08)
	Sfx.play(&"kill", at)
	hud.on_kill(m)
	var corpse := boons.count(&"corpse")
	if corpse > 0:
		var boom := m.chest()
		after(0.12, func() -> void:
			fx.explode(boom, 1.6 + 0.4 * corpse)
			Sfx.play(&"boom", boom)
			for other in monsters_near(boom, 2.4 + 0.5 * corpse):
				other.hurt(player.kit.base * (0.8 + 0.6 * corpse) * boons.damage(), { dir = (other.chest() - boom).normalized(), at = other.chest(), knock = 3.0 }))
	var leech := boons.count(&"leech")
	if leech > 0:
		player.heal(player.max_hp * 0.015 * leech)
	for i in m.data.split_count:
		var side := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / m.data.split_count + 0.6)
		var child := spawn(m.data.split, m.path, m.position + side * 0.5)
		child.path_index = m.path_index
		child.burst(side)
	if m.boss:
		slow_motion(1.6)
		shake(1.0, at)
		for other in monsters.duplicate(): # 우두머리가 쓰러지면 졸개도 무너진다
			if not other.dead:
				other.hurt(99999.0, { dir = (other.position - m.position).normalized(), at = other.chest(), pure = true, knock = 5.0 })


func on_player_hurt(amount: float, dir: Vector3) -> void:
	hud.hurt(amount / player.max_hp, dir)
	view.shake(clampf(amount / player.max_hp * 2.2, 0.25, 0.8))
	hit_stop(0.05)
	Sfx.play(&"ouch")


## 공격을 구르기로 흘려 보내면 잠깐 느려지고 궁극기가 조금 찬다.
func on_dodged() -> void:
	if _slow > 0.0:
		return
	slow_motion(0.35)
	player.charge(6.0)
	hud.say_dodge()
	Sfx.play(&"perfect")


func on_ult(hero: HeroData) -> void:
	hud.ult_cut(hero)
	slow_motion(0.3)
	Sfx.play(StringName("ult_%s" % hero.id))


func hurt_gate(amount: float, at: Vector3) -> void:
	if state != State.PLAY:
		return
	gate_hp = maxf(0.0, gate_hp - amount)
	fx.impact(at, 1.4, Vector3(0, 0, -1), Color("ffd0a0"), true)
	fx.debris(at, 6, Color("8a6a4a"), 5.0)
	scenery.gate_hit(amount)
	shake(0.35, at)
	Sfx.play(&"gate", at)
	hud.gate_hit(gate_alarm <= 0.0)
	gate_alarm = 5.0
	if gate_hp <= 0.0:
		end(false)


func mend_gate(amount: float) -> void:
	gate_hp = minf(GATE_MAX, gate_hp + amount)


# ------------------------------------------------------------------ 강화와 끝


func offer_boons() -> void:
	state = State.PICK
	Controls.active = false
	hud.pick_boon(boons.offer(rng, gate_hp < GATE_MAX - 1.0))


func take_boon(id: StringName) -> void:
	boons.add(id)
	match id:
		&"vigor":
			player.max_hp *= 1.25
			player.hp = player.max_hp
		&"mend":
			mend_gate(20.0)
	Sfx.play(&"level")
	fx.heal(player.position)
	state = State.PLAY
	Controls.active = true


func end(won: bool) -> void:
	if state == State.OVER:
		return
	state = State.OVER
	_won = won
	_ending = 2.4 if won else 2.0
	slow_motion(0.5)
	Music.play(&"win" if won else &"lose")
	if not won:
		Sfx.play(&"bigboom", gate_point())
		scenery.gate_fall()
		fx.explode(gate_point() + Vector3(0, 1.5, 0), 4.5)


func stars() -> int:
	var left := gate_hp / GATE_MAX
	return 3 if left > 0.85 else 2 if left > 0.45 else 1
