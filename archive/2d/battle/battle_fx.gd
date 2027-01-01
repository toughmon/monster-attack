class_name BattleFx
extends Node2D
## 금방 사라지는 전투 효과. Tween이 아니라 전투 시간으로 흘러서
## 일시정지, 2배속, 궁극기 슬로모션이 모든 효과에 한꺼번에 걸린다.

## 화면을 흔들어 달라는 요청. power는 화면 너비에 대한 비율이다.
signal shaken(duration: float, power: float)

const _OVER := 3000


class Live:
	var node: Node2D
	var age := 0.0
	var duration := 1.0
	var step: Callable
	var done: Callable


var ground := Color.WHITE

var _live: Array[Live] = []


func tick(dt: float) -> void:
	var batch := _live
	_live = [] # done이 새로 만든 효과는 다음 프레임부터 흐른다
	var keep: Array[Live] = []
	for f in batch:
		f.age += dt
		if f.age < 0.0:
			keep.append(f)
			continue
		f.node.visible = true
		f.step.call(minf(1.0, f.age / f.duration))
		if f.age < f.duration:
			keep.append(f)
		else:
			if f.done:
				f.done.call()
			f.node.queue_free()
	keep.append_array(_live)
	_live = keep


## node를 duration 동안 살려 두고 매 프레임 step(0~1)을 부른다.
func run(node: Node2D, duration: float, step: Callable, done := Callable(), delay := 0.0) -> void:
	var f := Live.new()
	f.node = node
	f.age = -delay
	f.duration = duration
	f.step = step
	f.done = done
	_live.append(f)
	if delay > 0.0:
		node.visible = false
	else:
		step.call(0.0)


# ------------------------------------------------------------------ 재료


## 아틀라스의 그림. 발이나 중심처럼 그림마다 정해 둔 점이 원점이다.
func _art(id: StringName, at: Vector2, z: float, zoom := 1.0) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = Art.tex(id)
	s.centered = false
	s.offset = -Art.frame(id).pivot
	return _put(s, at, z, zoom)


func _shape(id: StringName, at: Vector2, z: float, tint := Color.WHITE) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = Art.shape(id)
	s.modulate = tint
	return _put(s, at, z, 1.0)


func _glow(at: Vector2, z: float, diameter: float, tint: Color) -> Sprite2D:
	var s := _shape(&"glow", at, z, tint)
	s.material = Art.additive
	s.scale = Vector2.ONE * diameter / 128.0
	return s


func _put(s: Sprite2D, at: Vector2, z: float, zoom: float) -> Sprite2D:
	s.position = at
	s.z_index = mini(int(z), RenderingServer.CANVAS_ITEM_Z_MAX)
	s.scale = Vector2.ONE * zoom
	add_child(s)
	return s


# ------------------------------------------------------------------ 타격


## 마법의 부드러운 빛. 물리 타격은 impact를 쓴다.
func spark(at: Vector2, tint: Color, count := 4, reach := 60.0) -> void:
	for i in count:
		var g := _glow(at, _OVER, 30.0, tint)
		var far := Vector2.from_angle(randf() * TAU) * randf_range(reach * 0.5, reach)
		var s := g.scale
		run(g, randf_range(0.2, 0.34), func(k: float) -> void:
			g.position = at + far * Ease.cubic_out(k)
			g.scale = s * (1.0 - k))


## 만화 같은 타격: 뾰족한 별이 터지고 때린 방향으로 선이 튄다.
func impact(at: Vector2, diameter: float, dir: float, tint := Color.WHITE) -> void:
	var star := _shape(&"impact", at, 3350, tint)
	star.rotation = randf() * TAU
	var s := diameter / 200.0
	run(star, 0.17, func(k: float) -> void:
		star.scale = Vector2.ONE * s * (0.5 + k * 2.3 if k < 0.3 else 1.2 * pow(1.0 - (k - 0.3) / 0.7, 0.6))
		star.modulate.a = (1.0 - k) * 4.0 if k > 0.75 else 1.0)
	for i in 4:
		var line := _shape(&"streak", at, 3349, Color("ffe9a0") if i % 2 else Color.WHITE)
		line.rotation = randf_range(-0.9, 0.9) + (PI if dir < 0.0 else 0.0)
		var far := Vector2.from_angle(line.rotation) * diameter * randf_range(0.5, 0.95)
		run(line, randf_range(0.14, 0.22), func(k: float) -> void:
			line.position = at + far * Ease.cubic_out(k)
			line.scale = Vector2(diameter / 170.0 * (1.0 - k * 0.6), diameter / 130.0 * (1.0 - k)))


