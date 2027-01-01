class_name Battle
extends RefCounted
## 화면 없는 전투 규칙. 그림도 실제 시계도 모르고, 난수는 씨앗으로 고정한다.
## 같은 입력이면 항상 같은 전투가 되므로 밸런스를 헤드리스로 시험할 수 있다.
## 화면은 매 프레임 allies와 mobs를 읽고, events를 비우며 효과를 낸다.

enum Phase { READY, REST, FIGHT, WON, LOST }

const GATE_MAX := 20
const MOVE_TIME := 0.45
const LANE_SHIFT_TIME := 0.6
const _MOVE_COOLDOWN := 3.0
const _REVIVE_TIME := 14.0
const _REST_TIME := 4.0
## 저격형 몬스터는 쏘면서도 이 거리까지는 다가온다. 사거리 밖에서 영원히 버티지 못하게 한다.
const _SNIPER_MIN := 300.0
## 이만큼 오래 산 몬스터는 영웅을 무시하고 성문으로 달린다. 전투가 끝나지 않는 일을 막는다.
const _PATIENCE := 75.0
## 포털 속에 있는 몬스터는 아직 겨냥하지 못한다.
const _SIGHT_X := 1690.0
## 성문의 수정이 성문을 할퀴는 적에게 번개를 쏜다. 대공 영웅이 없어도 비행 몬스터를 잡을 수 있다.
const _CRYSTAL_DAMAGE := 170.0
const _CRYSTAL_EVERY := 1.8

var stage: StageData
var time := 0.0
var phase := Phase.READY
var allies: Array[Ally] = []
var mobs: Array[Mob] = []
## { t = &"종류", ... } 꼴의 사건들.
var events: Array[Dictionary] = []
var gate := GATE_MAX
var gold := 0
var wave := -1
var rest := 0.0
var ult := 0.0
## 빛의 성역이 남은 시간.
var sanctuary := 0.0
## 부활의 빛의 공격력 강화가 남은 시간.
var power := 0.0
var kills := 0

var _next_id := 1
var _seed := 0
var _crystal_cd := 0.0
var _crystal_damage := 0.0
## [시각, 몬스터, 레인]
var _queue: Array[Array] = []
## [시각, Callable]
var _later: Array[Array] = []


## party의 원소는 { hero: HeroData, level: int, slot: int }.
func _init(stage_data: StageData, party: Array[Dictionary], rng_seed := 1) -> void:
	stage = stage_data
	_seed = rng_seed & 0xffffffff
	var levels := 0
	for p in party:
		levels += p.level
	_crystal_damage = _CRYSTAL_DAMAGE * (1.0 + (float(levels) / party.size() - 1.0) * 0.12)
	for p in party:
		var k := HeroData.level_scale(p.level)
		var a := Ally.new()
		_fill(a, Field.SLOT_LANE[p.slot], Field.SLOT_X[p.slot], p.hero.hp * k, p.hero.atk * k)
		a.hero = p.hero
		a.slot = p.slot
		a.level = p.level
		a.gauge = 30.0
		allies.append(a)


## 근접 영웅은 앞줄, 나머지는 뒷줄부터 채운다.
static func default_slots(party: Array[StringName]) -> Array[int]:
	var front := [3, 5, 1]
	var back := [2, 0, 4]
	var slots: Array[int] = []
	for id in party:
		for s: int in (front + back if Db.hero(id).front_row else back + front):
			if s not in slots:
				slots.append(s)
				break
	return slots


func heroes() -> Array[Ally]:
	return allies.filter(func(a: Ally) -> bool: return a.hero != null)


func wave_count() -> int:
	return stage.waves.size()


## 이번 웨이브에서 살아 있거나 아직 나오지 않은 몬스터 수.
func remaining() -> int:
	return _queue.size() + mobs.size()


## 거의 안 다치면 3, 절반 이상 남으면 2, 버티기만 하면 1.
func stars() -> int:
	if phase != Phase.WON:
		return 0
	return 3 if gate >= GATE_MAX - 2 else 2 if gate * 2 >= GATE_MAX else 1


# ------------------------------------------------------------------ 명령


func start() -> void:
	if phase != Phase.READY:
		return
	phase = Phase.REST
	rest = 1.5


## 다음(전투 중이면 이번) 웨이브가 레인마다 무엇을 몰고 오는지. 조용한 레인은 -1.
func forecast() -> Array[int]:
	var result: Array[int] = [-1, -1, -1]
	var index := wave if phase == Phase.FIGHT else wave + 1
	if index < stage.waves.size():
		for g in stage.waves[index].groups:
			result[g.lane] = maxi(result[g.lane], Db.monster(g.monster).threat)
	return result


