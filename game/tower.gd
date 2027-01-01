class_name Tower
extends Node3D
## 탑을 세울 수 있는 자리 하나. 비어 있으면 돌판만 보이고, 지으면 스스로 쏜다.

enum Kind { NONE, BALLISTA, MORTAR, FROST }

const MAX_LEVEL := 3
const USE_RANGE := 3.6

## 이름, 설명, 모델, 키(m), 값, 피해, 초당 횟수, 사거리, 색
const TABLE: Dictionary[int, Dictionary] = {
	Kind.BALLISTA: { title = "발리스타", about = "하나를 빠르게 쏜다. 공중도 맞힌다", prop = &"ballista", tall = 3.3, price = 90, damage = 30.0, rate = 1.5, reach = 21.0, color = Color("ffd873") },
	Kind.MORTAR: { title = "박격포", about = "멀리 쏘아 땅 위의 무리를 터뜨린다", prop = &"mortar", tall = 3.3, price = 130, damage = 58.0, rate = 0.42, reach = 26.0, color = Color("ff9a4a") },
	Kind.FROST: { title = "서리탑", about = "둘레의 적을 얼려 느리게 한다", prop = &"frost", tall = 3.7, price = 100, damage = 11.0, rate = 1.1, reach = 9.5, color = Color("9fe4ff") },
}

var arena: Arena
var kind := Kind.NONE
var level := 0

var _cool := 0.0
var _body: Node3D
var _turn := 0.0
var _punch := 0.0
var _rise := 1.0
var _spent := 0


func setup(a: Arena, spot: Vector2) -> void:
	arena = a
	position = a.terrain.at(spot.x, spot.y)
	add_child(Prop.make(&"pad", 0.34))


static func price_of(k: Kind, to_level: int, scale: float) -> int:
	return roundi(TABLE[k].price * [1.0, 1.4, 2.4][to_level - 1] * scale / 5.0) * 5


func price(k: Kind) -> int:
	return price_of(k, level + 1, arena.boons.tower_price())


func build(k: Kind) -> bool:
	if level >= MAX_LEVEL or (kind != Kind.NONE and k != kind):
		return false
	var cost := price(k)
	if arena.gems < cost:
		return false
	arena.gems -= cost
	_spent += cost
	level += 1
	var info := TABLE[k]
	if kind == Kind.NONE:
		kind = k
		_body = Prop.make(info.prop, info.tall)
		add_child(_body)
		arena.pillars.append(Vector4(position.x, position.z, 1.7, info.tall))
	_rise = 0.0
	arena.fx.puff(position + Vector3(0, 0.4, 0), 1.2, Color(arena.fx.dust, 0.9), 12, 3.4, 1.0)
	arena.fx.ring(position, 3.0, Color(info.color, 0.9), 0.5)
	arena.fx.debris(position, 6, Color("9a8f80"), 4.0)
	arena.shake(0.2, position)
	Sfx.play(&"build", position)
	return true


func damage() -> float:
	return TABLE[kind].damage * pow(1.75, level - 1) * arena.boons.tower_damage() * (1.0 + 0.12 * (arena.stage.hp_scale - 1.0) * 4.0)


func reach() -> float:
	return TABLE[kind].reach * (1.0 + 0.08 * (level - 1))


func tick(dt: float) -> void:
	if kind == Kind.NONE:
		return
	_cool -= dt
	_punch *= exp(-dt * 11.0)
	_rise = minf(1.0, _rise + dt * 3.2)
	var info := TABLE[kind]
	var target := _pick_target()
	match kind:
		Kind.FROST:
			_turn += dt * 0.8
			if target and _cool <= 0.0:
				_pulse()
		_:
			if target:
				var gap := target.position - position
				_turn = rotate_toward(_turn, atan2(-gap.x, -gap.z), dt * 5.0)
				if _cool <= 0.0 and absf(angle_difference(_turn, atan2(-gap.x, -gap.z))) < 0.15:
					if kind == Kind.BALLISTA:
						_shoot_bolt(target)
					else:
						_lob(target)
	var grow := Ease.bounce_out(_rise)
	var size := 1.0 + 0.09 * (level - 1)
	_body.transform = Transform3D(Basis(Vector3.UP, _turn) * Basis.from_scale(Vector3(size * (1.0 + _punch * 0.08), size * grow * (1.0 - _punch * 0.1), size * (1.0 + _punch * 0.08))), Vector3(0, 0.2, 0))
	if level > 1 and randf() < dt * 5.0 * (level - 1): # 강화한 탑은 은은하게 빛 부스러기가 오른다
		arena.fx.bit(Fx.Cell.GLOW, position + Vector3(randf_range(-0.9, 0.9), 0.5, randf_range(-0.9, 0.9)), 0.16, 1.1, info.color, { velocity = Vector3(0, 1.3, 0), glow = 1.0 })


