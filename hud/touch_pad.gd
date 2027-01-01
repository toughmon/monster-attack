class_name TouchPad
extends Control
## 화면을 만져 조종하는 판. 왼쪽은 조이스틱, 오른쪽 빈 곳은 시점, 나머지는 버튼이다.
## 손가락마다 무엇을 쥐었는지 기억해서 여럿을 한꺼번에 쓸 수 있다.

const _STICK := 120.0
## 손가락이 1픽셀 움직일 때 도는 정도(마우스 픽셀로 환산).
const _LOOK := 1.9

## 액션: [오른쪽 아래에서의 자리, 반지름, 아이콘]
const _BUTTONS: Dictionary[StringName, Array] = {
	&"fire": [Vector2(-250, -250), 104.0, "fx-explosion"],
	&"aim": [Vector2(-470, -130), 62.0, "icon-star"],
	&"jump": [Vector2(-110, -430), 66.0, "btn-forward"],
	&"dodge": [Vector2(-90, -150), 66.0, "shape/streak"],
	&"skill": [Vector2(-455, -300), 76.0, ""],
	&"ult": [Vector2(-310, -470), 84.0, ""],
}

var _arena: Arena
var _fingers: Dictionary[int, StringName] = {}
var _stick_at := Vector2.ZERO
var _stick_finger := -1
var _knob := Vector2.ZERO
var _safe := Vector2.ZERO
var _rings: Dictionary[StringName, SkillRing] = {}


func _init(arena: Arena) -> void:
	_arena = arena
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	for id in _BUTTONS:
		var b := _BUTTONS[id]
		var icon: Texture2D
		match id:
			&"skill":
				icon = Art.tex(arena.player.hero.skill_icon)
			&"ult":
				icon = Art.tex(arena.player.hero.ult_icon)
			_:
				icon = Art.shape(&"streak") if b[2] == "shape/streak" else Art.tex(StringName(b[2]))
		var r := SkillRing.new(b[1], icon, Color("ffc23a") if id == &"ult" else Color("5ab8ff") if id in [&"skill", &"dodge"] else Color("ff8a5a"), "")
		add_child(r)
		_rings[id] = r
	var start := TapButton.new(Vector2.ZERO, Vector2(230, 84), "바로 시작", &"btn-gold", 32)
	start.name = "Start"
	start.pressed.connect(func() -> void:
		Input.action_press(&"call")
		await get_tree().process_frame
		await get_tree().process_frame
		Input.action_release(&"call"))
	add_child(start)
	var halt := TapButton.new(Vector2.ZERO, Vector2(84, 84), "", &"btn-pause")
	halt.name = "Halt"
	halt.pressed.connect(func() -> void: _arena.hud.open_pause())
	add_child(halt)


func fit(s: Vector2, safe: Vector2) -> void:
	_safe = safe
	for id in _BUTTONS:
		var b := _BUTTONS[id]
		_rings[id].position = s - Vector2(safe.y, 0) + b[0] - Vector2.ONE * b[1]
	(get_node(^"Start") as Control).position = Vector2(s.x / 2 - 115, 136)
	(get_node(^"Halt") as Control).position = Vector2(24 + safe.x, 110)


func _center(id: StringName) -> Vector2:
	return _rings[id].position + Vector2.ONE * _BUTTONS[id][1]


func tick(dt: float) -> void:
	var p := _arena.player
	_rings[&"skill"].tick(dt, 1.0 - p.skill_t / p.kit.skill_time(), p.skill_t)
	_rings[&"ult"].tick(dt, p.ult / 100.0, 0.0)
	_rings[&"dodge"].tick(dt, float(p.dodges) / p.max_dodges(), 0.0)
	for id: StringName in [&"fire", &"aim", &"jump"]:
		_rings[id].tick(dt, 1.0, 0.0)
	for id in _rings:
		_rings[id].modulate.a = 1.0 if id in _fingers.values() else 0.72
	(get_node(^"Start") as Control).visible = _arena.director.resting and _arena.director.rest > 1.0 and _arena.state == Arena.State.PLAY
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not Controls.active:
		if not _fingers.is_empty() or _stick_finger >= 0:
			_drop_all()
		return
	var touch := event as InputEventScreenTouch
	var drag := event as InputEventScreenDrag
	if touch:
		if touch.pressed:
			_press(touch.index, touch.position)
		else:
			_release(touch.index)
	elif drag:
		if drag.index == _stick_finger:
			_knob = (drag.position - _stick_at).limit_length(_STICK)
			Controls.stick = _knob / _STICK
		elif drag.index in _fingers:
			# 사격 버튼을 누른 채 밀어도 시점이 돈다
			if _fingers[drag.index] in [&"look", &"fire", &"aim"]:
				Controls.look += drag.relative * _LOOK


func _press(finger: int, at: Vector2) -> void:
	get_viewport().set_input_as_handled() # 버튼이 같은 손가락을 한 번 더 받지 않게 한다
	for id in _BUTTONS:
		if at.distance_to(_center(id)) < _BUTTONS[id][1] * 1.12:
			_fingers[finger] = id
			if id == &"aim" and Input.is_action_pressed(&"aim"): # 조준은 눌러 켜고 눌러 끈다
				Input.action_release(&"aim")
			else:
				Input.action_press(id)
			return
	for c in get_children():
		if c is TapButton and (c as TapButton).visible and (c as TapButton).get_global_rect().has_point(at):
			(c as TapButton).pressed.emit()
			return
	for c in _arena.hud.build._cards:
		if _arena.hud.build.visible and is_instance_valid(c) and c.get_global_rect().has_point(at):
			c.pressed.emit()
			return
	if at.x < size.x * 0.42 and _stick_finger < 0:
		_stick_finger = finger
		_stick_at = at
		_knob = Vector2.ZERO
		return
	_fingers[finger] = &"look"


func _release(finger: int) -> void:
	if finger == _stick_finger:
		_stick_finger = -1
		_knob = Vector2.ZERO
		Controls.stick = Vector2.ZERO
		return
	var id: StringName = _fingers.get(finger, &"")
	_fingers.erase(finger)
	if id and id not in [&"look", &"aim"]:
		Input.action_release(id)


func _drop_all() -> void:
	for f in _fingers.keys():
		_release(f)
	_release(_stick_finger)


func _draw() -> void:
	var at := _stick_at if _stick_finger >= 0 else Vector2(230 + _safe.x, size.y - 230)
	var a := 0.8 if _stick_finger >= 0 else 0.4
	draw_circle(at, _STICK, Color(0.05, 0.08, 0.18, 0.4 * a))
	draw_arc(at, _STICK, 0, TAU, 64, Color(1, 1, 1, 0.5 * a), 4.0, true)
	draw_circle(at + _knob, 52.0, Color(1, 1, 1, 0.55 * a))