func find_ally(id: int) -> Ally:
	for a in allies:
		if a.id == id:
			return a
	return null


func can_move(a: Ally) -> bool:
	return a.hero != null and not a.dead and a.moving <= 0.0 and (a.move_cd <= 0.0 or phase == Phase.READY)


## 영웅을 다른 칸으로 옮긴다. 누가 서 있으면 자리를 맞바꾼다.
func move_hero(id: int, slot: int) -> bool:
	var a := find_ally(id)
	if a == null or a.slot == slot or not can_move(a):
		return false
	var other: Ally = null
	for h in allies:
		if h.hero != null and h.slot == slot:
			other = h
	if other != null and not other.dead and not can_move(other):
		return false
	var from := a.slot
	_place(a, slot)
	if other != null:
		_place(other, from)
	return true


func _place(a: Ally, slot: int) -> void:
	a.slot = slot
	a.lane = Field.SLOT_LANE[slot]
	a.x = Field.SLOT_X[slot]
	a.moving = MOVE_TIME
	a.move_cd = _MOVE_COOLDOWN


func skill_ready(a: Ally) -> bool:
	return a.hero != null and not a.dead and a.gauge >= 100.0 and a.moving <= 0.0 and phase == Phase.FIGHT


## 게이지가 덜 찼거나 맞힐 상대가 없으면 false.
func cast_skill(id: int) -> bool:
	var a := find_ally(id)
	if a == null or not skill_ready(a) or not _run_skill(a):
		return false
	a.gauge = 0.0
	a.cd = maxf(a.cd, 0.6)
	events.append({ t = &"pose", id = a.id, pose = &"skill" })
	return true


func ult_ready(a: Ally) -> bool:
	return a != null and a.hero != null and not a.dead and ult >= 100.0 and phase == Phase.FIGHT


func cast_ult(id: int) -> bool:
	var a := find_ally(id)
	if not ult_ready(a):
		return false
	if _visible().is_empty() and a.hero.id != &"priestess":
		return false
	ult = 0.0
	a.cd = maxf(a.cd, 1.0)
	events.append({ t = &"ult", id = a.id })
	events.append({ t = &"pose", id = a.id, pose = &"skill" })
	_run_ult(a)
	return true


# ------------------------------------------------------------------ 진행


func step(dt: float) -> void:
	if phase == Phase.WON or phase == Phase.LOST:
		return
	for a in allies:
		a.moving = maxf(0.0, a.moving - dt)
		a.move_cd = maxf(0.0, a.move_cd - dt)
	if phase == Phase.READY:
		return
	time += dt
	sanctuary = maxf(0.0, sanctuary - dt)
	power = maxf(0.0, power - dt)

	if phase == Phase.REST:
		rest -= dt
		if rest <= 0.0:
			_begin_wave()
	else:
		ult = minf(100.0, ult + dt * 1.1)

	while not _queue.is_empty() and _queue[0][0] <= time:
		var q: Array = _queue.pop_front()
		spawn(q[1], q[2])
	if not _later.is_empty():
		var due: Array[Array] = _later.filter(func(l: Array) -> bool: return l[0] <= time)
		if not due.is_empty():
			_later = _later.filter(func(l: Array) -> bool: return l[0] > time)
			for l in due:
				l[1].call()

	_step_crystal(dt)
	for a in allies:
		_step_ally(a, dt)
	var i := 0
	while i < mobs.size(): # 리치가 부른 해골은 같은 차례에 바로 움직인다
		_step_mob(mobs[i], dt)
		i += 1
	allies = allies.filter(func(a: Ally) -> bool: return a.hero != null or not a.dead)
	mobs = mobs.filter(func(m: Mob) -> bool: return not m.dead)

	if gate <= 0:
		_finish(false)
	elif phase == Phase.FIGHT and _queue.is_empty() and mobs.is_empty():
		if wave + 1 >= stage.waves.size():
			_finish(true)
		else:
			phase = Phase.REST
			rest = _REST_TIME


func _finish(won: bool) -> void:
	phase = Phase.WON if won else Phase.LOST
	events.append({ t = &"end", won = won })


func _begin_wave() -> void:
	wave += 1
	phase = Phase.FIGHT
	events.append({ t = &"wave", index = wave })
	for g in stage.waves[wave].groups:
		for i in g.count:
			_queue.append([time + g.at + i * g.gap, g.monster, g.lane])
	_stable_sort(_queue, func(a: Array, b: Array) -> bool: return a[0] < b[0])


