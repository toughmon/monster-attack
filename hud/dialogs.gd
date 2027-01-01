class_name Dialogs
extends RefCounted
## 전투 중 일시정지 창과 끝난 뒤의 결과 창.


static func _board(root: Control) -> Control:
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.1, 0.72)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var board := Control.new()
	board.set_anchors_preset(Control.PRESET_CENTER)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(board)
	return board


static func pause(on_resume: Callable, on_retry: Callable, on_leave: Callable) -> Control:
	var root := Control.new()
	var board := _board(root)
	Kit.panel(board, Vector2.ZERO, Vector2(820, 760))
	Kit.label(board, Vector2(0, -310), "잠깐 멈춤", { size = 62, bold = true, outline = 14 })
	Kit.label(board, Vector2(-330, -205), "시점 감도", { size = 34, align = -1 })
	var slider := HSlider.new()
	slider.min_value = 0.2
	slider.max_value = 3.0
	slider.step = 0.05
	slider.value = Save.sensitivity
	slider.size = Vector2(380, 50)
	slider.position = Vector2(-120, -230)
	slider.focus_mode = Control.FOCUS_NONE
	board.add_child(slider)
	var value := Kit.label(board, Vector2(320, -205), "%.2f" % Save.sensitivity, { size = 34, align = 0 })
	slider.value_changed.connect(func(v: float) -> void:
		Save.sensitivity = v
		value.text = "%.2f" % v)
	slider.drag_ended.connect(func(_changed: bool) -> void: Save.write())
	var sound := TapButton.new(Vector2(0, -110), Vector2(560, 100), "소리 켬" if Save.sound else "소리 끔", &"btn-blue", 38)
	sound.pressed.connect(func() -> void:
		Save.set_sound(not Save.sound)
		sound.text = "소리 켬" if Save.sound else "소리 끔")
	board.add_child(sound)
	for row: Array in [["계속하기", &"btn-green", on_resume, 20], ["처음부터 다시", &"btn-blue", on_retry, 150], ["나가기", &"btn-gray", on_leave, 280]]:
		var b := TapButton.new(Vector2(0, row[3]), Vector2(560, 110), row[0], row[1], 44)
		b.pressed.connect(row[2])
		board.add_child(b)
	return root


static func result(arena: Arena, won: bool, stars: int, gold: int, on_retry: Callable, on_leave: Callable, on_next: Callable) -> Control:
	var root := Control.new()
	var board := _board(root)
	Kit.panel(board, Vector2(0, 10), Vector2(980, 800))
	Kit.label(board, Vector2(0, -400), "방어 성공!" if won else "성문이 무너졌다", { size = 104, bold = true, outline = 24, color = Kit.GOLD if won else Kit.RED })
	for k in 3:
		var s := Kit.star(board, Vector2((k - 1) * 190, -215 - (28 if k == 1 else 0)), 1.9, won and k < stars)
		s.scale = Vector2.ZERO
		s.ready.connect(func() -> void:
			var t := s.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			t.tween_interval(0.25 + k * 0.2)
			t.tween_property(s, ^"scale", Vector2.ONE * 1.9, 0.35))
	var minutes := int(arena.clock) / 60
	var rows: Array = [["막아 낸 웨이브", "%d / %d" % [arena.director.wave if won else maxi(0, arena.director.wave - 1), arena.director.waves()]], ["처치", "%d" % arena.kills],
		["최고 연속 처치", "%d" % arena.best_streak], ["시간", "%d:%02d" % [minutes, int(arena.clock) % 60]]]
	for i in rows.size():
		var y := -95 + i * 58
		Kit.label(board, Vector2(-330, y), rows[i][0], { size = 34, align = -1, color = Kit.MUTED })
		Kit.label(board, Vector2(330, y), rows[i][1], { size = 38, bold = true, align = 1 })
	Kit.picture(board, Vector2(-90, 165), Art.tex(&"icon-coins"), 76.0)
	Kit.label(board, Vector2(-30, 163), "+%s" % Kit.comma(gold), { size = 56, bold = true, align = -1, color = Kit.GOLD })
	var buttons: Array = [["다시 하기", &"btn-blue", on_retry], ["나가기", &"btn-gray", on_leave]]
	if won and on_next.is_valid():
		buttons = [["다음 전장", &"btn-gold", on_next], ["다시 하기", &"btn-blue", on_retry], ["나가기", &"btn-gray", on_leave]]
	for i in buttons.size():
		var b := TapButton.new(Vector2((i - (buttons.size() - 1) / 2.0) * 300, 310), Vector2(280, 120), buttons[i][0], buttons[i][1], 40)
		b.pressed.connect(buttons[i][2])
		board.add_child(b)
	return root
