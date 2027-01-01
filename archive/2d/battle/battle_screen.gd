extends Node2D
## 전투 화면. 규칙(Battle)을 일정한 걸음으로 돌리고, 쏟아진 사건을 그림과 소리로 바꾼다.

const _STEP := 1.0 / 60.0
const _SLOT_LIT_TIME := 4.0
## 이 시간 동안은 히트스톱이 다시 걸리지 않는다. 무리를 때릴 때 화면이 끊기지 않게 한다.
const _FREEZE_GAP := 0.3
## 유닛이 이보다 많으면 뼈대를 절반만 계산해 폰의 부담을 던다.
const _CROWD := 16

## 배속은 다음 판에도 이어진다.
static var _speed := 1

var _battle: Battle
var _stage: StageData
var _views: Dictionary[int, UnitView] = {}
var _selected: Ally
var _marker: Sprite2D
var _rings: Array[Sprite2D] = []
var _dome: Sprite2D
var _crystal: Sprite2D
var _gate_bar: Bar
var _portals: Array[Portal] = []

var _clock := 0.0
## 배치 칸이 밝게 켜져 있는 남은 시간.
var _slots_lit := 0.0
var _carry := 0.0
var _slow_motion := 0.0
## 타격이 꽂히도록 잠깐 멈추는 시간.
var _freeze := 0.0
var _freeze_gap := 0.0
var _paused := false
var _over := false
var _shake_t := 0.0
var _shake_time := 1.0
var _shake_power := 0.0
var _home := Vector2.ZERO
var _pause_dialog: Control

@onready var _ground: Node2D = $Field
@onready var _world: BattleWorld = $Field/World
@onready var _fx: BattleFx = $Field/Fx
@onready var _numbers: BattleNumbers = $Field/Numbers
@onready var _coins: CanvasLayer = $Coins
@onready var _hud: Hud = $Hud


func _ready() -> void:
	_stage = Db.STAGES[Nav.stage_index]
	var party: Array[Dictionary] = []
	for i in Save.party.size():
		party.append({ hero = Db.hero(Save.party[i]), level = Save.level(Save.party[i]), slot = Save.slots[i] })
	_battle = Battle.new(_stage, party, randi())
	_world.setup(_stage)
	_fx.ground = _stage.mood.dust
	_fx.shaken.connect(_shake)
	_numbers.z_index = 4000
	_build_field()
	for a in _battle.allies:
		_add_view(a)

	_hud.setup(_battle, _stage.title)
	_hud.hero_picked.connect(_select.bind(true))
	_hud.skill_pressed.connect(_use_skill)
	_hud.ult_pressed.connect(_use_ult)
	_hud.pause_pressed.connect(_open_pause)
	_hud.start_pressed.connect(_start)
	_hud.speed_pressed.connect(func() -> void:
		_speed = 2 if _speed == 1 else 1
		_hud.set_speed(_speed))
	_hud.set_speed(_speed)
	_select(_battle.heroes()[0], false)
	if Nav.stage_index == 0:
		_hud.show_placing_hint()
	get_viewport().size_changed.connect(_fit)
	_fit()


## 전장을 화면 너비에 맞춰 키운다. 앞 레인이 늘 카드 패널 바로 위에 오게 내린다.
func _fit() -> void:
	var view := get_viewport_rect().size
	var k := view.x / Field.WIDTH
	_home = Vector2(0, view.y - (Field.HEIGHT - Field.PANEL_Y) - Field.PANEL_Y * k)
	_ground.scale = Vector2.ONE * k
	_ground.position = _home
	_world.fit(-_home.y / k)