## 칼이 지나간 자리. 어깨 위에서 바닥까지 초승달로 쓸어내린다.
## 옵션은 from, to(각도), ahead, drop(위치), time, flat(납작한 정도).
func slash_arc(v: UnitView, diameter: float, tint: Color, o := {}) -> void:
	var dir := -1.0 if v.mob else 1.0
	var from: float = o.get("from", -1.1)
	var to: float = o.get("to", 0.75)
	var flat: float = o.get("flat", 0.82)
	var box := Node2D.new()
	box.position = v.position + Vector2(dir * o.get("ahead", 44.0) * v.depth_scale, o.get("drop", 0.0) - v.mid)
	box.z_index = 160 + int(v.position.y)
	add_child(box)
	var arc := Sprite2D.new()
	arc.texture = Art.shape(&"slash")
	arc.modulate = tint
	box.add_child(arc)
	var s := diameter / 320.0 * v.depth_scale
	run(box, o.get("time", 0.2), func(k: float) -> void:
		var e := Ease.cubic_out(k)
		arc.rotation = lerpf(from, to, e)
		box.scale = Vector2(dir, flat) * s * (0.8 + e * 0.3)
		box.modulate.a = 1.0 if k < 0.45 else 1.0 - (k - 0.45) / 0.55)


func thrust(v: UnitView, tint: Color, count: int) -> void:
	var dir := -1.0 if v.mob else 1.0
	for i in count:
		var at := v.position + Vector2(0.0, -v.mid * 0.95 + (i - (count - 1) / 2.0) * 22.0)
		var line := _shape(&"streak", at, 160 + v.position.y, tint)
		var s := v.depth_scale
		run(line, 0.16, func(k: float) -> void:
			line.position.x = at.x + dir * lerpf(40.0, 125.0, Ease.cubic_out(k)) * s
			line.scale = Vector2(dir * 1.25 * (1.0 - k * 0.5), 1.1 * (1.0 - k)), Callable(), i * 0.03)


## 만화 연기. 흐려지지 않고 커지다가 오그라들며 사라진다.
## 옵션은 by(움직일 거리), time, z, delay, to(끝 색), alpha.
func puff(at: Vector2, diameter: float, tint: Color, o := {}) -> void:
	var by: Vector2 = o.get("by", Vector2(0, -24))
	var to: Color = o.get("to", tint)
	var alpha: float = o.get("alpha", 0.92)
	var p := _shape(&"puff", at, o.get("z", 99.0 + at.y), tint)
	var turn := randf() * TAU
	var spin := randf_range(-0.9, 0.9)
	run(p, o.get("time", 0.5), func(k: float) -> void:
		var e := Ease.cubic_out(k)
		p.position = at + by * e
		p.rotation = turn + spin * k
		p.scale = Vector2.ONE * diameter / 128.0 * (0.45 + e * 0.75) * (1.0 - (k - 0.55) / 0.45 if k > 0.55 else 1.0)
		p.modulate = Color(tint.lerp(to, k), alpha), Callable(), o.get("delay", 0.0))


## 발걸음, 착지, 무거운 타격에 이는 흙먼지.
func dust(at: Vector2, weight: float) -> void:
	for i in 3 if weight > 0.95 else 1:
		puff(at + Vector2(randf_range(-14, 14) * weight, -2), 24.0 * weight + 7.0, ground, {
			by = Vector2(randf_range(-26, 30), randf_range(-20, -8)) * weight, time = randf_range(0.35, 0.55), z = 101.0 + at.y,
		})