# ------------------------------------------------------------------ 아군


func _step_crystal(dt: float) -> void:
	_crystal_cd -= dt
	if _crystal_cd > 0.0:
		return
	var m: Mob = null
	for q in mobs:
		if q.at_gate and not q.dead and (m == null or q.hp < m.hp):
			m = q
	if m == null:
		return
	_crystal_cd = _CRYSTAL_EVERY
	events.append({ t = &"zap", id = m.id })
	_hurt_mob(m, null, _crystal_damage, true)


func _step_ally(a: Ally, dt: float) -> void:
	if a.dead:
		a.revive_in -= dt
		if a.hero != null and a.revive_in <= 0.0:
			_revive(a, 0.5)
		return
	a.life -= dt
	if a.hero == null and a.life <= 0.0:
		a.dead = true
		events.append({ t = &"down", id = a.id })
		return
	if a.shield_t > 0.0:
		a.shield_t -= dt
		if a.shield_t <= 0.0:
			a.shield = 0.0
	a.cd -= dt
	if a.hero != null and phase == Phase.FIGHT:
		a.gauge = minf(100.0, a.gauge + (dt * 100.0) / a.hero.skill_cooldown)
	if a.stun > 0.0:
		a.stun -= dt
		return
	if a.cd > 0.0 or a.moving > 0.0:
		return
	if a.hero != null:
		_hero_attack(a, a.hero)
	else:
		_bear_attack(a)


func _hero_attack(a: Ally, h: HeroData) -> void:
	if h.attack == HeroData.Attack.HOLY:
		var hurt: Ally = null
		for o in allies:
			if not o.dead and o.hp < o.max_hp * 0.92 and (hurt == null or o.hp_ratio() < hurt.hp_ratio()):
				hurt = o
		if hurt != null:
			a.cd = h.interval
			events.append({ t = &"pose", id = a.id, pose = &"attack" })
			_shoot(&"holy", a, hurt, 1100.0, func() -> void: _heal(hurt, a.atk * 1.7))
			return
	var target := _pick_target(a, h)
	if target == null:
		return
	a.cd = h.interval
	events.append({ t = &"pose", id = a.id, pose = &"attack" })
	match h.attack:
		HeroData.Attack.SLASH:
			var near := _visible().filter(func(m: Mob) -> bool:
				return m.lane == a.lane and not m.data.fly and absf(m.x - a.x) <= h.reach)
			_stable_sort(near, func(p: Mob, q: Mob) -> bool: return absf(p.x - a.x) < absf(q.x - a.x))
			_after(0.14, func() -> void:
				for m: Mob in near.slice(0, 2):
					_hurt_mob(m, a, a.atk))
		HeroData.Attack.BASH:
			_after(0.12, func() -> void: _hurt_mob(target, a, a.atk))
		HeroData.Attack.STAB:
			_after(0.12, func() -> void: _hurt_mob(target, a, a.atk * (2.0 if _rnd() < 0.2 else 1.0)))
		HeroData.Attack.FIRE:
			_shoot(&"fire", a, target, 900.0, func() -> void:
				_splash(a, target.x, target.lane, 120.0, a.atk, { fx = &"fire" }))
		HeroData.Attack.CANNON:
			_shoot(&"cannon", a, target, 1000.0, func() -> void:
				_splash(a, target.x, target.lane, 110.0, a.atk, { fx = &"cannon", pierce = true, ground = true }))
		HeroData.Attack.VINE:
			_after(0.2, func() -> void:
				_hurt_mob(target, a, a.atk)
				_slow_mob(target, 0.65, 2.0))
		HeroData.Attack.ARROW:
			_shoot(&"arrow", a, target, 1700.0, func() -> void: _hurt_mob(target, a, a.atk))
		HeroData.Attack.HOLY:
			_shoot(&"holy", a, target, 1000.0, func() -> void: _hurt_mob(target, a, a.atk))


func _pick_target(a: Ally, h: HeroData) -> Mob:
	var best: Mob = null
	var best_score := INF
	for m in _visible():
		var dl := absi(m.lane - a.lane)
		if dl > h.lane_reach or absf(m.x - a.x) > h.reach or (m.data.fly and not h.hits_air):
			continue
		# 성문에 가까운 적부터. 같은 레인과 상성이 좋은 적을 조금 더 먼저 노린다
		var score: float = m.x - Field.GATE_X[m.lane] + dl * 160 - (m.data.weak_to.get(h.id, 1.0) - 1.0) * 320.0
		if score < best_score:
			best = m
			best_score = score
	return best


