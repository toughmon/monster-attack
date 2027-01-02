extends SceneTree
## 규칙 시험. 화면 없이 돈다: godot --headless --fixed-fps 30 -s tests/rules.gd
## 오토로드를 쓰는 클래스는 이름으로 부를 수 없어서 실행 중에 불러온다.

var _pass := 0
var _fail := 0
var _save: Node
var _nav: Node
var _controls: Node


func _initialize() -> void:
	await process_frame
	_save = root.get_node(^"Save")
	_nav = root.get_node(^"Nav")
	_controls = root.get_node(^"Controls")
	_save.path = "user://test_rules.json"
	_save.sound = false
	for t: Callable in [_data, _save_file, _terrain, _monsters, _blocks, _player, _towers, _boons, _gate, _boss, _shots, _sounds, _shaders, _pause, _keyboard, _touch, _camera]:
		await t.call()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_save.path))
	print("RULES 통과 %d  실패 %d" % [_pass, _fail])
	quit(1 if _fail else 0)


func _ok(what: String, yes: bool) -> void:
	if yes:
		_pass += 1
	else:
		_fail += 1
		print("실패: ", what)


func _battle(stage := 0, hero := &"elf-archer") -> Node:
	_nav.stage_index = stage
	_save.hero = hero
	change_scene_to_file("res://game/battle.tscn")
	await process_frame
	await process_frame
	var a := current_scene
	a.set_process(false) # 시간은 시험이 직접 흘린다
	a.director.rest = 9999.0
	return a


func _run(a: Node, seconds: float) -> void:
	for i in int(seconds * 60):
		a.step(1.0 / 60.0)


func _spawn(a: Node, id: StringName, at: Vector3) -> Node:
	var m: Node = a.spawn(id, a.terrain.paths[1], a.terrain.at(at.x, at.z))
	m.phase = 1 # MARCH
	m.path_index = 4
	return m


func _data() -> void:
	var db: GDScript = load("res://core/db.gd")
	_ok("영웅 넷", db.HEROES.size() == 4)
	_ok("스테이지 넷", db.STAGES.size() == 4)
	for s: Resource in db.STAGES:
		_ok("%s 웨이브 7" % s.id, s.waves.size() == 7)
		_ok("%s 탑 자리 6" % s.id, s.pads.size() == 6)
		for p: PackedVector2Array in s.paths():
			_ok("%s 길이 성문에서 끝난다" % s.id, p[-1].distance_to(Vector2(0, 31)) < 0.1)
		for w: Resource in s.waves:
			for g: Resource in w.groups:
				_ok("%s의 %s" % [s.id, g.monster], db.monster(g.monster) != null and g.count > 0 and g.portal < 3)
	_ok("마지막 전장의 끝은 대장군", db.STAGES[3].waves[6].groups.any(func(g: Resource) -> bool: return g.monster == &"boss"))
	for m: Resource in db.MONSTERS:
		var model: StringName = &"slime" if m.id == &"slimelet" else m.id
		_ok("모델 %s" % model, ResourceLoader.exists("res://models/%s.glb" % model) and ResourceLoader.exists("res://models/%s.png" % model))
		if m.summon_count > 0:
			_ok("%s가 부르는 것" % m.id, db.monster(m.summon) != null)
		if m.split_count > 0:
			_ok("%s가 갈라지는 것" % m.id, db.monster(m.split) != null)


func _save_file() -> void:
	_save.reload()
	_save.gold = 100000
	_ok("강화한다", _save.level_up(&"mage") and _save.level(&"mage") == 2)
	_save.finish(&"grassland", 2, 50)
	_save.finish(&"grassland", 1, 50)
	_ok("별은 가장 좋은 기록", _save.stars(&"grassland") == 2)
	_ok("다음 전장이 열린다", _save.unlocked(1) and not _save.unlocked(2))
	_save.sensitivity = 1.7
	_save.write()
	_save.reload()
	_ok("다시 읽어도 같다", _save.level(&"mage") == 2 and is_equal_approx(_save.sensitivity, 1.7) and _save.stars(&"grassland") == 2)
	var f := FileAccess.open(_save.path, FileAccess.WRITE)
	f.store_string("{깨진 파일")
	f.close()
	_save.reload()
	_ok("깨진 저장은 새로 시작", _save.gold == 0 and _save.level(&"mage") == 1)
	f = FileAccess.open(_save.path, FileAccess.WRITE)
	f.store_string('{"gold":"많이","hero":7,"levels":{"mage":999,"없는영웅":3},"stars":[1],"sensitivity":null}')
	f.close()
	_save.reload()
	_ok("이상한 값은 고쳐 읽는다", _save.gold == 0 and _save.level(&"mage") == 20 and _save.sensitivity == 1.0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_save.path))
	_save.reload()


