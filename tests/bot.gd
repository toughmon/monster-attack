class_name Bot
extends RefCounted
## 사람 대신 싸우는 시험용 선수. 사람처럼 도는 속도와 조준 오차에 한계가 있다.
## 키를 누르는 대신 같은 액션을 눌러서 게임이 실제로 겪는 길을 그대로 지난다.

var arena: Arena
## 1이면 보통 사람, 크면 더 정확하고 빨리 반응한다.
var skill := 1.0
var build := true

var _error := Vector2.ZERO
var _error_t := 0.0
var _side := 1.0
var _side_t := 0.0
var _held: Dictionary[StringName, bool] = {}
var _pick_t := 0.0


func _init(a: Arena, how_good := 1.0) -> void:
	arena = a
	skill = how_good


func stop() -> void:
	for a in _held:
		if _held[a]:
			Input.action_release(a)
	_held.clear()
	Controls.stick = Vector2.ZERO


func _hold(action: StringName, on: bool) -> void:
	if _held.get(action, false) != on:
		_held[action] = on
		if on:
			Input.action_press(action)
		else:
			Input.action_release(action)


func think(dt: float) -> void:
	if arena.state == Arena.State.PICK:
		_pick_t += dt
		if _pick_t > 0.4:
			_pick_t = 0.0
			_choose()
		return
	_pick_t = 0.0
	var p := arena.player
	if build:
		_build()
	var target := _target() if skill > 0.0 else null # 솜씨가 0이면 탑만 짓고 서 있는다
	if p.dead or target == null:
		_hold(&"fire", false)
		var home := arena.start_point() - p.position
		Controls.stick = _to_stick(home) if home.length() > 3.0 else Vector2.ZERO
		return
	_aim(target, dt)
	_move(target, dt)
	_evade()
	var near := arena.monsters_near(target.position, 5.0).size()
	_hold(&"skill", p.skill_t <= 0.0 and (near >= 2 or target.hp > 200.0) and _lined(target, 0.1))
	_hold(&"ult", p.ult >= 100.0 and (near >= 4 or target.data.elite))


func _choose() -> void:
	var box := arena.hud._dialog as BoonPicker
	if box == null:
		return
	var order: Array[StringName] = [&"power", &"rate", &"split", &"crit", &"corpse", &"chain", &"burn", &"pierce", &"mend", &"focus", &"mason", &"vigor"]
	var best := 0
	var rank := 99
	for i in box._ids.size():
		var r := order.find(box._ids[i])
		if r >= 0 and r < rank:
			rank = r
			best = i
	box._age = 1.0
	box._take(best)


func _build() -> void:
	var order: Array[int] = [0, 1, 2, 3, 4, 5]
	var kinds: Array[Tower.Kind] = [Tower.Kind.BALLISTA, Tower.Kind.MORTAR, Tower.Kind.FROST, Tower.Kind.BALLISTA, Tower.Kind.MORTAR, Tower.Kind.BALLISTA]
	for lv in Tower.MAX_LEVEL:
		for i in order:
			var t := arena.towers[i]
			if t.level == lv:
				var k := kinds[i] if t.kind == Tower.Kind.NONE else t.kind
				if arena.gems >= t.price(k):
					t.build(k)
				return


## 성문에 가까운 적과 나에게 가까운 적을 함께 따진다.
func _target() -> Monster:
	var p := arena.player
	var best: Monster
	var best_score := INF
	for m in arena.monsters:
		if m.dead or m.phase == Monster.Phase.EMERGE:
			continue
		var near := p.position.distance_to(m.position)
		var score := m.distance_left() * 0.8 + near * 1.2 - (6.0 if m == p.kit.aim_target else 0.0)
		if score < best_score:
			best_score = score
			best = m
	return best


func _aim(target: Monster, dt: float) -> void:
	var p := arena.player
	_error_t -= dt
	if _error_t <= 0.0:
		_error_t = randf_range(0.2, 0.5)
		_error = Vector2(randfn(0, 1), randfn(0, 1)) * 0.016 / skill
	var from := arena.camera.global_position
	var spot := target.chest() + Vector3(0, target.tall * 0.12, 0)
	spot += target.velocity * from.distance_to(spot) / 62.0
	var d := (spot - from).normalized()
	var yaw := atan2(-d.x, -d.z) + _error.x
	var pitch := asin(d.y) + _error.y
	var rate := 7.0 * skill * dt
	p.yaw = rotate_toward(p.yaw, yaw, rate)
	p.pitch = move_toward(p.pitch, clampf(pitch, -1.1, 1.0), rate)
	var reach: float = { &"elf-archer": 46.0, &"mage": 36.0, &"dwarf-cannoneer": 12.0, &"swordsman": 5.5 }[p.hero.id]
	_hold(&"fire", _lined(target, 0.06) and from.distance_to(spot) < reach + 4.0)


func _lined(target: Monster, within: float) -> bool:
	var d := (target.chest() - arena.camera.global_position).normalized()
	return d.angle_to(-arena.camera.global_basis.z) < within + target.radius / maxf(2.0, target.position.distance_to(arena.player.position))


func _move(target: Monster, dt: float) -> void:
	var p := arena.player
	_side_t -= dt
	if _side_t <= 0.0:
		_side_t = randf_range(0.7, 1.6)
		_side = -_side
	var gap := p.flat_to(target.position)
	var want: float = { &"elf-archer": 15.0, &"mage": 14.0, &"dwarf-cannoneer": 5.5, &"swordsman": 1.8 }[p.hero.id]
	var dir := gap.normalized() * clampf((gap.length() - want) * 0.5, -1.0, 1.0)
	dir += gap.normalized().rotated(Vector3.UP, PI / 2) * _side * 0.6
	Controls.stick = _to_stick(dir)


func _to_stick(dir: Vector3) -> Vector2:
	var d := dir.rotated(Vector3.UP, -arena.player.yaw).limit_length(1.0)
	return Vector2(d.x, d.z)


## 때리기 직전에 구른다. 가끔은 놓친다.
func _evade() -> void:
	var p := arena.player
	_hold(&"dodge", false)
	_hold(&"jump", false)
	if p.dodges == 0:
		return
	for m in arena.monsters:
		if m.dead or m.phase != Monster.Phase.WINDUP:
			continue
		if m.position.distance_to(p.position) < m.data.reach + 2.5 and m._t > m.data.windup - 0.16 and m._t - arena.get_process_delta_time() <= m.data.windup - 0.16 and randf() < 0.55 * skill:
			_hold(&"dodge", true)
			return