func _bear_attack(a: Ally) -> void:
	var m: Mob = null
	for q in _visible():
		if q.lane == a.lane and not q.data.fly and absf(q.x - a.x) < 190.0 and (m == null or q.x < m.x):
			m = q
	if m == null:
		return
	a.cd = 1.1
	events.append({ t = &"pose", id = a.id, pose = &"attack" })
	_after(0.15, func() -> void: _hurt_mob(m, a, a.atk))


func _run_skill(a: Ally) -> bool:
	var seen := _visible()
	var id := a.hero.id
	if seen.is_empty() and id != &"priestess" and id != &"paladin":
		return false
	match id:
		&"swordsman":
			var hit := seen.filter(func(m: Mob) -> bool:
				return not m.data.fly and absi(m.lane - a.lane) <= 1 and absf(m.x - a.x) < 290.0)
			if hit.is_empty():
				return false
			events.append({ t = &"blast", fx = &"whirl", x = a.x, lane = a.lane, r = 290.0 })
			_after(0.15, func() -> void:
				for m: Mob in hit:
					_hurt_mob(m, a, a.atk * 3.6)
					_push(m, 70.0))
		&"paladin":
			for h in _living():
				h.shield = maxf(h.shield, a.max_hp * 0.22)
				h.shield_t = 8.0
				events.append({ t = &"buff", fx = &"shield", id = h.id })
		&"mage":
			var c := _densest(220.0)
			_shoot(&"big_fire", a, c, 1000.0, func() -> void:
				_splash(a, c.x, c.lane, 220.0, a.atk * 4.2, { fx = &"fire" }))
		&"elf-archer":
			var weight: Array[float] = [0.0, 0.0, 0.0]
			for m in seen:
				if m.x > a.x - 60.0:
					weight[m.lane] += 1.0 + (0.8 if m.data.fly else 0.0)
			var lane := weight.find(weight.max())
			if weight[lane] == 0.0:
				return false
			events.append({ t = &"pierce", lane = lane, x = a.x })
			for m in seen:
				if m.lane == lane:
					_after(maxf(0.0, m.x - a.x) / 2200.0, func() -> void: _hurt_mob(m, a, a.atk * 6.0))
		&"dwarf-cannoneer":
			var hit := seen.filter(func(m: Mob) -> bool:
				return not m.data.fly and absi(m.lane - a.lane) <= 1 and m.x > a.x - 40.0 and m.x < a.x + 620.0)
			if hit.is_empty():
				return false
			events.append({ t = &"blast", fx = &"buckshot", x = a.x, lane = a.lane, r = 620.0 })
			_after(0.12, func() -> void:
				for m: Mob in hit:
					_hurt_mob(m, a, a.atk * 2.4, true)
					_push(m, 110.0))
		&"assassin":
			var best: Mob = null
			var best_score := -INF
			for m in seen:
				var score: float = m.data.weak_to.get(&"assassin", 1.0) * 1000.0 + minf(900.0, m.hp / 10.0) - m.x / 10.0
				if score > best_score:
					best = m
					best_score = score
			events.append({ t = &"blink", id = a.id, to = best.id })
			_after(0.18, func() -> void: _hurt_mob(best, a, a.atk * 9.0))
		&"priestess":
			if _living().all(func(h: Ally) -> bool: return h.hp >= h.max_hp):
				return false
			for h in _living():
				_heal(h, h.max_hp * 0.18 + a.atk * 4.0)
				h.stun = 0.0
				events.append({ t = &"buff", fx = &"heal", id = h.id })
		&"druid":
			var danger: Array[float] = [0.0, 0.0, 0.0]
			for m in seen:
				if not m.data.fly:
					danger[m.lane] += 1.0 + (1800.0 - (m.x - Field.GATE_X[m.lane])) / 900.0
			var lane := danger.find(danger.max())
			for b in allies:
				if b.hero == null:
					b.life = 0.0
			var bear := Ally.new()
			_fill(bear, lane, 960.0 - lane * 20, a.max_hp * 1.3, a.atk * 1.1)
			bear.level = a.level
			bear.life = 18.0
			allies.append(bear)
			events.append({ t = &"summon", id = bear.id })
	return true