func debris(at: Vector2, count: int, tint: Color, power := 1.0) -> void:
	for i in count:
		var chip := _shape(&"chip", at, 3100 + at.y, tint)
		var v := Vector2(randf_range(-260, 260), randf_range(-520, -240)) * power
		var spin := randf_range(-12, 12)
		var s := randf_range(0.3, 0.75)
		var time := randf_range(0.55, 0.85)
		run(chip, time, func(k: float) -> void:
			var t := k * time
			chip.position = Vector2(at.x + v.x * t, minf(at.y + 12.0, at.y + v.y * t + 900.0 * t * t))
			chip.rotation = spin * t
			chip.scale = Vector2.ONE * s * ((1.0 - k) * 5.0 if k > 0.8 else 1.0))


## 섬광, 불, 연기, 돌, 그을음이 차례로 온다.
func explode(at: Vector2, r: float) -> void:
	var big := r > 150.0
	var u := r / 100.0
	var flash := _glow(at - Vector2(0, 40.0 * u), 3360, 420.0 * u, Color("fff0c0"))
	var fs := flash.scale
	run(flash, 0.14, func(k: float) -> void:
		flash.scale = fs * (0.6 + k * 0.6)
		flash.modulate.a = 1.0 - k)
	impact(at - Vector2(0, 36.0 * u), minf(260.0 * u, 440.0), 1.0) # 이보다 크면 폭발을 다 가린다
	var art := _art(&"fx-explosion", at - Vector2(0, 46.0 * u), 3340)
	art.rotation = randf_range(-0.2, 0.2)
	run(art, 0.34 if big else 0.22, func(k: float) -> void:
		art.scale = Vector2.ONE * 0.62 * u * lerpf(0.45, 1.12, Ease.quart_out(k))
		art.modulate.a = 1.0 if k < 0.55 else 1.0 - (k - 0.55) / 0.45)
	var tongues := 10 if big else 5
	for i in tongues:
		var out := Vector2.from_angle(TAU * i / tongues + randf_range(-0.3, 0.3))
		puff(at + Vector2(out.x * 18.0, out.y * 12.0 - 38.0) * u, randf_range(40, 66) * u, Color("ff8a1e") if i % 2 else Color("ffd23c"), {
			by = Vector2(out.x, out.y * 0.6) * randf_range(50, 105) * u - Vector2(0, 20.0 * u),
			time = randf_range(0.24, 0.38), z = 3345.0, delay = randf_range(0, 0.05), to = Color("e8481c"),
		})
	for i in 6 if big else 3: # 뒤늦게 피어오르는 잿빛 연기
		puff(at + Vector2(randf_range(-46, 46), -randf_range(10, 60)) * u, randf_range(38, 62) * u, Color("6e6672") if i % 2 else Color("8c8590"), {
			by = Vector2(randf_range(-40, 40), -randf_range(60, 120)) * u, time = randf_range(0.55, 0.85), z = 3325.0,
			delay = randf_range(0.12, 0.26), to = Color("b4aeb8"), alpha = 0.72,
		})
	debris(at - Vector2(0, 10), 12 if big else 4, Color("a58468"), 1.25 if big else 0.7)
	var mark := _shape(&"scorch", at + Vector2(0, 4), 2)
	mark.scale = Vector2(r * 2.1 / 200.0, r * 0.62 / 80.0)
	run(mark, 2.6 if big else 1.2, func(k: float) -> void: mark.modulate.a = 0.9 if k < 0.5 else 1.8 * (1.0 - k))


func _ring(at: Vector2, diameter: float, tint: Color) -> void:
	var ring := _shape(&"bubble", at, 20, tint)
	ring.material = Art.additive
	run(ring, 0.55, func(k: float) -> void:
		ring.scale = Vector2(1.0, 0.34) * diameter / 200.0 * Ease.cubic_out(k)
		ring.modulate.a = 1.0 - k)


## 보스가 힘을 모으거나 내려찍을 때 퍼지는 원.
func shockwave(at: Vector2, tint: Color) -> void:
	_ring(at, 1500.0, tint)
	shaken.emit(0.32, 0.012)