func _terrain() -> void:
	for i in 4:
		var a := await _battle(i)
		var t: Node = a.terrain
		for p: PackedVector2Array in t.paths:
			for k in p.size() - 1:
				for f: float in [0.0, 0.5]:
					var q := p[k].lerp(p[k + 1], f)
					_ok("전장 %d의 길은 놀이터 안" % i, t.inside(q.x, q.y) > -1.0 or k == 0)
					_ok("전장 %d의 길은 완만하다" % i, t.normal(q.x, q.y).y > 0.8)
		for pad: Node in a.towers:
			_ok("전장 %d의 탑은 길을 막지 않는다" % i, t.path_distance(Vector2(pad.position.x, pad.position.z)) > 3.8)
			_ok("전장 %d의 탑 자리는 놀이터 안" % i, t.inside(pad.position.x, pad.position.z) > 1.5)
		var out: Vector3 = t.clamp_inside(Vector3(90, 0, 0), 0.4)
		_ok("밖으로 못 나간다", t.inside(out.x, out.z) >= 0.3)


func _monsters() -> void:
	var a := await _battle()
	a.player.position = a.terrain.at(20, 20)
	var m := _spawn(a, &"goblin", Vector3(0, 0, -20))
	var left: float = m.distance_left()
	_run(a, 2.0)
	_ok("길을 따라 성문으로 간다", m.distance_left() < left - 6.0)
	_run(a, 14.0)
	_ok("성문을 친다", a.gate_hp < 100.0)
	m.hurt(9999.0, { dir = Vector3.FORWARD, at = m.chest() })
	_ok("죽는다", m.dead and a.kills == 1)
	_run(a, 1.5)
	_ok("주검이 사라진다", a.monsters.is_empty())
	_run(a, 2.0)
	_ok("마석이 날아온다", a.gems > 120)
	var s := _spawn(a, &"slime", Vector3(0, 0, -10))
	s.hurt(9999.0, { dir = Vector3.FORWARD, at = s.chest() })
	_ok("슬라임은 둘로 갈라진다", a.alive() == 2)
	for x: Node in a.monsters.duplicate():
		if not x.dead:
			x.hurt(9999.0, { dir = Vector3.FORWARD, at = x.chest() })
	_run(a, 1.5)
	# 겹쳐 놓아도 서로 밀어낸다
	var b := _spawn(a, &"orc", Vector3(0, 0, -10))
	var c := _spawn(a, &"orc", Vector3(0.1, 0, -10))
	_run(a, 1.5)
	_ok("서로 겹치지 않는다", b.position.distance_to(c.position) > 1.0)


func _blocks() -> void:
	var a := await _battle()
	a.player.position = a.terrain.at(20, 20)
	var m := _spawn(a, &"skeleton", Vector3(0, 0, -10))
	m.rotation.y = 0.0 # -z를 본다
	var hp: float = m.hp
	m.hurt(50.0, { dir = Vector3(0, 0, 1), at = m.chest(), knock = 0.0 })
	_ok("정면은 방패가 막는다", is_equal_approx(hp - m.hp, 15.0))
	hp = m.hp
	m.hurt(50.0, { dir = Vector3(0, 0, -1), at = m.chest(), knock = 0.0 })
	_ok("뒤에서는 다 들어간다", is_equal_approx(hp - m.hp, 50.0))
	hp = m.hp
	m.phase = 1
	m.hurt(50.0, { dir = Vector3(0, 0, 1), at = m.chest(), head = true, knock = 0.0 })
	_ok("머리는 못 막는다", is_equal_approx(hp - m.hp, 50.0))
	var g := _spawn(a, &"golem", Vector3(5, 0, -10))
	hp = g.hp
	g.hurt(100.0, { dir = Vector3.RIGHT, at = g.chest() })
	_ok("골렘은 장갑으로 줄인다", is_equal_approx(hp - g.hp, 45.0))
	hp = g.hp
	g.hurt(100.0, { dir = Vector3.RIGHT, at = g.chest(), pure = true })
	_ok("관통은 장갑을 무시한다", is_equal_approx(hp - g.hp, 100.0))


