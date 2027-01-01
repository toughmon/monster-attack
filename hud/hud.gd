class_name Hud
extends CanvasLayer
## 전투 화면 위에 얹는 모든 것. 전장(Arena)이 일어난 일을 함수로 알려 준다.

var arena: Arena
var root := Control.new()
var reticle := Reticle.new()
var marks: WorldMarks
var vitals: Vitals
var radar: Radar
var build: BuildMenu
var touch_pad: TouchPad

var _skill: SkillRing
var _ult: SkillRing
var _gems: Label
var _gem_icon: Sprite2D
var _gem_pop := 0.0
var _gate_bar: Bar
var _gate_text: Label
var _wave_text: Label
var _wave_sub: Label
var _wave_bar: Bar
var _boss_box := Control.new()
var _boss_bar: Bar
var _boss_lag: Bar
var _boss_name: Label
var _streak: Label
var _streak_pop := 0.0
var _blood := TextureRect.new()
var _pain := 0.0
var _down: Label
var _top := Control.new()
var _right := Control.new()
var _dialog: Control
var _keys: Control
## 이어 하기를 누른 Esc가 곧바로 다시 멈추지 않게 잠깐 무시한다.
var _deaf := 0.0
var _clock := 0.0


func setup(a: Arena) -> void:
	arena = a
	process_mode = Node.PROCESS_MODE_ALWAYS
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_blood.texture = Art.shape(&"vignette")
	_blood.stretch_mode = TextureRect.STRETCH_SCALE
	_blood.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_blood.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blood.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blood.modulate = Color(1, 0.05, 0.02, 0)
	root.add_child(_blood)
	marks = WorldMarks.new(a)
	root.add_child(marks)
	root.add_child(reticle)
	_build_top()
	_build_right()
	vitals = Vitals.new(a.player)
	root.add_child(vitals)
	build = BuildMenu.new(a)
	root.add_child(build)
	_down = Kit.label(root, Vector2.ZERO, "", { size = 52, bold = true, outline = 14 })
	_keys = _build_keys()
	root.add_child(_keys)
	if Controls.touch:
		touch_pad = TouchPad.new(a)
		root.add_child(touch_pad)
	root.resized.connect(_fit)
	a.finished.connect(_show_result)
	_fit()


func _build_top() -> void:
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_top)
	Kit.panel(_top, Vector2(0, 62), Vector2(640, 112))
	Kit.picture(_top, Vector2(-272, 60), Art.tex(&"icon-gate"), 66.0)
	_gate_bar = Bar.new(Vector2(30, 44), Vector2(500, 32), Color("ffb84a"))
	_top.add_child(_gate_bar)
	_gate_text = Kit.label(_top, Vector2(30, 43), "", { size = 22, outline = 8 })
	_wave_text = Kit.label(_top, Vector2(-218, 88), "", { size = 27, bold = true, align = -1, outline = 8, color = Kit.GOLD })
	_wave_sub = Kit.label(_top, Vector2(278, 88), "", { size = 23, align = 1, outline = 8 })
	_wave_bar = Bar.new(Vector2(0, 122), Vector2(560, 10), Color("b98cff"))
	_top.add_child(_wave_bar)
	_boss_box.position = Vector2(0, 170)
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.visible = false
	_top.add_child(_boss_box)
	_boss_lag = Bar.new(Vector2(0, 30), Vector2(880, 34), Color("fff0c0"))
	_boss_bar = Bar.new(Vector2(0, 30), Vector2(880, 34), Color("ff4a3a"))
	_boss_bar._edge.bg_color = Color(0, 0, 0, 0)
	_boss_box.add_child(_boss_lag)
	_boss_box.add_child(_boss_bar)
	_boss_name = Kit.label(_boss_box, Vector2(0, -8), "", { size = 32, bold = true, outline = 12 })