## 걷어차여 넘어지고, 구름 속으로 사라진다.
func die(v: UnitView) -> void:
	var dir := 1.0 if v.mob else -1.0
	var big := v.body_size.y > 190.0
	var feet := v.position.y
	var body := v.release(self)
	var mat: ShaderMaterial = body.material
	mat.set_shader_parameter(&"flash", Color.BLACK)
	var at := body.position
	var s := body.scale
	body.modulate.a = 1.0
	run(body, 0.5 if big else 0.36, func(k: float) -> void:
		body.position = at + Vector2(dir * 64.0 * Ease.cubic_out(k), -sin(minf(1.0, k * 1.15) * PI) * 46.0)
		body.rotation = dir * 1.25 * Ease.quad_in(k)
		body.scale = s * (1.0 - k * 0.12)
		mat.set_shader_parameter(&"tint", Color.WHITE if k > 0.7 else Color("ffc8b8")), func() -> void:
			var spot := at + Vector2(dir * 62.0, -26.0)
			for i in 9 if big else 5:
				puff(spot + Vector2(randf_range(-26, 26), randf_range(-16, 16)), (92.0 if big else 58.0) * randf_range(0.7, 1.15), Color("e9dcf4") if i % 2 else Color("c9b2dc"), {
					by = Vector2(randf_range(-54, 54), randf_range(-64, -12)), time = randf_range(0.4, 0.7), z = 150.0 + feet,
				})
			var soul := _glow(spot - Vector2(0, 10), 3300, 66.0, Color("b98cff"))
			run(soul, 0.7, func(k: float) -> void:
				soul.position = spot + Vector2(sin(k * 9.0) * 12.0, -10.0 - 110.0 * k)
				soul.modulate.a = 0.8 * (1.0 - k)))


## 튀어 오른 금화가 layer 좌표의 to까지 빨려 간다.
func coin(layer: Node, from: Vector2, to: Vector2, landed: Callable) -> void:
	var c := Sprite2D.new()
	c.texture = Art.tex(&"icon-coins")
	c.scale = Vector2.ONE * 0.36
	c.position = from
	layer.add_child(c)
	var top := from + Vector2(randf_range(-60, 60), -50)
	run(c, 0.7, func(k: float) -> void:
		if k < 0.3:
			c.position = Vector2(lerpf(from.x, top.x, k / 0.3), from.y - sin(k / 0.3 * PI * 0.5) * 50.0)
		else:
			c.position = top.lerp(to, Ease.cubic_in((k - 0.3) / 0.7)), landed)


# ------------------------------------------------------------------ 투사체


func shot(kind: StringName, duration: float, from: UnitView, to: UnitView) -> void:
	const Z := 3200.0
	var dir := -1.0 if from.mob else 1.0
	var start := from.position + Vector2(dir * 62.0 * from.depth_scale, -from.mid - 4.0)
	var s: Sprite2D
	var tail := Color.TRANSPARENT
	var arc := 0.0
	match kind:
		&"arrow":
			s = _art(&"fx-arrow", start, Z, 0.78)
			arc = 16.0
		&"cannon":
			s = _art(&"fx-cannonball", start, Z, 0.8)
			arc = 90.0
			impact(start + Vector2(26, 6), 120.0, 1.0)
			for i in 4:
				puff(start + Vector2(24, 6), randf_range(34, 54), Color("e8e2dc"), {
					by = Vector2(randf_range(20, 90), randf_range(-40, 14)), time = randf_range(0.35, 0.6), z = Z - 10.0,
				})
		&"fire", &"big_fire", &"flame":
			s = _art(&"fx-fireball", start, Z, { &"fire": 0.24, &"big_fire": 0.52, &"flame": 0.42 }[kind])
			_fireball(s, start, duration, to)
			return
		&"holy":
			s = _shape(&"orb", start, Z, Color("a8ffd0"))
			s.scale = Vector2.ONE * 0.52
			tail = Color("9affc8")
		&"dark":
			s = _shape(&"orb", start, Z, Color("b56cff"))
			s.scale = Vector2.ONE * 0.66
			tail = Color("8a3cff")
		_:
			s = _shape(&"orb", start, Z, Color("7dff6a"))
			s.scale = Vector2.ONE * 0.72
			tail = Color("4cff42")
	var aim := _aim(to)
	run(s, duration, func(k: float) -> void:
		var before := s.position
		s.position = start.lerp(aim.call(), k) - Vector2(0, sin(k * PI) * arc)
		if kind == &"arrow":
			s.rotation = (s.position - before).angle() if k > 0.0 else 0.0 if dir > 0.0 else PI
		elif tail.a > 0.0:
			s.rotation = k * 7.0
			_trail(s.position, Z - 1.0, s.scale.x * 110.0, tail))