func _player() -> void:
	var a := await _battle()
	var p: Node = a.player
	p.hurt(50.0, Vector3.BACK)
	_ok("맞으면 깎인다", is_equal_approx(p.max_hp - p.hp, 50.0))
	p._dodge_t = 0.3
	var hp: float = p.hp
	p.hurt(50.0, Vector3.BACK)
	_ok("구르는 동안은 안 맞는다", p.hp == hp)
	p._dodge_t = 0.0
	_run(a, 8.0)
	_ok("쉬면 차오른다", p.hp > hp)
	p.hurt(9999.0, Vector3.BACK)
	_ok("쓰러진다", p.dead)
	_run(a, 6.2)
	_ok("다시 일어난다", not p.dead and p.hp == p.max_hp)
	for hero: StringName in [&"elf-archer", &"mage", &"dwarf-cannoneer", &"swordsman"]:
		a = await _battle(0, hero)
		p = a.player
		var far := 2.0 if hero == &"swordsman" else 5.0
		var m := _spawn(a, &"orc", p.position + Vector3(0, 0, -far))
		m.data = m.data.duplicate()
		m.data.aggro = 0.0
		m.data.speed = 0.0
		for act: String in ["_primary", "_skill", "_ult"]:
			m.hp = m.max_hp * 100.0
			m.position = a.terrain.at(p.position.x, p.position.z - far)
			m._shove = Vector3.ZERO
			var before: float = m.hp
			a.view.tick(0.016)
			p.kit._aim()
			p.kit.call(act)
			_run(a, 4.0)
			_ok("%s의 %s가 맞는다" % [hero, act], m.hp < before)


func _towers() -> void:
	var a := await _battle()
	a.gems = 1000
	var t: Node = a.towers[0]
	_ok("짓는다", t.build(1) and a.gems == 910 and t.level == 1)
	_ok("다른 종류로는 못 바꾼다", not t.build(2))
	_ok("강화한다", t.build(1) and t.build(1) and t.level == 3)
	_ok("3단계가 끝", not t.build(1))
	a.gems = 5
	_ok("모자라면 못 짓는다", not a.towers[1].build(1))
	a.gems = 1000
	a.player.position = a.terrain.at(22, 26)
	for k in 3:
		a = await _battle()
		a.gems = 1000
		a.player.position = a.terrain.at(22, 26)
		t = a.towers[0]
		t.build(k + 1)
		var m := _spawn(a, &"orc", t.position + Vector3(0, 0, -6))
		_run(a, 4.0)
		_ok("탑 %d가 쏘아 맞힌다" % (k + 1), m.hp < m.max_hp)


func _boons() -> void:
	var a := await _battle()
	var b: RefCounted = a.boons
	for i in 40:
		var ids: Array = b.offer(a.rng, false)
		_ok("서로 다른 셋", ids.size() == 3 and ids[0] != ids[1] and ids[1] != ids[2] and ids[0] != ids[2])
		_ok("멀쩡한 성문은 고치지 않는다", &"mend" not in ids)
		b.add(ids[0])
		if i > 12:
			break
	a = await _battle()
	a.offer_boons()
	_ok("고르는 동안 멈춘다", a.state == 1)
	var hp: float = a.player.max_hp
	a.take_boon(&"vigor")
	_ok("강철 몸", is_equal_approx(a.player.max_hp, hp * 1.25) and a.state == 0)
	a.gate_hp = 50.0
	a.take_boon(&"mend")
	_ok("성문 수리", a.gate_hp == 70.0)