func _build_field() -> void:
	# 뒤 레인의 포털은 배경 그림에 이미 있다
	_add_portal(Vector2(1786, 556), Vector2(1.56, 2.02), true)
	_add_portal(Vector2(Field.SPAWN_X[1] + 36.0, Field.LANE_Y[1] + 16.0), Vector2.ONE, false)
	_add_portal(Vector2(Field.SPAWN_X[2] + 40.0, Field.LANE_Y[2] + 22.0), Vector2.ONE * 1.12, false)

	var pedestal := _sprite(Art.tex(&"pedestal"), Vector2(176, 868), 870)
	pedestal.centered = false
	pedestal.offset = -Art.frame(&"pedestal").pivot
	_crystal = _sprite(Art.shape(&"glow"), Vector2(184, 690), 871)
	_crystal.scale = Vector2(260, 300) / 128.0
	_crystal.material = Art.additive
	_gate_bar = Bar.new(Vector2(190, 820), Vector2(190, 34), Color("3fe0b8"))
	_gate_bar.z_index = 3900
	_ground.add_child(_gate_bar)
	_sprite(Art.tex(&"icon-shield"), Vector2(98, 820), 3901).scale = Vector2.ONE * 0.74

	_dome = _sprite(Art.tex(&"fx-sanctuary"), Vector2(560, 850), 2900)
	_dome.centered = false
	_dome.offset = -Art.frame(&"fx-sanctuary").pivot
	_dome.scale = Vector2(2.5, 1.7)
	_dome.visible = false
	for slot in Field.SLOT_X.size():
		var lane := Field.SLOT_LANE[slot]
		var ring := _sprite(Art.shape(&"bubble"), Vector2(Field.SLOT_X[slot], Field.LANE_Y[lane]), 4)
		ring.scale = Vector2(170, 52) / 200.0 * Field.LANE_SCALE[lane]
		_rings.append(ring)
	_marker = _sprite(Art.shape(&"bubble"), Vector2.ZERO, 5)
	_marker.modulate = Kit.GOLD


func _add_portal(at: Vector2, stretch: Vector2, painted: bool) -> void:
	var p := Portal.new(at, stretch, painted)
	_ground.add_child(p)
	_portals.append(p)


func _sprite(texture: Texture2D, at: Vector2, z: int) -> Sprite2D:
	var s := Kit.picture(_ground, at, texture)
	s.z_index = z
	return s


func _add_view(u: Body) -> UnitView:
	var v := UnitView.new(u, _stage.mood.light)
	v.stepped.connect(_fx.dust)
	v.struck.connect(_strike)
	_ground.add_child(v)
	_views[u.id] = v
	return v


# ------------------------------------------------------------------ 조작


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_toggle_pause()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			# 전화가 오거나 다른 앱으로 가면 멈춘다. 배치 시간은 원래 멈춰 있다
			if OS.has_feature("mobile") and _battle and _battle.phase != Battle.Phase.READY:
				_open_pause()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_toggle_pause()


func _unhandled_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and not _paused and not _over:
		var slot := _slot_at(_ground.get_global_transform().affine_inverse() * click.position)
		if slot >= 0:
			_tap_slot(slot)


## 칸 바닥이 아니라 서 있는 영웅의 가슴을 기준으로 가장 가까운 칸을 고른다.
func _slot_at(at: Vector2) -> int:
	var best := -1
	var best_far := 125.0
	for slot in Field.SLOT_X.size():
		var lane := Field.SLOT_LANE[slot]
		var chest := Vector2(Field.SLOT_X[slot], Field.LANE_Y[lane] - 62.0 * Field.LANE_SCALE[lane])
		var far := ((at - chest) * Vector2(1.25, 1.0)).length()
		if far < best_far:
			best = slot
			best_far = far
	return best


func _hero_in(slot: int) -> Ally:
	for h in _battle.heroes():
		if h.slot == slot:
			return h
	return null


func _select(hero: Ally, light_slots: bool) -> void:
	_selected = hero
	_hud.select(hero)
	if light_slots:
		_slots_lit = _SLOT_LIT_TIME


func _tap_slot(slot: int) -> void:
	Sfx.play(&"tap")
	var here := _hero_in(slot)
	if _slots_lit <= 0.0:
		if here:
			_select(here, true)
		return
	_slots_lit = 0.0
	if here == _selected:
		return
	_views[_selected.id].start_walk()
	if here:
		_views[here.id].start_walk()
	if not _battle.move_hero(_selected.id, slot):
		_hud.toast("쓰러진 영웅은 옮길 수 없어요" if _selected.dead else "잠시 후에 다시 옮길 수 있어요")
		return
	var slots: Array[int] = []
	for id in Save.party:
		for h in _battle.heroes():
			if h.hero.id == id:
				slots.append(h.slot)
	Save.set_slots(slots)


func _start() -> void:
	_hud.hide_hint()
	_slots_lit = 0.0
	_battle.start()