func _run_ult(a: Ally) -> void:
	match a.hero.id:
		&"swordsman":
			var m := _strongest(func(q: Mob) -> float: return q.hp + q.shield)
			events.append({ t = &"incoming", fx = &"holy_sword", x = m.x, lane = m.lane, dur = 0.45 })
			_after(0.45, func() -> void:
				events.append({ t = &"blast", fx = &"holy_sword", x = m.x, lane = m.lane, r = 260.0 })
				_hurt_mob(m, a, a.atk * 14.0, true)
				for o in _visible():
					if o != m and absf(o.x - m.x) < 260.0:
						_hurt_mob(o, a, a.atk * 7.0))
		&"paladin":
			sanctuary = 6.0
			for h in _living():
				_heal(h, h.max_hp * 0.25)
			events.append({ t = &"buff", fx = &"sanctuary", id = a.id })
		&"mage":
			var c := _densest(420.0)
			var x := c.x
			var lane := c.lane
			events.append({ t = &"incoming", fx = &"meteor", x = x, lane = lane, dur = 0.6 })
			_after(0.6, func() -> void:
				_splash(a, x, lane, 420.0, a.atk * 13.0, { fx = &"meteor", lanes = 2 }))
		&"elf-archer":
			events.append({ t = &"rain", dur = 2.4 })
			for i in 8:
				_after(0.35 + i * 0.28, func() -> void:
					for m in _visible():
						_hurt_mob(m, a, a.atk * 2.1, false, true))
		&"dwarf-cannoneer":
			var c: Mob = null
			for m in _visible():
				if not m.data.fly and (c == null or m.hp > c.hp):
					c = m
			if c == null:
				c = _visible()[0]
			var x := c.x
			var lane := c.lane
			events.append({ t = &"incoming", fx = &"giant_shell", x = x, lane = lane, dur = 0.5 })
			_after(0.5, func() -> void:
				_splash(a, x, lane, 320.0, a.atk * 7.5, { fx = &"giant_shell", pierce = true, lanes = 2, ground = true })
				for m in _visible():
					if absf(m.x - x) < 320.0:
						m.armor_break = 8.0)
		&"assassin":
			for i in 14:
				_after(0.25 + i * 0.11, func() -> void:
					var seen := _visible()
					var pool := seen.duplicate()
					if i % 3 != 2:
						_stable_sort(pool, func(p: Mob, q: Mob) -> bool: return p.hp > q.hp)
						pool = pool.slice(0, 4)
					var pick := int(_rnd() * pool.size())
					if pool.is_empty():
						return
					var m: Mob = pool[pick]
					events.append({ t = &"slash", id = m.id })
					_hurt_mob(m, a, a.atk * 2.4, true))
		&"priestess":
			for h in heroes():
				if h.dead:
					_revive(h, 1.0)
				_heal(h, h.max_hp)
			power = 10.0
			events.append({ t = &"buff", fx = &"revive", id = a.id })
		&"druid":
			for m in _visible():
				m.rooted = 2.0 if m.is_boss else 4.5
				m.charging = false
				events.append({ t = &"roots", id = m.id, dur = m.rooted })
				_hurt_mob(m, a, a.atk * 5.0)
				_slow_mob(m, 0.6, 8.0)


# ------------------------------------------------------------------ 몬스터


func spawn(id: StringName, lane: int, x := INF) -> Mob:
	var d := Db.monster(id)
	var m := Mob.new()
	_fill(m, lane, Field.SPAWN_X[lane] + 40.0 if x == INF else x, d.hp * stage.hp_scale, d.atk * stage.atk_scale)
	m.data = d
	m.shield = d.shield * stage.hp_scale
	m.from_lane = lane
	m.shift_cd = 1.5 + _rnd() * 2.0
	m.summon_cd = 4.0 if d.summon_count > 0 else INF
	m.spread = _rnd() * 55.0
	m.is_boss = d.threat == MonsterData.Threat.BOSS
	m.need = m.hp * 0.04
	mobs.append(m)
	events.append({ t = &"spawn", id = m.id })
	return m


