extends MenuScreen
## 영웅 다섯을 고르고 골드로 강화하는 화면.

const _PARTY_SIZE := 5

var _stage := Db.STAGES[Nav.stage_index]
var _party := Save.party.duplicate()
var _focus: StringName = _party[0]
var _cards: Dictionary[StringName, HeroPick] = {}
var _detail: Control
var _gold: Label
var _go: TapButton
var _flash := ColorRect.new()


func _ready() -> void:
	super()
	paint(_stage.background, Color("4a5478"))
	var back := TapButton.new(Vector2(130, 76), Vector2(190, 92), "뒤로", &"panel", 34)
	back.pressed.connect(go_back)
	board.add_child(back)
	Kit.label(board, Vector2(640, 78), "용사 파티 편성", { size = 56, bold = true, outline = 14 })
	_gold = Kit.gold_counter(board, Vector2(1745, 76), Save.gold)
	for i in Db.HEROES.size():
		var hero := Db.HEROES[i]
		var card := HeroPick.new(Vector2(165 + (i % 4) * 285, 300 + (i / 4) * 330), hero)
		card.pressed.connect(_tap_card.bind(hero.id))
		board.add_child(card)
		_cards[hero.id] = card
	_show_enemies()
	Kit.panel(board, Vector2(1540, 500), Vector2(690, 690))
	_detail = Control.new()
	_detail.position = Vector2(1540, 500)
	board.add_child(_detail)
	_go = TapButton.new(Vector2(1540, 948), Vector2(690, 170), "", &"btn-gold", 64)
	_go.pressed.connect(_depart)
	board.add_child(_go)
	_flash.color = Color(1.0, 0.9, 0.6)
	_flash.modulate.a = 0.0
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_flash)
	_refresh()


func go_back() -> void:
	Nav.go(Nav.STAGES)


## 어떤 적이 오고 누가 상대하기 좋은지 미리 알려 준다.
func _show_enemies() -> void:
	Kit.panel(board, Vector2(592, 940), Vector2(1130, 210))
	Kit.label(board, Vector2(70, 868), "%s의 적" % _stage.title, { size = 28, color = Kit.GOLD, align = -1 })
	for k in _stage.cast.size():
		var x := 160.0 + k * 216.0
		var m := Db.monster(_stage.cast[k])
		Kit.unit(board, Vector2(x - 46.0, 1000), "monster-%s" % m.id, Vector2(84, 92))
		Kit.label(board, Vector2(x + 6.0, 940), m.title, { size = 25, align = -1 })
		Kit.label(board, Vector2(x + 6.0, 976), m.counter, { size = 22, color = Kit.GREEN, align = -1 })


func _depart() -> void:
	if _party.size() < _PARTY_SIZE:
		toast("영웅 %d명을 골라 주세요" % _PARTY_SIZE)
		return
	# 고른 순서만 바뀌었으면 저장해 둔 배치를 지킨다
	if not _party.all(func(h: StringName) -> bool: return h in Save.party):
		Save.set_party(_party)
	Nav.go(Nav.BATTLE)


func _tap_card(id: StringName) -> void:
	if _focus == id:
		_toggle(id)
	_focus = id
	_refresh()


func _toggle(id: StringName) -> void:
	if id in _party:
		_party.erase(id)
	elif _party.size() < _PARTY_SIZE:
		_party.append(id)
	else:
		toast("파티가 가득 찼어요. 먼저 한 명을 빼 주세요")
	_refresh()


func _level_up() -> void:
	if not Save.level_up(_focus):
		return
	Sfx.play(&"level")
	_flash.modulate.a = 0.6
	create_tween().tween_property(_flash, ^"modulate:a", 0.0, 0.2)
	_refresh()


func _refresh() -> void:
	for id in _cards:
		_cards[id].show_state(_party.find(id), Save.level(id), id == _focus)
	_gold.text = Kit.comma(Save.gold)
	var full := _party.size() == _PARTY_SIZE
	_go.text = "출전!" if full else "%d / %d명 선택" % [_party.size(), _PARTY_SIZE]
	_go.set_skin(&"btn-gold" if full else &"btn-gray")
	_go.deny = not full
	_show_detail()


func _show_detail() -> void:
	for c in _detail.get_children():
		c.queue_free()
	var d := _detail
	var hero := Db.hero(_focus)
	var level := Save.level(_focus)
	var k := HeroData.level_scale(level)
	var halo := Kit.picture(d, Vector2(-200, -60), Art.shape(&"glow"))
	halo.scale = Vector2(400, 440) / 128.0
	halo.modulate = Color(hero.color, 0.6)
	var body := LivingUnit.new("hero-%s" % hero.id, 290.0)
	body.position = Vector2(-200, 42)
	d.add_child(body)
	Kit.label(d, Vector2(-20, -270), hero.title, { size = 58, bold = true, align = -1 })
	Kit.label(d, Vector2(-16, -214), "%s   Lv.%d" % [hero.role, level], { size = 30, color = Kit.GOLD, align = -1 })
	Kit.label(d, Vector2(-16, -150), "체력 %d" % roundi(hero.hp * k), { size = 32, align = -1 })
	Kit.label(d, Vector2(-16, -106), "공격 %d" % roundi(hero.atk * k), { size = 32, align = -1 })
	Kit.label(d, Vector2(-16, -62), "공중 공격 %s" % ("가능" if hero.hits_air else "불가"), { size = 32, color = Kit.GREEN if hero.hits_air else Color("ffb0a0"), align = -1 })
	Kit.label(d, Vector2(-310, 84), "스킬  %s" % hero.skill_title, { size = 30, color = Color("8fd0ff"), align = -1 })
	Kit.label(d, Vector2(-310, 122), hero.skill_desc, { size = 26, align = -1 })
	Kit.label(d, Vector2(-310, 172), "궁극기  %s" % hero.ult_title, { size = 30, color = Kit.GOLD, align = -1 })
	Kit.label(d, Vector2(-310, 210), hero.ult_desc, { size = 26, align = -1 })
	var inside := _focus in _party
	var join := TapButton.new(Vector2(-165, 284), Vector2(300, 96), "파티에서 빼기" if inside else "파티에 넣기", &"btn-gray" if inside else &"btn-blue", 34)
	join.pressed.connect(_toggle.bind(_focus))
	d.add_child(join)
	var maxed := level >= HeroData.MAX_LEVEL
	var cost := HeroData.level_cost(level)
	var train := TapButton.new(Vector2(165, 284), Vector2(300, 96), "최고 레벨" if maxed else "강화  %d" % cost, &"btn-green", 34)
	train.set_enabled(not maxed and Save.gold >= cost)
	train.pressed.connect(_level_up)
	d.add_child(train)