func _use_skill(hero: Ally) -> void:
	if _paused or _over:
		return
	if _battle.cast_skill(hero.id):
		Sfx.play(&"skill")
		_hud.hide_hint()
	elif _battle.skill_ready(hero):
		_hud.toast("다친 아군이 없어요" if hero.hero.id == &"priestess" else "닿는 적이 없어요")


func _use_ult() -> void:
	if _paused or _over or _battle.ult < 100.0:
		return
	if _selected.dead:
		_hud.toast("쓰러진 영웅은 궁극기를 쓸 수 없어요. 다른 영웅을 선택하세요")
	elif not _battle.cast_ult(_selected.id):
		_hud.toast("지금은 쓸 수 없어요")


# ------------------------------------------------------------------ 흐름


func _process(delta: float) -> void:
	var real := minf(delta, 0.05)
	_clock += real
	_slow_motion -= real
	_freeze -= real
	_freeze_gap -= real
	_slots_lit -= real
	var pace := float(_speed)
	if _paused:
		pace = 0.0
	elif _slow_motion > 0.0:
		pace = 0.25
	elif _freeze > 0.0:
		pace *= 0.06
	var dt := real * pace
	_carry += dt
	while _carry >= _STEP:
		_carry -= _STEP
		_battle.step(_STEP)
	var events := _battle.events
	_battle.events = []
	for e in events:
		_handle(e)
	for id: int in _views.keys():
		var v := _views[id]
		v.tick(dt, _views.size() > _CROWD)
		if v.ally and v.ally.dead and not v.ally.hero: # 곰은 시간이 다 되면 사라진다
			_fx.puff(v.position - Vector2(0, 50), 120.0, Color("c8e0a0"))
			v.queue_free()
			_views.erase(id)
	_fx.tick(dt)
	_numbers.tick(dt)
	_tick_field(dt)
	_world.tick(0.0 if _paused else real)
	_hud.tick(real, _selected)
	_tick_shake(real)


func _tick_field(dt: float) -> void:
	var b := _battle
	var v := _views[_selected.id]
	_marker.position = v.position
	_marker.scale = Vector2(150.0 + sin(_clock * 5.0) * 8.0, 46.0) / 200.0 * v.depth_scale
	for slot in _rings.size():
		var ring := _rings[slot]
		ring.visible = _slots_lit > 0.0 or b.phase == Battle.Phase.READY
		if _slots_lit > 0.0:
			ring.modulate = Color(Color("6fb4ff") if _hero_in(slot) else Color("8dff7a"), 0.75 + sin(_clock * 8.0) * 0.25)
		else:
			ring.modulate = Color(1, 1, 1, 0.35)
	_dome.visible = b.sanctuary > 0.0
	_dome.modulate.a = minf(0.42, b.sanctuary) + sin(_clock * 4.0) * 0.05
	_crystal.modulate = Color(0.29, 0.72, 1.0, 0.28 + sin(_clock * 2.0) * 0.1)
	_gate_bar.value = float(b.gate) / Battle.GATE_MAX
	_gate_bar.color = Color("ffe28a") if b.sanctuary > 0.0 else Color("f0503c") if b.gate <= 6 else Color("3fe0b8")
	var forecast := b.forecast()
	var announce := b.phase == Battle.Phase.READY or b.phase == Battle.Phase.REST
	for lane in _portals.size():
		_portals[lane].tick(maxf(dt, get_process_delta_time() if announce else 0.0), forecast[lane], announce)


func _shake(duration: float, power: float) -> void:
	if power < _shake_power and _shake_t > 0.0:
		return
	_shake_t = duration
	_shake_time = duration
	_shake_power = power


func _tick_shake(real: float) -> void:
	_shake_t -= real
	var k := maxf(0.0, _shake_t / _shake_time)
	_ground.position = _home + Vector2(randf_range(-1, 1), randf_range(-0.6, 0.6)) * _shake_power * Field.WIDTH * sqrt(k)


func _hit_stop(duration: float) -> void:
	if _freeze_gap <= 0.0:
		_freeze = duration
		_freeze_gap = _FREEZE_GAP


# ------------------------------------------------------------------ 사건