func _build_right() -> void:
	_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_right)
	var hero := arena.player.hero
	var keys := not Controls.touch
	_ult = SkillRing.new(82.0, Art.tex(hero.ult_icon), Color("ffc23a"), "R" if keys else "")
	_ult.position = Vector2(-200, -222)
	_skill = SkillRing.new(64.0, Art.tex(hero.skill_icon), Color("5ab8ff"), "Q" if keys else "")
	_skill.position = Vector2(-360, -186)
	_right.add_child(_ult)
	_right.add_child(_skill)
	_gem_icon = Kit.picture(root, Vector2(54, 54), Art.tex(&"icon-crystal"), 62.0)
	_gems = Kit.label(root, Vector2(98, 52), "", { size = 46, bold = true, align = -1, outline = 12, color = Color("d8b8ff") })
	radar = Radar.new(arena)
	root.add_child(radar)
	_streak = Kit.label(root, Vector2.ZERO, "", { size = 58, bold = true, outline = 16, align = 1, color = Color("ffcf4a") })


## 첫 웨이브 전까지 왼쪽에 조작법을 띄운다.
func _build_keys() -> Control:
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if Controls.touch:
		return box
	var rows: Array = [["W A S D", "이동"], ["마우스", "조준"], ["왼쪽 클릭", "공격"], ["오른쪽 클릭", "확대"], ["Shift", "구르기"], ["Space", "점프 (두 번)"], ["Q", "스킬"], ["R", "궁극기"], ["돌판 위 1 2 3", "탑 짓기"]]
	Kit.panel(box, Vector2(190, 226), Vector2(350, 436))
	for i in rows.size():
		Kit.label(box, Vector2(48, 46 + i * 45), rows[i][0], { size = 26, align = -1, color = Kit.GOLD })
		Kit.label(box, Vector2(336, 46 + i * 45), rows[i][1], { size = 26, align = 1 })
	return box


func _fit() -> void:
	var s := root.size
	var safe := Kit.safe_margins(get_viewport())
	_top.position = Vector2(s.x / 2, 0)
	_right.position = s - Vector2(safe.y, 0)
	vitals.position = Vector2(24 + safe.x, s.y - Vitals.SIZE.y - 18)
	build.position = Vector2(s.x / 2 - 400, s.y - 262)
	radar.position = Vector2(s.x - Radar.SIZE.x - 22 - safe.y, 22)
	_gem_icon.position.x = 54 + safe.x
	_gems.position.x = 98 + safe.x
	_down.position = Vector2(s.x / 2, s.y * 0.44)
	_keys.position = Vector2(8 + safe.x, s.y * 0.14)
	_streak.position = Vector2(s.x - 40 - safe.y, s.y * 0.40)
	if touch_pad:
		touch_pad.fit(s, safe)
		vitals.position = Vector2(s.x / 2 - 250, s.y - Vitals.SIZE.y + 6)
		vitals.scale = Vector2.ONE * 0.86
		build.position = Vector2(s.x / 2 - 490, s.y - 410)
		_right.visible = false


func tick(dt: float) -> void:
	_clock += dt
	_deaf -= dt
	if Controls.hit(&"pause") and _deaf <= 0.0 and arena.state == Arena.State.PLAY:
		open_pause()
		return
	var p := arena.player
	reticle.tick(dt, p)
	marks.tick(dt)
	vitals.tick(dt, arena)
	radar.tick()
	build.tick(dt)
	_skill.tick(dt, 1.0 - p.skill_t / p.kit.skill_time(), p.skill_t)
	_ult.tick(dt, p.ult / 100.0, 0.0)
	if touch_pad:
		touch_pad.tick(dt)
	_gem_pop *= exp(-dt * 10.0)
	_gem_icon.scale = Vector2.ONE * 0.71 * (1.0 + _gem_pop * 0.35)
	_put(_gems, str(arena.gems))
	_tick_top(dt)
	_keys.modulate.a = move_toward(_keys.modulate.a, 1.0 if arena.director.wave == 0 else 0.0, dt * 2.0)
	_keys.visible = _keys.modulate.a > 0.01
	_pain = maxf(0.0, _pain - dt * 1.6)
	var low := clampf(1.0 - p.hp / p.max_hp / 0.35, 0.0, 1.0) if not p.dead else 0.0
	_blood.modulate.a = clampf(_pain * 0.8 + low * (0.35 + 0.12 * sin(_clock * 6.0)), 0.0, 0.9)
	_streak_pop *= exp(-dt * 9.0)
	_streak.visible = p.streak >= 3
	if _streak.visible:
		_put(_streak, "%d 연속!" % p.streak)
		_streak.pivot_offset = Vector2(_streak.size.x, _streak.size.y / 2)
		_streak.scale = Vector2.ONE * (minf(1.0 + p.streak * 0.012, 1.5) + _streak_pop * 0.3)
		_streak.modulate.a = clampf(p.streak_t * 1.5, 0.0, 1.0)
	_put(_down, "쓰러졌다!  %d초 뒤 다시 일어납니다" % ceili(p.respawn) if p.dead and arena.state == Arena.State.PLAY else "")