func _step_mob(m: Mob, dt: float) -> void:
	if m.dead:
		return
	m.cd -= dt
	m.age += dt
	m.armor_break -= dt
	m.shift_cd -= dt
	m.shift_t = maxf(0.0, m.shift_t - dt)
	if m.slow_t > 0.0:
		m.slow_t -= dt
		if m.slow_t <= 0.0:
			m.slow = 1.0
	if m.stun > 0.0:
		m.stun -= dt
		return
	if m.rooted > 0.0:
		m.rooted -= dt
		return
	if m.is_boss and _step_boss(m, dt):
		return

	var d := m.data
	if d.summon_count > 0 and m.x < 1500.0:
		m.summon_cd -= dt
		if m.summon_cd <= 0.0:
			m.summon_cd = d.summon_every
			events.append({ t = &"pose", id = m.id, pose = &"attack" })
			for i in d.summon_count:
				spawn(d.summon_id, m.lane, m.x - 60.0 - i * 70)

	var target := _mob_target(m)
	if target != null:
		m.charging = false
		if m.cd <= 0.0:
			_mob_attack(m, target)
		elif d.sniper and allies.all(func(a: Ally) -> bool: return a.dead or m.x - a.x > _SNIPER_MIN):
			m.x -= d.speed * m.slow * 0.5 * dt
		return
	if m.x <= Field.GATE_X[m.lane] + m.spread * 0.6:
		m.at_gate = true
		if m.cd <= 0.0:
			m.cd = maxf(2.0, d.interval * 1.4)
			events.append({ t = &"pose", id = m.id, pose = &"attack" })
			_after(0.2, func() -> void:
				if not m.dead:
					_hit_gate(d.gate_damage, m.lane))
		return

	if d.charge and not m.charged and not m.charging and _blocker(m, 620.0) != null:
		m.charging = true
	if m.shift_t <= 0.0:
		_maybe_shift(m)
	var ground := 1.0
	if stage.has_ice() and not d.fly and m.x > stage.ice_from and m.x < stage.ice_to:
		ground = stage.ice_slow
	var haste := 4.0 if m.charging else 2.0 if _impatient(m) else 1.0
	m.x -= d.speed * m.slow * ground * haste * (1.5 if m.enraged else 1.0) * dt


## 같은 레인에서 몬스터 앞을 막고 선 가장 가까운 아군.
func _blocker(m: Mob, within: float) -> Ally:
	var best: Ally = null
	for a in allies:
		if not a.dead and a.moving <= 0.0 and a.lane == m.lane and a.x < m.x + 30.0 and m.x - a.x <= within and (best == null or a.x > best.x):
			best = a
	return best


func _impatient(m: Mob) -> bool:
	return m.age > _PATIENCE and not m.is_boss


func _mob_target(m: Mob) -> Ally:
	var d := m.data
	if d.rush or (d.fly and not d.breath) or _impatient(m):
		return null
	var best: Ally = null
	if d.sniper:
		for a in allies:
			if not a.dead and a.x < m.x + 30.0 and m.x - a.x <= d.reach and (best == null or a.hp_ratio() < best.hp_ratio()):
				best = a
		return best
	var reach := d.reach + (0.0 if d.breath else m.spread)
	if not d.sweep:
		return _blocker(m, reach)
	for a in allies:
		if not a.dead and a.moving <= 0.0 and absi(a.lane - m.lane) <= 1 and a.x < m.x + 30.0 and m.x - a.x <= reach and (best == null or a.x > best.x):
			best = a
	return best


func _mob_attack(m: Mob, target: Ally) -> void:
	var d := m.data
	m.cd = d.interval * (0.75 if m.enraged else 1.0)
	events.append({ t = &"pose", id = m.id, pose = &"attack" })
	if d.sniper:
		_shoot(&"soul" if d.summon_count > 0 else &"dark", m, target, 620.0, func() -> void: _hurt_ally(target, m.atk))
	elif d.breath:
		events.append({ t = &"shot", kind = &"flame", from = m.id, to = target.id, dur = 0.35 })
		_after(0.3, func() -> void:
			for a in _living().filter(func(q: Ally) -> bool: return q.lane == m.lane and q.x < m.x and m.x - q.x < d.reach + 220.0):
				_hurt_ally(a, m.atk))
	elif d.sweep:
		var rage := 1.35 if m.enraged else 1.0
		_after(0.25, func() -> void:
			if m.dead:
				return
			for a in _living().filter(func(q: Ally) -> bool: return absi(q.lane - m.lane) <= 1 and absf(m.x - q.x) <= d.reach + m.spread + 60.0).slice(0, 3):
				_hurt_ally(a, m.atk * rage))
	else:
		var ram := d.charge and not m.charged
		m.charged = true
		_after(0.18, func() -> void:
			if m.dead:
				return
			_hurt_ally(target, m.atk * (2.5 if ram else 1.0))
			if ram and not target.dead and sanctuary <= 0.0:
				target.stun = 1.2)