func _gate() -> void:
	var a := await _battle()
	var result := []
	a.finished.connect(func(won: bool) -> void: result.append(won))
	a.hurt_gate(999.0, a.gate_point())
	_run(a, 3.0)
	_ok("성문이 무너지면 진다", result == [false])
	a = await _battle()
	result = []
	a.finished.connect(func(won: bool) -> void: result.append(won))
	a.director.wave = a.director.waves()
	a.director.resting = false
	_run(a, 4.0)
	_ok("마지막 웨이브를 비우면 이긴다", result == [true])


func _boss() -> void:
	var a := await _battle(3)
	var p: Node = a.player
	p.position = a.terrain.at(0, 0)
	p.max_hp = 1e9
	p.hp = 1e9
	var m := _spawn(a, &"boss", Vector3(0, 0, -6))
	for act: String in ["_sweep", "_shockwave", "_begin_dash", "_meteors"]:
		m._busy = 0.0
		m._rest = 99.0
		m.position = a.terrain.at(0, -6)
		p.position = a.terrain.at(0, 0)
		p.velocity = Vector3.ZERO
		m._face = Vector3.BACK
		var hp: float = p.hp
		m.call(act)
		_run(a, 3.2)
		_ok("대장군의 %s가 맞는다" % act, p.hp < hp)
	m._rest = 99.0
	m.hurt(m.max_hp * 0.5, { dir = Vector3.BACK, at = m.chest(), pure = true })
	m._busy = 0.0
	_run(a, 2.5)
	_ok("체력이 깎이면 졸개를 부른다", m.rage >= 1 and a.alive() > 3)
	m.hurt(1e9, { dir = Vector3.BACK, at = m.chest(), pure = true })
	_run(a, 0.1)
	_ok("대장군이 죽으면 졸개도 쓰러진다", a.alive() == 0)


func _shots() -> void:
	# 쏜 몬스터가 먼저 죽어 사라져도 탄은 탈 없이 끝난다
	var a := await _battle()
	var m := _spawn(a, &"dark-mage", a.player.position + Vector3(0, 0, -12))
	m._target = a.player.position
	m._act_dir = Vector3.BACK
	m._fire(0.0, 4.0, 0.24)
	m.hurt(1e6, { dir = Vector3.BACK, at = m.chest() })
	_run(a, 5.0)
	_ok("주인 잃은 탄도 끝난다", a.shots.is_empty())


func _sounds() -> void:
	var sfx := root.get_node(^"Sfx")
	var music := root.get_node(^"Music")
	# 코드가 부르는 이름은 모두 있고, 파일 수가 적어 둔 변형 수와 같다
	var call_name := RegEx.create_from_string("&\"(\\w+)\"")
	for folder: String in ["game", "hud", "ui"]:
		for file in DirAccess.get_files_at("res://" + folder):
			if not file.ends_with(".gd"):
				continue
			for line in FileAccess.get_file_as_string("res://%s/%s" % [folder, file]).split("\n"):
				if "Sfx.play(" in line:
					for m in call_name.search_all(line.get_slice("Sfx.play(", 1)):
						_ok("소리 %s (%s)" % [m.get_string(1), file], sfx.SOUNDS.has(StringName(m.get_string(1))))
	for hero: Resource in load("res://core/db.gd").HEROES:
		_ok("%s의 궁극기 소리" % hero.id, sfx.SOUNDS.has(StringName("ult_%s" % hero.id)))
	var files := Array(DirAccess.get_files_at("res://assets/audio")).filter(func(f: String) -> bool: return f.ends_with(".wav"))
	var want := 0
	for id: StringName in sfx.SOUNDS:
		want += sfx.SOUNDS[id][0]
		for i: int in sfx.SOUNDS[id][0]:
			_ok("%s_%d.wav" % [id, i + 1], "%s_%d.wav" % [id, i + 1] in files)
	_ok("남는 소리 파일이 없다", files.size() == want)
	for id: StringName in music.TRACKS:
		var s: AudioStream = load("res://assets/audio/music/%s.ogg" % id)
		_ok("곡 %s" % id, s != null and s.get_length() > music.TRACKS[id][1] + 20.0)
	# 상황에 맞는 곡이 나온다
	var a := await _battle(3)
	_run(a, 0.1)
	_ok("쉬는 동안은 잔잔한 곡", music.now == &"calm")
	a.director.rest = 0.0
	_run(a, 0.1)
	_ok("웨이브가 오면 그 전장의 곡", music.now == &"battle_lava")
	_spawn(a, &"boss", Vector3(0, 0, -10))
	_run(a, 0.1)
	_ok("우두머리가 나오면 우두머리 곡", music.now == &"boss")
	a.end(false)
	_run(a, 0.1)
	_ok("지면 패배 곡", music.now == &"lose")
	a = await _battle(0)
	await process_frame
	_ok("판을 떠나면 잔잔한 곡", music.now == &"calm")
	a.end(true)
	_ok("이기면 승리 곡", music.now == &"win")


