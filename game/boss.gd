class_name Boss
extends Monster
## 마왕군 대장군. 성문으로 걸어가면서 플레이어에게 큰 기술을 쓴다.
## 기술마다 피하는 법이 다르다: 부채꼴은 뒤로, 충격파는 뛰어서, 돌진은 옆으로, 운석은 계속 움직여서.

const _RAGE_AT: Array[float] = [0.66, 0.33]
const _DASH := 25.0

var rage := 0

var _busy := 0.0
var _rest := 1.6
var _last := &""
var _dash_t := 0.0
var _wave_r := 0.0
var _wave_from := Vector3.ZERO
var _wave_hit := false
var _gate_t := 2.0
var _face := Vector3.BACK


func _march(dt: float, pace: float) -> void:
	_tick_wave(dt)
	if _dash_t > 0.0:
		_dash(dt)
		return
	if _busy > 0.0:
		_busy -= dt
		velocity = velocity.lerp(Vector3.ZERO, minf(1.0, dt * 7.0))
		turn_to(_face, 5.0, dt)
		return
	if rage < _RAGE_AT.size() and hp < max_hp * _RAGE_AT[rage]:
		_roar()
		return
	_rest -= dt
	var player := arena.player
	var gap := flat_to(player.position)
	if _rest <= 0.0 and not player.dead and gap.length() < 32.0:
		_pick(gap)
		return
	var gate := flat_to(arena.gate_point())
	if gate.length() < _GATE_RANGE + radius:
		velocity = velocity.lerp(Vector3.ZERO, minf(1.0, dt * 8.0))
		turn_to(gate, 4.0, dt)
		_gate_t -= dt
		if _gate_t <= 0.0:
			_gate_t = 3.6
			_smash_gate()
		return
	_walk(_path_dir(), dt, pace, Vector3.ZERO)


func _pick(gap: Vector3) -> void:
	var near := gap.length()
	var can: Array[StringName] = []
	if near < 7.5:
		can = [&"sweep", &"sweep", &"wave"]
	elif near < 17.0:
		can = [&"dash", &"wave", &"meteor"]
	else:
		can = [&"meteor", &"dash"]
	can.erase(_last)
	_last = can.pick_random()
	_face = gap.normalized()
	match _last:
		&"sweep":
			_sweep()
		&"wave":
			_shockwave()
		&"dash":
			_begin_dash()
		&"meteor":
			_meteors()
	_rest = [2.0, 1.45, 1.0][rage]


## 크게 휘두른다. 화가 나면 두 번 벤다.
func _sweep() -> void:
	var wind := [0.85, 0.75, 0.65][rage] as float
	var swings := 1 if rage == 0 else 2
	_busy = wind * swings + 0.5
	for i in swings:
		arena.after(wind * i, func() -> void:
			if dead:
				return
			_face = flat_to(arena.player.position).normalized()
			rotation.y = atan2(-_face.x, -_face.z)
			rig.play(&"swipe", Moves.TABLE[&"swipe"][-1][0] * wind / _BEAT)
			_warning = arena.fx.warn_cone(position, _face, 7.2, 1.15, wind)
			Sfx.play(&"charge", position))
		arena.after(wind * (i + 1), func() -> void:
			if dead:
				return
			arena.fx.slash(chest() - Vector3(0, 0.6, 0), global_basis, 7.4, Color(1.0, 0.35, 0.25), 0.12 - 0.3 * i, 0.3)
			arena.fx.puff(position + _face * 4.0, 1.0, Color(arena.fx.dust, 0.9), 8, 4.0, 0.6)
			arena.shake(0.55, position)
			Sfx.play(&"slash", position)
			var gap := flat_to(arena.player.position)
			if gap.length() < 7.4 and gap.normalized().dot(_face) > cos(1.15):
				arena.player.hurt(damage, _face, 11.0, 3.0))


## 땅을 찍어 고리 모양 충격파를 보낸다. 뛰면 피할 수 있다.
func _shockwave() -> void:
	_busy = 1.75
	rig.play(&"smash", Moves.TABLE[&"smash"][-1][0] * 1.05 / _BEAT)
	var at := position + _face * 3.2
	_warning = arena.fx.warn_circle(at, 4.0, 1.05)
	Sfx.play(&"charge", position)
	arena.after(1.05, func() -> void:
		if dead:
			return
		arena.fx.explode(at, 3.4, Color("ff5a3a"))
		arena.fx.debris(at, 16, Color("6a5a58"), 9.0, 0.28)
		arena.fx.ring(at, 22.0, Color(1.0, 0.45, 0.25, 1.0), 1.25)
		arena.shake(1.0, at)
		Sfx.play(&"bigboom", at)
		if flat_to_point(at, arena.player.position) < 4.0:
			arena.player.hurt(damage * 1.1, _face, 12.0, 7.0)
		_wave_r = 4.0
		_wave_from = at
		_wave_hit = false)