func _handle(e: Dictionary) -> void:
	var v: UnitView = _views.get(e.get("id", 0))
	match e.t:
		&"spawn":
			for m in _battle.mobs:
				if m.id == e.id:
					v = _add_view(m)
					_fx.spark(v.position - Vector2(0, 70), Color("b070ff"), 5, 80.0)
		&"pose":
			if v:
				v.pose(e.pose)
		&"shot":
			if e.from in _views and e.to in _views:
				_fx.shot(e.kind, e.dur, _views[e.from], _views[e.to])
			if e.kind == &"arrow":
				Sfx.play(&"arrow")
		&"hit":
			_show_hit(e, v)
		&"blast":
			_fx.blast(e.fx, e.x, e.lane, e.r)
			if e.r > 150.0:
				_hit_stop(0.06 if e.fx in [&"fire", &"whirl", &"buckshot"] else 0.11)
			Sfx.play(&"bigboom" if e.fx in [&"meteor", &"giant_shell", &"holy_sword"] else &"boom")
		&"incoming":
			_fx.incoming(e.fx, e.x, e.lane, e.dur)
		&"pierce":
			_fx.pierce(e.lane, e.x)
		&"blink":
			var to: UnitView = _views.get(e.to)
			if v and to:
				var spot := to.position + Vector2(-90.0 * to.depth_scale, -40.0 if to.mob.data.fly else 0.0)
				_fx.blink(v.position, spot)
				v.blink(spot)
				_fx.slash(to)
		&"slash":
			if v:
				_fx.slash(v)
			Sfx.play(&"hit")
		&"rain":
			_fx.rain(e.dur)
		&"roots":
			if v:
				_fx.roots(v, e.dur)
		&"buff":
			Sfx.play(&"heal")
			if e.fx == &"revive":
				for h in _battle.heroes():
					_fx.buff(&"revive", _views[h.id])
			elif e.fx != &"sanctuary" and v:
				_fx.buff(e.fx, v)
		&"summon":
			var bear := _battle.find_ally(e.id)
			if bear:
				v = _add_view(bear)
				_fx.spark(v.position - Vector2(0, 50), Color("a8e060"), 10, 110.0)
		&"zap":
			if v:
				_fx.zap(v)
		&"die":
			_show_death(e, v)
		&"down":
			if v and v.ally.hero:
				Sfx.play(&"down")
		&"revive":
			if v:
				_fx.buff(&"heal", v)
		&"gate":
			if e.blocked:
				_fx.spark(Vector2(Field.GATE_X[e.lane] - 40.0, Field.LANE_Y[e.lane] - 80.0), Color("ffe28a"), 6, 90.0)
			else:
				_hud.alarm()
				_shake(0.11, 0.005)
				Sfx.play(&"gate")
		&"wave":
			_hud.banner("웨이브 %d" % (e.index + 1), "마지막 웨이브!" if e.index + 1 == _battle.wave_count() else "")
			Sfx.play(&"wave")
			if Nav.stage_index == 0 and e.index == 0 and Save.first_time(&"skill"):
				get_tree().create_timer(4.5).timeout.connect(func() -> void:
					if not _over:
						_hud.show_skill_hint())
		&"ult":
			_slow_motion = 0.5
			_hud.cut_in(_battle.find_ally(e.id).hero)
			Sfx.play(&"ult")
		&"boss":
			if v:
				_show_boss(e.what, v)
		&"end":
			_over = true
			get_tree().create_timer(1.1 if e.won else 0.7).timeout.connect(_show_result.bind(e.won))


func _show_hit(e: Dictionary, v: UnitView) -> void:
	var above := v.mid * 1.5 if v else 200.0 if e.fly else 110.0
	_numbers.pop(Vector2(v.position.x if v else e.x, Field.LANE_Y[e.lane] - above), e.amount, e.kind, e.weak)
	if v == null or e.kind == &"heal" or e.kind == &"shield":
		return
	v.hit(e.amount > v.unit.max_hp * 0.05)
	if e.quiet:
		return
	var on_mob: bool = e.kind == &"mob"
	var big: bool = e.weak or e.amount > v.unit.max_hp * 0.2
	var dir := 1.0 if on_mob else -1.0
	_fx.impact(v.position + Vector2(-dir * 16.0, randf_range(-18, 18) - v.mid), 132.0 if big else 78.0, dir, Color.WHITE if on_mob else Color("ffc0b0"))
	if big and on_mob:
		_hit_stop(0.05)
	Sfx.play(&"hit")


