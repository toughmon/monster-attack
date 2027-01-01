extends MenuScreen


func _ready() -> void:
	super()
	Nav.stage_index = 0
	var stage := Showcase.new()
	add_child(stage)
	move_child(stage, 0)
	var logo := Kit.picture(board, Vector2(960, 200), Art.tex(&"logo"))
	logo.scale = Vector2.ONE * 1.2
	_bob(logo, 212.0, 1.8)
	Kit.label(board, Vector2(960, 385), "직접 쏘고, 구르고, 탑을 세워 성문을 지켜라", { size = 38, outline = 14 })
	var play := TapButton.new(Vector2(960, 930), Vector2(440, 150), "게임 시작", &"btn-gold", 62)
	play.pressed.connect(Nav.go.bind(Nav.STAGES))
	board.add_child(play)
	_bob(play, play.position.y - 8.0, 0.9)
	var sound := TapButton.new(Vector2(1770, 985), Vector2(210, 100), _sound_text(), &"panel", 32)
	sound.pressed.connect(func() -> void:
		Save.set_sound(not Save.sound)
		sound.text = _sound_text())
	board.add_child(sound)
	Kit.label(board, Vector2(24, 1050), "v%s" % ProjectSettings.get_setting("application/config/version"), { size = 22, align = -1, outline = 6 })


func go_back() -> void:
	get_tree().quit()


func _unhandled_key_input(event: InputEvent) -> void:
	super(event)
	if event.is_action_pressed(&"ui_accept"):
		Nav.go(Nav.STAGES)


func _sound_text() -> String:
	return "소리 켬" if Save.sound else "소리 끔"


func _bob(node: CanvasItem, to: float, time: float) -> void:
	var from: float = node.position.y
	var t := node.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	t.tween_property(node, ^"position:y", to, time)
	t.tween_property(node, ^"position:y", from, time)