## 사거리 안에서 성문에 가장 가까운 몬스터.
func _pick_target() -> Monster:
	var best: Monster
	var best_left := INF
	var r := reach()
	for m in arena.monsters:
		if m.dead or (kind == Kind.MORTAR and (m.data.hover > 1.0 or not m.grounded)):
			continue
		var d := Vector2(m.position.x - position.x, m.position.z - position.z).length()
		if d > r or (kind == Kind.MORTAR and d < 4.0):
			continue
		var left := m.distance_left()
		if left < best_left:
			best_left = left
			best = m
	return best


func _muzzle() -> Vector3:
	return position + Vector3(0, TABLE[kind].tall * 0.82, 0) + Vector3(-sin(_turn), 0, -cos(_turn)) * 0.8


func _hit(m: Monster, at: Vector3, dir: Vector3, scale: float, knock: float) -> void:
	m.hurt(damage() * scale, { dir = dir, at = at, knock = knock, tower = true, color = TABLE[kind].color })


func _shoot_bolt(target: Monster) -> void:
	_cool = 1.0 / TABLE[kind].rate
	_punch = 1.0
	var from := _muzzle()
	var to := target.chest() + target.velocity * from.distance_to(target.chest()) / 46.0
	var s := arena.shoot(Shot.Look.BOLT, from, (to - from).normalized() * 46.0, 0.2, Color("ffe6a0"))
	s.pierce = level - 1
	s.on_hit = func(m: Actor, at: Vector3, d: Vector3) -> void:
		if m:
			_hit(m, at, d, 1.0, 1.2)
	Sfx.play(&"arrow", position)


func _lob(target: Monster) -> void:
	_cool = 1.0 / TABLE[kind].rate
	_punch = 1.6
	var from := _muzzle() + Vector3(0, 0.3, 0)
	var time := 1.15
	var to := target.position + target.velocity * time
	to = arena.terrain.at(to.x, to.z)
	var g := 20.0
	var v := (to - from) / time + Vector3(0, 0.5 * g * time, 0)
	var s := arena.shoot(Shot.Look.BOMB, from, v, 0.26, Color.WHITE)
	s.gravity = g
	s.life = 3.0
	s.on_hit = func(_m: Actor, at: Vector3, _d: Vector3) -> void:
		var r := 2.9 + 0.4 * level
		arena.fx.explode(at, r * 0.72)
		Sfx.play(&"boom", at)
		for m in arena.monsters_near(at, r):
			_hit(m, m.chest(), (m.chest() - at).normalized(), 1.0, 3.0)
	arena.fx.puff(from, 0.7, Color(0.9, 0.88, 0.86, 0.9), 5, 1.6, 1.2)
	arena.fx.flash_light(from, Color("ffb050"), 6.0, 0.12)
	Sfx.play(&"cannon", position)


func _pulse() -> void:
	_cool = 1.0 / TABLE[kind].rate
	_punch = 0.6
	var r := reach()
	arena.fx.ring(position, r, Color(0.65, 0.92, 1.0, 0.45), 0.55)
	for i in 8:
		var a := TAU * i / 8 + randf()
		arena.fx.bit(Fx.Cell.ICE, position + Vector3(0, TABLE[kind].tall * 0.8, 0), 0.5, 0.5, Color.WHITE, { velocity = Vector3(cos(a), 0.1, sin(a)) * r * 1.6, drag = 2.0, size_end = 0.2, spin = 3.0 })
	for m in arena.monsters_near(position, r):
		m.slow(1.3 + 0.35 * level)
		_hit(m, m.chest(), Vector3.ZERO, 1.0, 0.0)
	Sfx.play(&"frost", position)