func _tick_top(dt: float) -> void:
	var g := arena.gate_hp / Arena.GATE_MAX
	_gate_bar.value = lerpf(_gate_bar.value, g, minf(1.0, dt * 8.0))
	_gate_bar.color = Color("ff5040") if g < 0.35 else Color("ffb84a")
	_put(_gate_text, "성문 %d" % ceili(arena.gate_hp))
	var d := arena.director
	if d.resting:
		_put(_wave_text, "다음 웨이브 %d/%d" % [d.wave + 1, d.waves()])
		_put(_wave_sub, "%d초%s" % [ceili(maxf(0.0, d.rest)), "  [G] 바로 시작" if not Controls.touch else ""])
		_wave_bar.value = d.rest / (Director.FIRST_REST if d.wave == 0 else Director.REST)
	else:
		_put(_wave_text, "웨이브 %d/%d" % [d.wave, d.waves()])
		_put(_wave_sub, "남은 적 %d" % d.left())
		_wave_bar.value = float(d.left()) / maxf(1.0, d.total)
	var elites := arena.monsters.filter(func(m: Monster) -> bool: return m.data.elite and not m.dead)
	_boss_box.visible = not elites.is_empty()
	if _boss_box.visible:
		var m: Monster = elites[0]
		for e: Monster in elites: # 지금 겨눈 강적을 먼저 보여 준다
			if e == arena.player.kit.aim_target:
				m = e
		var k := m.hp / m.max_hp
		_boss_bar.value = k
		_boss_lag.value = maxf(k, lerpf(_boss_lag.value, k, minf(1.0, dt * 3.0)))
		_put(_boss_name, m.data.title + (" 외 %d" % (elites.size() - 1) if elites.size() > 1 else ""))


func _put(l: Label, text: String) -> void:
	if l.text != text:
		l.text = text


# ------------------------------------------------------------------ 전장이 알려 주는 일


func number(at: Vector3, amount: float, hard: bool, blocked: bool, color: Color, small: bool) -> void:
	marks.add(at, amount, hard, blocked, color, small)


func hit_mark(hard: bool, kill: bool) -> void:
	reticle.hit(hard, kill)


func hurt(amount: float, dir: Vector3) -> void:
	_pain = minf(1.0, _pain + 0.35 + amount * 1.5)
	reticle.hurt(dir)


func gem_pop() -> void:
	_gem_pop = 1.0


func on_kill(_m: Monster) -> void:
	_streak_pop = 1.0


func toast(text: String) -> void:
	Kit.toast(root, Vector2(root.size.x / 2, 300), text, 1.1)


func say_dodge() -> void:
	_flash_text("완벽 회피!", Vector2(root.size.x / 2, root.size.y * 0.62), 44, Color("8fe8ff"), 0.5)


func gate_hit(first: bool) -> void:
	if first:
		_flash_text("성문이 공격받고 있다!", Vector2(root.size.x / 2, 250), 46, Kit.RED, 1.2)


func announce_wave(wave: int, waves: int) -> void:
	var names := {}
	for g in arena.stage.waves[wave - 1].groups:
		var title := Db.monster(g.monster).title
		names[title] = names.get(title, 0) + g.count
	var parts: PackedStringArray = []
	for n: String in names:
		parts.append("%s %d" % [n, names[n]])
	_flash_text("마지막 웨이브" if wave == waves else "웨이브 %d" % wave, Vector2(root.size.x / 2, root.size.y * 0.27), 104, Kit.GOLD, 1.5)
	_flash_text(" · ".join(parts), Vector2(root.size.x / 2, root.size.y * 0.27 + 86), 34, Kit.CREAM, 1.5)


func announce_elite(m: Monster) -> void:
	_boss_lag.value = 1.0
	_flash_text("%s 등장!" % m.data.title, Vector2(root.size.x / 2, root.size.y * 0.40), 60, Color("ff7a6a"), 1.3)
	Sfx.play(&"boss" if m.boss else &"roar")


