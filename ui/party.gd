extends MenuScreen
## 조종할 영웅을 고르고 골드로 강화하는 화면. 뒤에는 이번 전장과 영웅이 실제로 서 있다.

const _PANEL := Vector2(640, 800)

var _stage := Db.STAGES[Nav.stage_index]
var _show := Showcase.new()
var _hero := Db.hero(Save.hero)
var _buttons: Dictionary[StringName, TapButton] = {}
var _detail := Control.new()
var _gold: Label


func _ready() -> void:
	super()
	add_child(_show)
	move_child(_show, 0)
	var back := TapButton.new(Vector2(130, 76), Vector2(190, 92), "뒤로", &"panel", 34)
	back.pressed.connect(go_back)
	board.add_child(back)
	Kit.label(board, Vector2(700, 78), "%s에 나설 영웅" % _stage.title, { size = 52, bold = true, outline = 14 })
	_gold = Kit.gold_counter(board, Vector2(1745, 76), Save.gold)
	for i in Db.HEROES.size():
		_add_hero(i)
	Kit.panel(board, Vector2(1560, 540), _PANEL)
	_detail.position = Vector2(1560, 540)
	board.add_child(_detail)
	var start := TapButton.new(Vector2(820, 960), Vector2(520, 150), "전투 시작", &"btn-gold", 62)
	start.pressed.connect(_depart)
	board.add_child(start)
	_select(_hero.id)


func go_back() -> void:
	Nav.go(Nav.STAGES)


func _unhandled_key_input(event: InputEvent) -> void:
	super(event)
	if event.is_action_pressed(&"ui_accept"):
		_depart()
	for i in Db.HEROES.size():
		if event is InputEventKey and event.pressed and not event.is_echo() and event.physical_keycode == KEY_1 + i:
			_select(Db.HEROES[i].id)


func _depart() -> void:
	Nav.go(Nav.BATTLE)


func _add_hero(i: int) -> void:
	var hero := Db.HEROES[i]
	var b := TapButton.new(Vector2(165, 260 + i * 190), Vector2(250, 176), "", &"panel")
	b.pressed.connect(_select.bind(hero.id))
	board.add_child(b)
	_buttons[hero.id] = b
	Kit.picture(b, Vector2(74, 88), Art.tex(StringName("face-%s" % hero.id)), 116.0)
	Kit.label(b, Vector2(136, 66), hero.title, { size = 23, bold = true, align = -1, outline = 8 })
	var lv := Kit.label(b, Vector2(136, 110), "", { size = 26, align = -1, color = Kit.GOLD })
	lv.name = "Level"


func _select(id: StringName) -> void:
	_hero = Db.hero(id)
	Save.set_hero(id)
	_show.focus = id
	_refresh()


func _refresh() -> void:
	for id in _buttons:
		_buttons[id].set_skin(&"btn-gold" if id == _hero.id else &"panel")
		(_buttons[id].get_node(^"Level") as Label).text = "Lv.%d" % Save.level(id)
	_gold.text = Kit.comma(Save.gold)
	for c in _detail.get_children():
		c.queue_free()
	var lv := Save.level(_hero.id)
	var k := HeroData.level_scale(lv)
	Kit.label(_detail, Vector2(-280, -345), _hero.title, { size = 54, bold = true, align = -1, outline = 12 })
	Kit.label(_detail, Vector2(280, -340), "Lv.%d" % lv, { size = 42, bold = true, align = 1, color = Kit.GOLD })
	Kit.label(_detail, Vector2(-280, -290), _hero.role, { size = 27, align = -1, color = Kit.GREEN })
	Kit.label(_detail, Vector2(0, -232), _hero.about, { size = 26, wrap = 560.0, align = -1, color = Kit.MUTED })
	for i in 2:
		var x := -145.0 + i * 290.0
		var name_text: String = ["체력", "공격력"][i]
		var value: float = [_hero.hp, _hero.damage][i] * k
		Kit.panel(_detail, Vector2(x, -150), Vector2(270, 74))
		Kit.label(_detail, Vector2(x - 110, -151), name_text, { size = 27, align = -1 })
		Kit.label(_detail, Vector2(x + 112, -151), Kit.comma(roundi(value)), { size = 32, bold = true, align = 1 })
	var rows: Array = [
		["마우스 왼쪽" if not Controls.touch else "공격", _hero.attack_title, "초당 %.1f회" % _hero.rate, &""],
		["Q" if not Controls.touch else "스킬", _hero.skill_title, _hero.skill_desc, _hero.skill_icon],
		["R" if not Controls.touch else "궁극기", _hero.ult_title, _hero.ult_desc, _hero.ult_icon],
	]
	var y := -66.0
	for r: Array in rows:
		var left := -280.0
		if r[3]:
			Kit.picture(_detail, Vector2(-236, y + 26), Art.tex(r[3]), 88.0)
			left = -176.0
		Kit.label(_detail, Vector2(left, y), r[1], { size = 31, bold = true, align = -1, outline = 8 })
		Kit.label(_detail, Vector2(280, y), r[0], { size = 24, align = 1, color = Kit.GOLD })
		if r[3]:
			Kit.label(_detail, Vector2(52, y + 54), r[2], { size = 23, wrap = 456.0, align = -1, color = Kit.MUTED, spacing = 2 })
			y += 134.0
		else:
			Kit.label(_detail, Vector2(left, y + 38), r[2], { size = 23, align = -1, color = Kit.MUTED })
			y += 88.0
	var full := lv >= HeroData.MAX_LEVEL
	var cost := HeroData.level_cost(lv)
	var up := TapButton.new(Vector2(0, 330), Vector2(560, 104), "최고 레벨" if full else "강화  %s골드" % Kit.comma(cost), &"btn-green" if not full and Save.gold >= cost else &"btn-gray", 40)
	up.deny = full or Save.gold < cost
	up.pressed.connect(_upgrade)
	_detail.add_child(up)


func _upgrade() -> void:
	if Save.level_up(_hero.id):
		Sfx.play(&"level")
		_show.cheer(_hero.id)
		_refresh()
	elif Save.level(_hero.id) < HeroData.MAX_LEVEL:
		toast("골드가 모자라요. 전장을 지키면 얻습니다")