func _maybe_shift(m: Mob) -> void:
	if m.data.lane_shift == MonsterData.LaneShift.NONE or m.shift_cd > 0.0 or m.shifts >= 3:
		return
	var options: Array[int] = []
	for l in [m.lane - 1, m.lane + 1]:
		if l >= 0 and l <= 2:
			options.append(l)
	if m.data.lane_shift == MonsterData.LaneShift.DODGE:
		if _blocker(m, 420.0) == null:
			return
		var guards := func(lane: int) -> int:
			var n := 0
			for a in allies:
				if not a.dead and a.lane == lane and a.x < m.x:
					n += 1
			return n
		var best := options[0]
		for l in options:
			if guards.call(l) < guards.call(best):
				best = l
		if guards.call(best) < guards.call(m.lane):
			_shift(m, best)
	elif m.x > 700.0:
		_shift(m, options[int(_rnd() * options.size())])


func _shift(m: Mob, lane: int) -> void:
	m.from_lane = m.lane
	m.lane = lane
	m.shift_t = LANE_SHIFT_TIME
	m.shift_cd = 3.0 + _rnd() * 2.0
	m.shifts += 1


## 보스가 패턴을 쓰느라 바쁘면 true.
func _step_boss(m: Mob, dt: float) -> bool:
	if m.windup > 0.0:
		if m.taken >= m.need:
			m.windup = 0.0
			m.stun = 3.0
			events.append({ t = &"boss", what = &"stagger", id = m.id })
			return true
		m.windup -= dt
		if m.windup <= 0.0:
			events.append({ t = &"boss", what = &"slam", id = m.id })
			_hit_gate(4 if m.enraged else 3, 1)
			for a in _living():
				_hurt_ally(a, m.atk * 0.7)
		return true
	if m.x < 1560.0:
		m.next_slam -= dt
		if m.next_slam <= 0.0:
			m.next_slam = 11.0 if m.enraged else 15.0
			m.windup = 3.0
			m.taken = 0.0
			events.append({ t = &"boss", what = &"windup", id = m.id })
			return true
	return false


# ------------------------------------------------------------------ 피해와 효과


func _hit_gate(damage: int, lane: int) -> void:
	var blocked := sanctuary > 0.0
	if not blocked:
		gate = maxi(0, gate - damage)
	events.append({ t = &"gate", damage = damage, lane = lane, blocked = blocked })


func _hurt_mob(m: Mob, by: Ally, base: float, pierce := false, quiet := false) -> void:
	if m.dead:
		return
	var mult: float = m.data.weak_to.get(by.hero.id, 1.0) if by != null and by.hero != null else 1.0
	var armor := 0.0 if pierce or m.armor_break > 0.0 else m.data.armor
	var dmg := base * mult * (1.0 - armor) * (1.3 if power > 0.0 else 1.0) * (0.93 + _rnd() * 0.14)
	events.append({
		t = &"hit", id = m.id, amount = roundi(dmg), weak = mult > 1.25, kind = &"mob",
		x = m.x, lane = m.lane, fly = m.data.fly, quiet = quiet,
	})
	if m.windup > 0.0:
		m.taken += dmg
	var soak := minf(m.shield, dmg)
	m.shield -= soak
	dmg -= soak
	m.hp -= dmg
	if m.is_boss and not m.enraged and m.hp <= m.max_hp * 0.3:
		m.enraged = true
		m.hp = maxf(m.hp, m.max_hp * 0.25)
		m.stun = 1.4
		m.windup = 0.0
		m.next_slam = 5.0
		events.append({ t = &"boss", what = &"enrage", id = m.id })
	if m.hp <= 0.0:
		m.dead = true
		kills += 1
		gold += m.data.gold
		ult = minf(100.0, ult + 1.0 + m.data.hp / 260.0)
		events.append({ t = &"die", id = m.id, gold = m.data.gold })


func _hurt_ally(a: Ally, base: float) -> void:
	if a.dead or sanctuary > 0.0:
		return
	var dmg := base * (1.0 - (a.hero.guard if a.hero != null else 0.1)) * (0.93 + _rnd() * 0.14)
	var soak := minf(a.shield, dmg)
	a.shield -= soak
	dmg -= soak
	a.hp -= dmg
	events.append({
		t = &"hit", id = a.id, amount = roundi(dmg if dmg > 0.0 else soak), weak = false,
		kind = &"hero" if dmg > 0.0 else &"shield", x = a.x, lane = a.lane, fly = false, quiet = false,
	})
	if a.hp <= 0.0:
		a.hp = 0.0
		a.dead = true
		a.shield = 0.0
		a.stun = 0.0
		a.revive_in = _REVIVE_TIME
		events.append({ t = &"down", id = a.id })


