class_name Drops
extends RefCounted
## 몬스터가 떨어뜨리는 마석과 하트. 마석은 튀어 올랐다가 저절로 날아오고, 하트는 걸어가서 줍는다.

class Drop:
	var at := Vector3.ZERO
	var velocity := Vector3.ZERO
	var age := 0.0
	var worth := 1
	var heart := false


const _HOLD := 0.55
const _HEART_LIFE := 14.0

var arena: Arena

var _list: Array[Drop] = []


func _init(a: Arena) -> void:
	arena = a


func gems(at: Vector3, worth: int) -> void:
	var n := clampi(ceili(worth / 4.0), 1, 12)
	for i in n:
		var d := _add(at, 4.0)
		d.worth = worth / n + (1 if i < worth % n else 0)


func heart(at: Vector3) -> void:
	_add(at, 2.0).heart = true


func _add(at: Vector3, power: float) -> Drop:
	var d := Drop.new()
	d.at = at
	d.velocity = Vector3(randfn(0, 1), 0, randfn(0, 1)) * power * 0.5 + Vector3(0, randf_range(4, 7), 0)
	_list.append(d)
	return d


func tick(dt: float) -> void:
	var fx := arena.fx
	var goal := arena.player.chest()
	for i in range(_list.size() - 1, -1, -1):
		var d := _list[i]
		d.age += dt
		var near := d.at.distance_to(goal)
		var pull := (near < 4.0 if d.heart else d.age > _HOLD) and not arena.player.dead
		if pull:
			d.velocity = d.velocity.lerp((goal - d.at).normalized() * (14.0 + d.age * 10.0), minf(1.0, dt * 9.0))
		else:
			d.velocity.y -= 18.0 * dt
			d.velocity *= maxf(0.0, 1.0 - dt)
		d.at += d.velocity * dt
		var floor_y := arena.terrain.height(d.at.x, d.at.z) + 0.35
		if d.at.y < floor_y:
			d.at.y = floor_y
			d.velocity = Vector3(d.velocity.x * 0.5, absf(d.velocity.y) * 0.4, d.velocity.z * 0.5)
		if d.heart:
			var beat := 0.55 + 0.06 * sin(d.age * 8.0)
			fx.bit(Fx.Cell.GLOW, d.at, 1.2, 0.04, Color(1.0, 0.35, 0.45, 0.6), { glow = 1.0, size_end = 1.2 })
			fx.bit(Fx.Cell.HEART, d.at + Vector3(0, 0.1, 0), beat, 0.04, Color.WHITE, { turn = 0.0, size_end = beat, color_end = Color.WHITE })
		else:
			var s := 0.2 + d.worth * 0.012
			fx.bit(Fx.Cell.SHARD, d.at, s, 0.04, Color("b98cff"), { turn = d.age * 7.0, size_end = s, color_end = Color("b98cff") })
			fx.bit(Fx.Cell.GLOW, d.at, s * 3.2, 0.09, Color(0.65, 0.4, 1.0, 0.7), { glow = 1.0 })
		if near < 0.9 and pull:
			_take(d)
			_list.remove_at(i)
		elif d.heart and d.age > _HEART_LIFE:
			_list.remove_at(i)


func _take(d: Drop) -> void:
	if d.heart:
		arena.player.heal(arena.player.max_hp * 0.2)
		arena.fx.heal(arena.player.position)
		Sfx.play(&"heal")
		return
	arena.gems += d.worth
	arena.hud.gem_pop()
	Sfx.play(&"coin")