## 과녁이 살아 있으면 따라가고, 죽으면 마지막 자리로 날아간다.
func _aim(to: UnitView) -> Callable:
	var last: Array[Vector2] = [to.position - Vector2(0, to.mid)]
	var ref: WeakRef = weakref(to) # 날아가는 사이에 과녁이 먼저 사라질 수 있다
	return func() -> Vector2:
		var v: UnitView = ref.get_ref()
		if v and not v.gone:
			last[0] = v.position - Vector2(0, v.mid)
		return last[0]


func _trail(at: Vector2, z: float, diameter: float, tint: Color) -> void:
	var g := _glow(at, z, diameter, tint)
	var s := g.scale
	run(g, 0.22, func(q: float) -> void:
		g.scale = s * (1.0 - q)
		g.modulate.a = 0.6 * (1.0 - q))


func _fireball(s: Sprite2D, start: Vector2, duration: float, to: UnitView) -> void:
	var zoom := s.scale.x
	var back := -signf(to.position.x - start.x)
	var aim := _aim(to)
	run(s, duration, func(k: float) -> void:
		var before := s.position
		s.position = start.lerp(aim.call(), k)
		if k <= 0.0 or k >= 1.0:
			return
		s.rotation = (s.position - before).angle() - 0.72 # 그림이 오른쪽 아래를 본다
		s.scale = Vector2(1.0 + sin(k * 60.0) * 0.09, 1.0 + cos(k * 47.0) * 0.09) * zoom
		if randf() < 0.55:
			puff(s.position + Vector2(back * 26.0 * zoom + randf_range(-8, 8), randf_range(-26, 26) * zoom), randf_range(60, 105) * zoom, Color("ffd84a") if randf() < 0.5 else Color("ff9a2a"), {
				by = Vector2(back * randf_range(10, 34), randf_range(-20, 10)), time = randf_range(0.14, 0.24), z = 3198.0, to = Color("ee4418"),
			}))


## 레인을 꿰뚫고 지나가는 화살.
func pierce(lane: int, x: float) -> void:
	var start := Vector2(x, Field.LANE_Y[lane] - 88.0 * Field.LANE_SCALE[lane])
	var end := Field.WIDTH + 80.0
	var arrow := _art(&"fx-arrow", start, 3300, 1.7)
	arrow.modulate = Color("d8ffc0")
	var wake := _glow(start, 3299, 60.0, Color("9dff70"))
	wake.centered = false
	wake.offset = Vector2(-128, -64)
	wake.scale = Vector2(520, 46) / 128.0
	var time := (Field.WIDTH - x) / 2200.0
	run(arrow, time, func(k: float) -> void: arrow.position.x = lerpf(x, end, k))
	run(wake, time + 0.15, func(k: float) -> void: wake.position.x = lerpf(x, end + 20.0, k))


# ------------------------------------------------------------------ 폭발