func _heal(a: Ally, amount: float) -> void:
	if a.dead:
		return
	var gain := minf(amount, a.max_hp - a.hp)
	a.hp += gain
	if gain >= 1.0:
		events.append({
			t = &"hit", id = a.id, amount = roundi(gain), weak = false, kind = &"heal",
			x = a.x, lane = a.lane, fly = false, quiet = true,
		})


func _revive(a: Ally, fraction: float) -> void:
	a.dead = false
	a.hp = a.max_hp * fraction
	a.revive_in = 0.0
	a.cd = 0.5
	events.append({ t = &"revive", id = a.id })


## 범위 피해. 옵션은 fx, pierce(장갑 무시), lanes(위아래 레인 수), ground(지상만).
func _splash(a: Ally, x: float, lane: int, r: float, dmg: float, o: Dictionary) -> void:
	events.append({ t = &"blast", fx = o.fx, x = x, lane = lane, r = r })
	var lanes: int = o.get("lanes", 1 if r > 150.0 else 0)
	for m in _visible():
		if absi(m.lane - lane) <= lanes and absf(m.x - x) <= r and not (o.get("ground", false) and m.data.fly):
			_hurt_mob(m, a, dmg, o.get("pierce", false))


func _slow_mob(m: Mob, factor: float, t: float) -> void:
	m.slow = minf(m.slow, 0.8 if m.is_boss else factor)
	m.slow_t = maxf(m.slow_t, t)


func _push(m: Mob, dx: float) -> void:
	if m.is_boss:
		return
	m.x = minf(Field.SPAWN_X[m.lane], m.x + dx / (1.0 + m.data.hp / 900.0))
	m.at_gate = false


## 이웃이 가장 많은 몬스터. 범위 공격의 중심으로 쓴다.
func _densest(r: float) -> Mob:
	var best: Mob = null
	var best_n := -1.0
	var seen := _visible()
	for m in seen:
		var n := 0.0
		for o in seen:
			if absi(o.lane - m.lane) <= 1 and absf(o.x - m.x) <= r:
				n += minf(3.0, 1.0 + o.hp / 500.0)
		if n > best_n:
			best = m
			best_n = n
	return best


func _strongest(score: Callable) -> Mob:
	var best: Mob = null
	var best_score := -INF
	for m in _visible():
		var s: float = score.call(m)
		if s > best_score:
			best = m
			best_score = s
	return best


func _shoot(kind: StringName, from: Body, to: Body, speed: float, hit: Callable) -> void:
	var dx := to.x - from.x
	var dy := Field.LANE_Y[to.lane] - Field.LANE_Y[from.lane]
	var dur := maxf(0.12, sqrt(dx * dx + dy * dy) / speed)
	events.append({ t = &"shot", kind = kind, from = from.id, to = to.id, dur = dur })
	_after(dur, hit)


func _after(delay: float, run: Callable) -> void:
	_later.append([time + delay, run])


func _visible() -> Array[Mob]:
	return mobs.filter(func(m: Mob) -> bool: return not m.dead and m.x < _SIGHT_X)


func _living() -> Array[Ally]:
	return allies.filter(func(a: Ally) -> bool: return not a.dead)


func _fill(b: Body, lane: int, x: float, hp: float, atk: float) -> void:
	b.id = _next_id
	_next_id += 1
	b.lane = lane
	b.x = x
	b.hp = hp
	b.max_hp = hp
	b.atk = atk
	b.cd = 0.3 + _rnd() * 0.3


## 순서가 같은 것끼리는 원래 차례를 지킨다. Array.sort_custom은 지키지 않아 결과가 흔들린다.
static func _stable_sort(a: Array, less: Callable) -> void:
	for i in range(1, a.size()):
		var v: Variant = a[i]
		var j := i - 1
		while j >= 0 and less.call(v, a[j]):
			a[j + 1] = a[j]
			j -= 1
		a[j + 1] = v


## mulberry32.
func _rnd() -> float:
	_seed = (_seed + 0x6d2b79f5) & 0xffffffff
	var t := _seed
	t = ((t ^ (t >> 15)) * (t | 1)) & 0xffffffff
	t = (t ^ ((t + (((t ^ (t >> 7)) * (t | 61)) & 0xffffffff)) & 0xffffffff)) & 0xffffffff
	return ((t ^ (t >> 14)) & 0xffffffff) / 4294967296.0