## 빛을 더해 그리는 셰이더에 엔진의 안개가 켜져 있으면 투명한 곳까지 허옇게 떠서 네모난 판이 보인다.
func _shaders() -> void:
	for file in DirAccess.get_files_at("res://shaders"):
		if file.ends_with(".gdshader"):
			var code := FileAccess.get_file_as_string("res://shaders/" + file)
			if "blend_add" in code or "blend_premul_alpha" in code:
				_ok("%s는 안개를 끈다" % file, "fog_disabled" in code)


func _pause() -> void:
	var a := await _battle()
	_controls.active = true
	a.hud.open_pause()
	_ok("멈춘다", paused and not _controls.active)
	a.hud._resume()
	_ok("이어 한다", not paused and _controls.active)
	_controls.active = false


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _click(button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = Vector2(960, 540)
	Input.parse_input_event(e)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## 실제 키와 마우스 사건을 넣어 게임이 움직이는지 본다.
func _keyboard() -> void:
	_controls.touch = false
	var a := await _battle()
	a.set_process(true)
	var p: Node = a.player
	var at: Vector3 = p.position
	_key(KEY_W, true)
	await _frames(20)
	_key(KEY_W, false)
	_ok("W는 앞(-z)으로", p.position.z < at.z - 2.0 and absf(p.position.x - at.x) < 0.5)
	at = p.position
	_key(KEY_D, true)
	await _frames(20)
	_key(KEY_D, false)
	_ok("D는 오른쪽(+x)으로", p.position.x > at.x + 2.0)
	var yaw: float = p.yaw
	var e := InputEventMouseMotion.new()
	e.relative = Vector2(200, 0)
	Input.parse_input_event(e)
	await _frames(3)
	_ok("마우스를 오른쪽으로 밀면 오른쪽을 본다", p.yaw < yaw - 0.1)
	_click(MOUSE_BUTTON_LEFT, true)
	await _frames(12)
	_click(MOUSE_BUTTON_LEFT, false)
	_ok("왼쪽 클릭으로 쏜다", not a.shots.is_empty())
	_click(MOUSE_BUTTON_RIGHT, true)
	await _frames(12)
	_ok("오른쪽 클릭으로 확대", p.aiming and a.camera.fov < 58.0)
	_click(MOUSE_BUTTON_RIGHT, false)
	_key(KEY_SPACE, true)
	await _frames(4)
	_key(KEY_SPACE, false)
	_ok("Space로 뛴다", not p.grounded)
	await _frames(40)
	_key(KEY_SHIFT, true)
	await _frames(3)
	_key(KEY_SHIFT, false)
	_ok("Shift로 구른다", p.dodges == 1 and p.evading())
	await _frames(30)
	_key(KEY_Q, true)
	await _frames(2)
	_key(KEY_Q, false)
	_ok("Q로 스킬", p.skill_t > 0.0)
	p.ult = 100.0
	_key(KEY_R, true)
	await _frames(2)
	_key(KEY_R, false)
	_ok("R로 궁극기", p.ult < 50.0)
	p.position = a.towers[2].position + Vector3(0, 0, 2.0)
	await _frames(3)
	_key(KEY_1, true)
	await _frames(2)
	_key(KEY_1, false)
	_ok("1로 탑을 짓는다", a.towers[2].level == 1)
	a.gems = 500
	await _frames(2)
	_key(KEY_E, true)
	await _frames(2)
	_key(KEY_E, false)
	_ok("E로 강화한다", a.towers[2].level == 2)
	a.director.rest = 9.0
	_key(KEY_G, true)
	await _frames(3)
	_key(KEY_G, false)
	_ok("G로 일찍 부른다", a.director.wave == 1)
	a.offer_boons()
	await _frames(14)
	_key(KEY_2, true)
	await _frames(2)
	_key(KEY_2, false)
	_ok("2로 강화를 고른다", a.state == 0 and a.boons.taken().size() == 1)
	_key(KEY_ESCAPE, true)
	await _frames(2)
	_key(KEY_ESCAPE, false)
	_ok("Esc로 멈춘다", paused)
	await _frames(2)
	_key(KEY_ESCAPE, true)
	await _frames(2)
	_key(KEY_ESCAPE, false)
	_ok("Esc로 이어 한다", not paused)
	_controls.active = false


func _finger(index: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = root.get_final_transform() * at
	e.pressed = down
	Input.parse_input_event(e)


func _slide(index: int, at: Vector2, by: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = root.get_final_transform() * at
	e.relative = root.get_final_transform().basis_xform(by)
	Input.parse_input_event(e)


func _touch() -> void:
	_controls.touch = true
	var a := await _battle()
	a.set_process(true)
	await _frames(2)
	var p: Node = a.player
	var pad: Control = a.hud.touch_pad
	_ok("터치 판이 뜬다", pad != null)
	var z: float = p.position.z
	_finger(0, Vector2(250, 800), true)
	_slide(0, Vector2(250, 690), Vector2(0, -110))
	await _frames(20)
	_ok("조이스틱을 위로 밀면 앞으로", p.position.z < z - 2.0)
	# 조이스틱을 쥔 채 다른 손가락으로 쏘고 시점을 돌린다
	var fire: Vector2 = pad._center(&"fire")
	_finger(1, fire, true)
	await _frames(12)
	_ok("움직이며 쏜다", not a.shots.is_empty() and _controls.stick.length() > 0.5)
	var yaw: float = p.yaw
	_slide(1, fire + Vector2(80, 0), Vector2(80, 0))
	await _frames(3)
	_ok("사격 버튼을 민 만큼 돈다", p.yaw < yaw - 0.1)
	_finger(1, fire, false)
	_finger(0, Vector2(250, 690), false)
	await _frames(2)
	_ok("떼면 멈춘다", _controls.stick == Vector2.ZERO and not Input.is_action_pressed(&"fire"))
	_finger(2, pad._center(&"dodge"), true)
	await _frames(3)
	_finger(2, pad._center(&"dodge"), false)
	_ok("구르기 버튼", p.dodges == 1)
	p.position = a.towers[2].position + Vector3(0, 0, 2.0)
	a.gems = 500
	await _frames(12)
	var card: Control = a.hud.build._cards[0]
	_finger(3, card.get_global_rect().get_center(), true)
	_finger(3, card.get_global_rect().get_center(), false)
	await _frames(3)
	_ok("카드를 눌러 짓는다", a.towers[2].level == 1)
	_controls.active = false
	_controls.touch = false


## 바위를 등지고 서도 바위가 나를 가리지 않는다.
func _camera() -> void:
	var a := await _battle(2, &"swordsman")
	var p: Node = a.player
	a.pillars.clear()
	p.position = a.terrain.at(0, 0)
	p.yaw = 0.0
	p.pitch = 0.0
	a.view.follow(a)
	var open: float = a.view._far
	a.pillars.append(Vector4(1.0, 3.0, 0.8, 2.2))
	a.view.follow(a)
	_ok("바위에 막히면 당겨진다", a.view._far < open - 1.0)
	a.pillars[0].w = 0.6
	a.view.follow(a)
	_ok("낮은 덤불은 막지 않는다", is_equal_approx(a.view._far, open))
	a.pillars.clear()
	p.pitch = 0.7
	a.view.follow(a)
	_ok("올려다봐도 뒤통수에 붙지 않는다", a.view._far > 4.0)