func _tick_wave(dt: float) -> void:
	if _wave_r <= 0.0:
		return
	_wave_r += 17.0 * dt
	for i in 5:
		var a := randf() * TAU
		var p := _wave_from + Vector3(cos(a), 0, sin(a)) * _wave_r
		if arena.terrain.inside(p.x, p.z) > 0.0:
			arena.fx.puff(arena.terrain.at(p.x, p.z) + Vector3(0, 0.2, 0), 0.8, Color(1.0, 0.6, 0.4, 0.85), 1, 1.0, 2.0)
	var player := arena.player
	if not _wave_hit and absf(flat_to_point(_wave_from, player.position) - _wave_r) < 0.7:
		_wave_hit = true
		if player.position.y < arena.terrain.height(player.position.x, player.position.z) + 0.45:
			player.hurt(damage * 0.7, (player.position - _wave_from).normalized(), 7.0, 6.0)
		else:
			arena.on_dodged()
	if _wave_r > 21.0:
		_wave_r = 0.0


func _begin_dash() -> void:
	var wind := [1.0, 0.85, 0.7][rage] as float
	var far := minf(flat_to(arena.player.position).length() + 5.0, 22.0)
	_busy = wind + 0.1
	_face = flat_to(arena.player.position).normalized()
	rig.play(&"lunge", Moves.TABLE[&"lunge"][-1][0] * wind / _BEAT)
	_warning = arena.fx.warn_line(position, _face, far, radius * 2.6, wind)
	Sfx.play(&"charge", position)
	arena.after(wind, func() -> void:
		if dead:
			return
		_busy = 0.0
		_dash_t = far / _DASH
		_act_hit = false
		Sfx.play(&"roar", position))


func _dash(dt: float) -> void:
	_dash_t -= dt
	velocity = _face * _DASH
	turn_to(_face, 30.0, dt)
	arena.fx.puff(position, 1.2, Color(arena.fx.dust, 0.9), 2, 1.6, 0.6)
	arena.fx.bit(Fx.Cell.GLOW, chest(), 5.0, 0.22, Color(1.0, 0.25, 0.15, 0.5), { glow = 1.0 })
	arena.shake(0.12, position)
	var player := arena.player
	if not _act_hit and flat_to(player.position).length() < radius + player.radius + 1.0 and player.position.y < position.y + 2.4:
		_act_hit = true
		player.hurt(damage * 1.2, _face, 15.0, 6.0)
	if _dash_t <= 0.0:
		_busy = 0.7
		velocity = Vector3.ZERO


## 플레이어가 갈 자리에 불덩이를 잇달아 떨군다.
func _meteors() -> void:
	var count := [4, 6, 9][rage] as int
	_busy = 1.3
	rig.play(&"raise")
	Sfx.play(&"charge", position)
	for i in count:
		arena.after(0.35 + i * 0.32, func() -> void:
			if dead:
				return
			var p := arena.player.position + arena.player.velocity * randf_range(0.2, 0.9) + Fx.scatter(1.3)
			var at := arena.terrain.at(p.x, p.z)
			arena.fx.warn_circle(at, 2.7, 1.05)
			var rock := arena.falling(&"meteor", at, Vector3(6, 24, -5), 0.6)
			rock.scale = Vector3.ONE * 0.55
			arena.fx.run(rock, 0.6, func(k: float) -> void:
				rock.position = at + Vector3(6, 24, -5) * (1.0 - k)
				arena.fx.bit(Fx.Cell.PUFF, rock.position, 1.3, 0.3, Color("ffb040"), { color_end = Color("c03010"), glow = 0.3, size_end = 0.1 }), 0.45)
			arena.after(1.05, func() -> void:
				arena.fx.explode(at, 2.7, Color("ff6a2a"))
				Sfx.play(&"boom", at)
				if flat_to_point(at, arena.player.position) < 2.7:
					arena.player.hurt(damage * 0.6, (arena.player.position - at).normalized(), 6.0, 4.0)))


## 체력이 깎일 때마다 울부짖고 졸개를 부른다.
func _roar() -> void:
	rage += 1
	_busy = 1.7
	_rest = 0.6
	_face = flat_to(arena.player.position).normalized()
	rig.play(&"roar")
	rig.material.set_shader_parameter(&"glow", 0.5 * rage)
	arena.hud.toast("대장군이 분노했다!")
	arena.after(0.45, func() -> void:
		if dead:
			return
		Sfx.play(&"roar", position)
		arena.shake(1.0, position)
		arena.fx.ring(position, 16.0, Color(1.0, 0.2, 0.15, 1.0), 0.8)
		var gap := flat_to(arena.player.position)
		if gap.length() < 9.0:
			arena.player.push(gap.normalized() * 14.0)
		for i in 2 + rage * 2:
			var at := position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / (2 + rage * 2)) * 4.0
			at = arena.terrain.clamp_inside(at, 0.5)
			arena.fx.vanish(at + Vector3(0, 0.6, 0), 1.2, data.color)
			var m := arena.spawn(&"skeleton" if i % 2 else &"goblin", path, arena.terrain.at(at.x, at.z))
			m.path_index = path_index)


func _smash_gate() -> void:
	_busy = 1.3
	_face = flat_to(arena.gate_point()).normalized()
	rig.play(&"smash", Moves.TABLE[&"smash"][-1][0] * 0.9 / _BEAT)
	arena.after(0.9, func() -> void:
		if not dead:
			arena.hurt_gate(data.gate_damage, chest() + facing() * 2.0))