func _flash_text(text: String, at: Vector2, font: int, color: Color, hold: float) -> void:
	var l := Kit.label(root, at, text, { size = font, bold = true, outline = maxi(12, font / 5), color = color })
	l.pivot_offset = l.size / 2
	l.scale = Vector2.ONE * 1.6
	l.modulate.a = 0.0
	var t := l.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(l, ^"scale", Vector2.ONE, 0.2)
	t.parallel().tween_property(l, ^"modulate:a", 1.0, 0.12)
	t.tween_interval(hold)
	t.tween_property(l, ^"modulate:a", 0.0, 0.3)
	t.tween_callback(l.queue_free)


## 궁극기를 쓸 때 얼굴과 이름이 비스듬한 띠를 타고 지나간다.
func ult_cut(hero: HeroData) -> void:
	var band := Control.new()
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.position = Vector2(-1400, root.size.y * 0.5)
	band.rotation = -0.05
	root.add_child(band)
	var strip := Polygon2D.new()
	strip.polygon = [Vector2(-200, -95), Vector2(1180, -95), Vector2(1110, 95), Vector2(-200, 95)]
	strip.color = Color(hero.color.darkened(0.45), 0.88)
	band.add_child(strip)
	for y: float in [-95.0, 95.0]:
		var line := Line2D.new()
		line.points = [Vector2(-200, y), Vector2(1180 if y < 0 else 1110, y)]
		line.width = 7.0
		line.default_color = Color("ffe08a")
		band.add_child(line)
	Kit.picture(band, Vector2(230, -18), Art.tex(StringName("face-%s" % hero.id)), 250.0)
	Kit.label(band, Vector2(700, -4), hero.ult_title, { size = 96, bold = true, outline = 24 })
	var t := band.create_tween().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	t.tween_property(band, ^"position:x", 0.0, 0.22)
	t.tween_property(band, ^"position:x", 60.0, 0.5).set_trans(Tween.TRANS_LINEAR)
	t.tween_property(band, ^"position:x", root.size.x + 300.0, 0.2).set_ease(Tween.EASE_IN)
	t.tween_callback(band.queue_free)


# ------------------------------------------------------------------ 창


func pick_boon(ids: Array[StringName]) -> void:
	if ids.is_empty():
		arena.take_boon(&"mend")
		return
	var box := BoonPicker.new(ids, arena.boons)
	_dialog = box
	root.add_child(box)
	box.picked.connect(func(id: StringName) -> void:
		box.queue_free()
		_dialog = null
		arena.take_boon(id))


func open_pause() -> void:
	if _dialog:
		return
	Controls.active = false
	get_tree().paused = true
	_dialog = Dialogs.pause(_resume, _leave_to.bind(Nav.BATTLE), _leave_to.bind(Nav.STAGES))
	root.add_child(_dialog)


func _resume() -> void:
	_dialog.queue_free()
	_dialog = null
	get_tree().paused = false
	_deaf = 0.15
	Controls.active = true


func _leave_to(scene: String) -> void:
	get_tree().paused = false
	Nav.go(scene)


func _show_result(won: bool) -> void:
	Controls.active = false
	var stars := arena.stars() if won else 0
	var gold := arena.kills + (roundi(arena.stage.clear_gold * (0.55 + 0.15 * stars)) if won else arena.director.wave * 6)
	Save.finish(arena.stage.id, stars, gold)
	var next := Callable()
	if Nav.stage_index + 1 < Db.STAGES.size():
		next = func() -> void:
			Nav.stage_index += 1
			Nav.go(Nav.PARTY)
	_dialog = Dialogs.result(arena, won, stars, gold, _leave_to.bind(Nav.BATTLE), _leave_to.bind(Nav.STAGES), next)
	root.add_child(_dialog)


func _notification(what: int) -> void:
	if arena == null or arena.state == Arena.State.OVER:
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST or (what == NOTIFICATION_APPLICATION_PAUSED and arena.state == Arena.State.PLAY):
		if _dialog == null:
			open_pause()
		elif get_tree().paused:
			_resume()


func _unhandled_key_input(event: InputEvent) -> void:
	# 멈춘 동안은 Controls가 꺼져 있으므로 Esc를 직접 받는다
	if get_tree().paused and _dialog and event.is_action_pressed(&"pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_resume()