func blast(kind: StringName, x: float, lane: int, r: float) -> void:
	var s := Field.LANE_SCALE[lane]
	var at := Vector2(x, Field.LANE_Y[lane])
	match kind:
		&"fire":
			explode(at, (170.0 if r > 150.0 else 62.0) * s)
			if r > 150.0:
				shaken.emit(0.18, 0.005)
		&"cannon":
			explode(at, 78.0 * s)
			shaken.emit(0.07, 0.0022)
		&"whirl":
			_whirl(at, s)
		&"buckshot":
			_buckshot(at + Vector2(86, -78) * s, r)
		&"holy_sword":
			shaken.emit(0.28, 0.011)
			impact(at - Vector2(0, 30), 420.0, 1.0)
			_ring(at, 620.0, Color("ffe28a"))
			debris(at, 14, Color("e0c080"), 1.3)
			for i in 10:
				puff(at + Vector2(randf_range(-50, 50), 0), randf_range(50, 84), ground, {
					by = Vector2(randf_range(-170, 170), randf_range(-60, -10)), time = randf_range(0.5, 0.8),
				})
		&"meteor", &"giant_shell":
			explode(at, 300.0 if kind == &"meteor" else 240.0)
			_ring(at, r * 2.3, Color("ffa04a"))
			shaken.emit(0.42, 0.016)
			for i in 7:
				var flame := _art(&"fx-flame", at + Vector2(randf_range(-r, r) * 0.8, randf_range(-70, 70)), 140 + at.y)
				var zoom := randf_range(0.4, 0.8)
				run(flame, randf_range(0.7, 1.2), func(k: float) -> void:
					flame.scale = Vector2(1.0 + sin(k * 40.0) * 0.07, (1.0 - k * 0.7) * (1.0 + cos(k * 50.0) * 0.1)) * zoom
					flame.modulate.a = 1.0 - k * k, Callable(), randf_range(0.05, 0.25))


## 몸 둘레로 서로를 쫓는 칼날 두 개를 비스듬히 본 모습.
func _whirl(at: Vector2, s: float) -> void:
	var box := Node2D.new()
	box.position = at - Vector2(0, 58.0 * s)
	box.z_index = 160 + int(at.y)
	add_child(box)
	var blades: Array[Sprite2D] = []
	for tint: Color in [Color.WHITE, Color("ffe6a8")]:
		var b := Sprite2D.new()
		b.texture = Art.shape(&"slash")
		b.modulate = tint
		box.add_child(b)
		blades.append(b)
	run(box, 0.5, func(k: float) -> void:
		for i in 2:
			blades[i].rotation = i * PI + Ease.cubic_out(k) * 9.0
		box.scale = Vector2(1.0, 0.42) * lerpf(1.1, 2.15, Ease.cubic_out(k)) * s
		box.modulate.a = 1.0 if k < 0.55 else 1.0 - (k - 0.55) / 0.45)
	for i in 10:
		var out := Vector2.from_angle(TAU * i / 10.0)
		puff(at + out * Vector2(60, 18), 46.0, ground, { by = out * Vector2(130, 40) - Vector2(0, 14), time = randf_range(0.4, 0.6) })
	shaken.emit(0.12, 0.003)


func _buckshot(muzzle: Vector2, r: float) -> void:
	impact(muzzle, 300.0, 1.0)
	for i in 18:
		var shard := _shape(&"streak", muzzle, 3300, Color("ffd070") if i % 3 else Color.WHITE)
		shard.rotation = randf_range(-0.34, 0.34)
		var far := Vector2.from_angle(shard.rotation) * randf_range(r * 0.55, r)
		run(shard, randf_range(0.14, 0.26), func(k: float) -> void:
			shard.position = muzzle + far * k
			shard.scale = Vector2(0.9 * (1.0 - k * 0.5), 0.8 * (1.0 - k)))
	for i in 8:
		puff(muzzle, randf_range(50, 90), Color("f0e6dc"), {
			by = Vector2(randf_range(20, 200), randf_range(-70, 40)), time = randf_range(0.4, 0.75), z = 3190.0,
		})
	shaken.emit(0.15, 0.005)


