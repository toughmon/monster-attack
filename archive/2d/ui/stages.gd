extends MenuScreen

const _CARD := Vector2(430, 800)


func _ready() -> void:
	super()
	paint(preload("res://assets/bg/title.webp"), Color("3c4668"))
	var back := TapButton.new(Vector2(130, 76), Vector2(190, 92), "뒤로", &"panel", 34)
	back.pressed.connect(go_back)
	board.add_child(back)
	Kit.label(board, Vector2(960, 78), "어느 성문을 지킬까요?", { size = 56, bold = true, outline = 14 })
	Kit.gold_counter(board, Vector2(1745, 76), Save.gold)
	for i in Db.STAGES.size():
		_add_card(i)


func go_back() -> void:
	Nav.go(Nav.TITLE)


func _add_card(index: int) -> void:
	var stage := Db.STAGES[index]
	var open := Save.unlocked(index)
	var card := TapButton.new(Vector2(270 + index * 460, 590), _CARD, "", &"panel")
	card.deny = not open
	card.pressed.connect(func() -> void:
		if not open:
			toast("%s을(를) 먼저 지켜내세요" % Db.STAGES[index - 1].title, 900.0)
			return
		Nav.stage_index = index
		Nav.go(Nav.PARTY))
	board.add_child(card)
	var c := Node2D.new()
	c.position = _CARD / 2
	card.add_child(c)

	var art := Kit.picture(c, Vector2(0, -270), stage.background, 384.0)
	art.modulate = Color.WHITE if open else Color("555a70")
	Kit.label(c, Vector2(0, -128), "%d. %s" % [index + 1, stage.title], { size = 44, bold = true })
	Kit.label(c, Vector2(0, -68), stage.subtitle, { size = 25, color = Kit.MUTED, wrap = 370.0 })
	for k in 3:
		Kit.star(c, Vector2(-86 + k * 86, 20), 0.85, k < Save.stars(stage.id))
	Kit.label(c, Vector2(0, 96), "추천 레벨 %d   웨이브 %d" % [stage.recommend, stage.waves.size()], { size = 28 })
	for k in stage.cast.size():
		var x := (k - (stage.cast.size() - 1) / 2.0) * 78.0
		Kit.unit(c, Vector2(x, 222), "monster-%s" % stage.cast[k], Vector2(74, 92))
		Kit.label(c, Vector2(x, 251), Db.monster(stage.cast[k]).title.replace(" ", "\n"), { size = 20, color = Kit.MUTED, spacing = -3 })
	Kit.panel(c, Vector2(0, 326), Vector2(330, 96), &"btn-green" if open else &"btn-gray")
	Kit.label(c, Vector2(0, 324), "선택" if open else "잠김", { size = 42, bold = true, outline = 10 })
