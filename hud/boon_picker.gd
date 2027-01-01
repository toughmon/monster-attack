class_name BoonPicker
extends Control
## 웨이브를 막은 뒤 강화 셋 중 하나를 고르는 화면. 1, 2, 3 키로도 고른다.

signal picked(id: StringName)

const _CARD := Vector2(400, 560)

var _ids: Array[StringName] = []
var _age := 0.0
var _done := false


func _init(ids: Array[StringName], boons: Boons) -> void:
	_ids = ids
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.1, 0.72)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var board := Control.new()
	board.set_anchors_preset(Control.PRESET_CENTER)
	board.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(board)
	Kit.label(board, Vector2(0, -390), "강화를 고르세요", { size = 68, bold = true, outline = 16 })
	for i in ids.size():
		_add_card(board, ids[i], i, boons)


func _add_card(board: Control, id: StringName, i: int, boons: Boons) -> void:
	var info: Array = Boons.LIST[id]
	var at := Vector2((i - (_ids.size() - 1) / 2.0) * 450, 20)
	var card := TapButton.new(at, _CARD, "", &"panel")
	card.pressed.connect(_take.bind(i))
	board.add_child(card)
	var c := _CARD / 2
	var glow := Kit.picture(card, Vector2(c.x, 180), Art.shape(&"glow"), 380.0)
	glow.modulate = Color(1.0, 0.8, 0.35, 0.5)
	Kit.picture(card, Vector2(c.x, 180), Art.tex(info[2]), 190.0)
	Kit.label(card, Vector2(c.x, 318), info[0], { size = 50, bold = true, outline = 12, color = Kit.GOLD })
	Kit.label(card, Vector2(c.x, 398), info[1], { size = 30, wrap = 330.0 })
	if info[3] < 9:
		for k: int in info[3]:
			var dot := Kit.picture(card, Vector2(c.x + (k - (info[3] - 1) / 2.0) * 34, 478), Art.shape(&"orb"), 26.0)
			dot.modulate = Color.WHITE if k < boons.count(id) else Color("ffd35a") if k == boons.count(id) else Color(1, 1, 1, 0.22)
	if not Controls.touch:
		var chip := Panel.new()
		chip.add_theme_stylebox_override(&"panel", Radar._plate())
		chip.size = Vector2(60, 54)
		chip.position = Vector2(c.x - 30, _CARD.y - 30)
		chip.mouse_filter = MOUSE_FILTER_IGNORE
		card.add_child(chip)
		Kit.label(chip, chip.size / 2, str(i + 1), { size = 34 })
	card.scale = Vector2.ONE * 0.5
	card.modulate.a = 0.0
	card.mouse_entered.connect(func() -> void: card.create_tween().tween_property(card, ^"scale", Vector2.ONE * 1.05, 0.1))
	card.mouse_exited.connect(func() -> void: card.create_tween().tween_property(card, ^"scale", Vector2.ONE, 0.1))
	# 트리에 들어간 뒤에야 움직임을 걸 수 있다
	card.ready.connect(func() -> void:
		var t := card.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_interval(0.06 * i)
		t.tween_property(card, ^"scale", Vector2.ONE, 0.28)
		t.parallel().tween_property(card, ^"modulate:a", 1.0, 0.15))


func _process(delta: float) -> void:
	_age += delta


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	for i in _ids.size():
		if event.is_action_pressed([&"one", &"two", &"three"][i]):
			get_viewport().set_input_as_handled()
			_take(i)
			return


func _take(i: int) -> void:
	if _done or _age < 0.35: # 쏘던 손가락이 그대로 카드를 누르지 않게 한다
		return
	_done = true
	picked.emit(_ids[i])