## 하늘에서 떨어지는 커다란 것. 바닥에 그림자가 먼저 커진다.
func incoming(kind: StringName, x: float, lane: int, duration: float) -> void:
	var at := Vector2(x, Field.LANE_Y[lane])
	var mark := _shape(&"shadow", at, 3)
	run(mark, duration, func(k: float) -> void: mark.scale = Vector2(420, 120) / 128.0 * k)
	if kind == &"holy_sword":
		var sword := _art(&"fx-holy-sword", at, 180 + at.y, 1.15)
		var stay := duration + 0.75
		run(sword, stay, func(k: float) -> void:
			sword.position.y = at.y - 900.0 * (1.0 - Ease.cubic_in(minf(1.0, k * stay / duration)))
			sword.modulate.a = (1.0 - k) * 4.0 if k > 0.75 else 1.0)
		return
	var meteor := kind == &"meteor"
	var rock := _art(&"fx-meteor" if meteor else &"fx-cannonball", at, 3400, 1.5 if meteor else 4.2)
	var slant := 620.0 if meteor else -700.0
	run(rock, duration, func(k: float) -> void:
		rock.position = Vector2(x + slant * (1.0 - k), at.y - 60.0 - 860.0 * (1.0 - Ease.quad_in(k))))


func rain(duration: float) -> void:
	const COUNT := 150
	for i in COUNT:
		var at := Vector2(randf_range(420, 1700), Field.LANE_Y[i % 3] + randf_range(-14, 14))
		var arrow := _art(&"fx-arrow", at, 3100 + at.y, 0.85)
		arrow.rotation = 2.1
		run(arrow, 0.5, func(k: float) -> void:
			var up := 1.0 - minf(1.0, k / 0.5)
			arrow.position = at + Vector2(360, -620) * up
			arrow.modulate.a = (1.0 - k) / 0.3 if k > 0.7 else 1.0, Callable(), duration * i / COUNT)


# ------------------------------------------------------------------ 상태


func slash(v: UnitView) -> void:
	var s := _art(&"fx-shadow-slash", v.position + Vector2(randf_range(-20, 20), -v.mid), 3300)
	s.rotation = randf() * TAU
	run(s, 0.24, func(k: float) -> void:
		s.scale = Vector2.ONE * lerpf(0.4, 0.8, Ease.cubic_out(k))
		s.modulate.a = 1.0 - k * k)


func blink(from: Vector2, to: Vector2) -> void:
	for at: Vector2 in [from, to]:
		var g := _glow(at - Vector2(0, 70), 3200, 190.0, Color("8a4cff"))
		run(g, 0.32, func(k: float) -> void:
			g.scale = Vector2(1.0 - k * 0.6, 1.0 + k) * 190.0 / 128.0
			g.modulate.a = 1.0 - k)


func roots(v: UnitView, duration: float) -> void:
	var r := _art(&"fx-roots", v.position + Vector2(0, 8), 130 + v.position.y)
	var s := minf(0.62, 0.3 + v.body_size.x / 800.0)
	var ref: WeakRef = weakref(v)
	run(r, duration, func(k: float) -> void:
		var held: UnitView = ref.get_ref()
		r.visible = held != null and not held.gone
		r.scale = Vector2(1.0, 0.8 * (k / 0.06 if k < 0.06 else (1.0 - k) / 0.07 if k > 0.93 else 1.0)) * s)


## kind는 shield, heal, revive.
func buff(kind: StringName, v: UnitView) -> void:
	if kind == &"shield":
		spark(v.position - Vector2(0, v.mid), Color("8fd0ff"), 6, 80.0)
		return
	var big := kind == &"revive"
	var at := v.position + Vector2(0, 8)
	var b := _art(&"fx-resurrection" if big else &"fx-heal", at, 150 + v.position.y, 0.62 if big else 0.66)
	run(b, 1.1 if big else 0.7, func(k: float) -> void:
		b.position.y = at.y - (0.0 if big else 46.0 * k)
		b.modulate.a = k / 0.15 if k < 0.15 else (1.0 - k) / 0.4 if k > 0.6 else 1.0)


func zap(v: UnitView) -> void:
	var z := _art(&"fx-lightning", v.position + Vector2(0, 6), 200 + v.position.y, 0.62)
	run(z, 0.28, func(k: float) -> void: z.modulate.a = 1.0 if k < 0.2 or (k > 0.3 and k < 0.7) else 0.4 * (1.0 - k))