func _show_death(e: Dictionary, v: UnitView) -> void:
	var gold: int = e.gold
	if v == null:
		_hud.add_gold(gold)
		return
	var from := _ground.get_global_transform() * (v.position - Vector2(0, v.mid))
	_fx.coin(_coins, from, _hud.coin_target(), func() -> void:
		_hud.add_gold(gold)
		Sfx.play(&"coin"))
	_fx.die(v)
	_views.erase(e.id)


## 무기가 나가는 순간의 궤적. 저마다 싸우는 방식에 맞춘다.
func _strike(v: UnitView, pose: StringName) -> void:
	var dir := -1.0 if v.mob else 1.0
	var ahead := v.position + Vector2(dir * 104.0 * v.depth_scale, 0.0)
	var who := v.mob.data.id if v.mob else v.ally.hero.id if v.ally.hero else &"bear"
	match who:
		&"swordsman":
			if pose == &"attack":
				_fx.slash_arc(v, 270.0, Color("fff6d8"), { from = -1.5, to = 0.9 })
		&"skeleton":
			_fx.slash_arc(v, 200.0, Color("f0e4d0"))
		&"shadow-knight":
			_fx.slash_arc(v, 320.0, Color("b9a0ff"), { time = 0.24 })
		&"boss":
			_fx.slash_arc(v, 640.0, Color("ff4a30"), { from = -1.5, to = 1.0, ahead = 90.0, drop = 50.0, time = 0.3 })
			_fx.debris(v.position - Vector2(190, 0), 8, Color("6a4a48"), 1.1)
			_shake(0.16, 0.006)
		&"assassin":
			_fx.thrust(v, Color("e0c8ff"), 2)
		&"goblin":
			_fx.thrust(v, Color("f0ffe0"), 1)
		&"harpy":
			for i in 3:
				_fx.slash_arc(v, 120.0, Color.WHITE, { ahead = 60.0, drop = (i - 1) * 18.0, from = -0.9, to = 0.6, time = 0.16 })
		&"paladin":
			_fx.impact(ahead - Vector2(0, v.mid), 130.0, 1.0, Color("fff0c0"))
		&"orc", &"golem":
			_fx.slash_arc(v, 290.0 if who == &"orc" else 320.0, Color("ffe8c8"), { from = -1.7, to = 0.9, time = 0.22 })
			for i in 4:
				_fx.dust(ahead, 1.1)
			_fx.debris(ahead, 4, _stage.mood.dust, 0.6)
			_shake(0.08, 0.002)
		&"bear":
			_fx.slash_arc(v, 190.0, Color("ffe0b0"), { from = -1.2, to = 0.7 })
		&"druid":
			if pose == &"attack":
				_fx.slash_arc(v, 330.0, Color("b8e070"), { ahead = 110.0, flat = 0.5, time = 0.24 })


func _show_boss(what: StringName, v: UnitView) -> void:
	match what:
		&"windup":
			_fx.shockwave(v.position, Color("ff3020"))
			Sfx.play(&"roar")
		&"slam":
			_fx.shockwave(Vector2(Field.GATE_X[1], Field.LANE_Y[1]), Color("ff5030"))
			Sfx.play(&"bigboom")
		&"stagger":
			_hud.banner("저지 성공!", "대장군이 비틀거립니다")
			Sfx.play(&"level")
		&"enrage":
			_fx.shockwave(v.position, Color("ff1010"))
			_hud.flash(Color(0.5, 0.0, 0.0, 0.7))
			_hud.banner("대장군 분노!", "공격이 빨라집니다")
			Sfx.play(&"roar")


# ------------------------------------------------------------------ 창


func _toggle_pause() -> void:
	if is_instance_valid(_pause_dialog):
		_resume()
	else:
		_open_pause()


func _open_pause() -> void:
	if _paused or _over:
		return
	_paused = true
	var d := _hud.open_dialog(Vector2(620, 640))
	_pause_dialog = d
	Kit.label(d, Vector2(0, -240), "일시정지", { size = 64, bold = true })
	_dialog_button(d, Vector2(0, -90), Vector2(460, 120), "계속하기", &"btn-green", _resume)
	_dialog_button(d, Vector2(0, 55), Vector2(460, 120), "다시 시작", &"btn-blue", Nav.go.bind(Nav.BATTLE))
	_dialog_button(d, Vector2(0, 200), Vector2(460, 120), "나가기", &"panel", Nav.go.bind(Nav.STAGES))


func _resume() -> void:
	_paused = false
	_pause_dialog.get_parent().queue_free()
	_pause_dialog = null


func _dialog_button(d: Control, at: Vector2, dimensions: Vector2, text: String, skin: StringName, action: Callable) -> void:
	var b := TapButton.new(at, dimensions, text, skin, 46)
	b.pressed.connect(action)
	d.add_child(b)


func _show_result(won: bool) -> void:
	var b := _battle
	# 져도 처치한 몫은 받는다. 막힌 스테이지가 막다른 길이 되지 않게 한다
	var gold := b.gold + (_stage.clear_gold if won else 0)
	var first := won and Save.stars(_stage.id) == 0
	var next := Nav.stage_index + 1 if won and Nav.stage_index + 1 < Db.STAGES.size() else -1
	Save.finish(_stage.id, b.stars(), gold)
	Sfx.play(&"win" if won else &"lose")

	var d := _hud.open_dialog(Vector2(860, 720))
	Kit.label(d, Vector2(0, -270), "성문을 지켜냈다!" if won else "성문이 무너졌다…", { size = 76, bold = true, outline = 20, color = Kit.GOLD if won else Kit.RED })
	if won:
		for i in 3:
			_show_star(d, i, i < b.stars())
	else:
		Kit.label(d, Vector2(0, -135), _advice(), { size = 34, wrap = 720.0 })
	Kit.picture(d, Vector2(-90, 16), Art.tex(&"icon-coins")).scale = Vector2.ONE * 0.8
	Kit.label(d, Vector2(-40, 13), "+%s" % Kit.comma(gold), { size = 52, bold = true, align = -1 })
	Kit.label(d, Vector2(0, 82), "웨이브 %d/%d   처치 %d   남은 성문 %d" % [b.wave + 1, b.wave_count(), b.kills, b.gate], { size = 30 })
	_dialog_button(d, Vector2(-205, 230), Vector2(370, 120), "다시 하기" if won else "재도전", &"btn-blue", Nav.go.bind(Nav.PARTY))
	if next >= 0:
		_dialog_button(d, Vector2(205, 230), Vector2(370, 120), "다음 성문", &"btn-gold", func() -> void:
			Nav.stage_index = next
			Nav.go(Nav.PARTY))
	else:
		_dialog_button(d, Vector2(205, 230), Vector2(370, 120), "스테이지", &"panel", Nav.go.bind(Nav.STAGES))
	if first and next >= 0:
		Kit.toast(d, Vector2(0, -420), "%s 개방!" % Db.STAGES[next].title, 1.8)


func _show_star(d: Control, index: int, lit: bool) -> void:
	var s := Kit.star(d, Vector2(-150 + index * 150, -120), 1.5, lit)
	if not lit:
		return
	s.scale = Vector2.ZERO
	var t := s.create_tween()
	t.tween_interval(0.2 + index * 0.22)
	t.tween_callback(Sfx.play.bind(&"level"))
	t.tween_property(s, ^"scale", Vector2.ONE * 1.6, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 졌을 때 성문을 가장 많이 때린 몬스터와 그 상대를 알려 준다.
func _advice() -> String:
	var harm: Dictionary[StringName, int] = {}
	var worst: MonsterData = null
	for m in _battle.mobs:
		if m.is_boss:
			return "대장군의 성문 강타는 기술을 몰아쳐 끊거나\n성기사의 빛의 성역으로 막을 수 있어요"
		if m.at_gate:
			harm[m.data.id] = harm.get(m.data.id, 0) + m.data.gate_damage
			if worst == null or harm[m.data.id] > harm[worst.id]:
				worst = m.data
	if worst == null:
		return "영웅을 강화하고 다시 도전해 보세요"
	return "%s에게 뚫렸어요\n추천 카운터: %s" % [worst.title, worst.counter]
