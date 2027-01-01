extends Node
## 키보드, 마우스, 터치를 하나로 모은다. 게임은 여기서만 입력을 읽는다.
## 터치 버튼은 Input.action_press()로 같은 액션을 누른다.

const _KEYS: Dictionary[StringName, Array] = {
	&"forward": [KEY_W, KEY_UP], &"back": [KEY_S, KEY_DOWN], &"left": [KEY_A, KEY_LEFT], &"right": [KEY_D, KEY_RIGHT],
	&"jump": [KEY_SPACE], &"dodge": [KEY_SHIFT], &"skill": [KEY_Q], &"ult": [KEY_R], &"use": [KEY_E], &"call": [KEY_G],
	&"one": [KEY_1], &"two": [KEY_2], &"three": [KEY_3], &"pause": [KEY_ESCAPE, KEY_P],
	&"fire": [], &"aim": [],
}

## 이번 프레임의 시점 이동량(마우스 픽셀 기준).
var look := Vector2.ZERO
## 터치 조이스틱(-1~1).
var stick := Vector2.ZERO
var touch := OS.has_feature("mobile") or "--touch" in OS.get_cmdline_user_args()
## 전투 중일 때만 켠다. 켜면 마우스를 붙잡는다.
var active := false:
	set = set_active

## 자동 테스트가 사용자의 마우스를 붙잡지 않게 한다.
var grab_mouse := not ("--no-grab" in OS.get_cmdline_user_args())


func _init() -> void:
	for action in _KEYS:
		InputMap.add_action(action, 0.2)
		for key: Key in _KEYS[action]:
			var e := InputEventKey.new()
			e.physical_keycode = key
			InputMap.action_add_event(action, e)
	for pair: Array in [[&"fire", MOUSE_BUTTON_LEFT], [&"aim", MOUSE_BUTTON_RIGHT]]:
		var e := InputEventMouseButton.new()
		e.button_index = pair[1]
		InputMap.action_add_event(pair[0], e)


func set_active(on: bool) -> void:
	active = on
	look = Vector2.ZERO
	stick = Vector2.ZERO
	if touch:
		Input.emulate_mouse_from_touch = not on # 화면을 만질 때 클릭으로 바뀌어 공격이 나가지 않게 한다
	elif grab_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	if not on:
		for action in _KEYS:
			Input.action_release(action)


func _unhandled_input(event: InputEvent) -> void:
	if active and not touch and event is InputEventMouseMotion:
		look += event.relative


func _notification(what: int) -> void:
	# 다른 창에 갔다 오면 마우스를 다시 붙잡는다
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and active and not touch and grab_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func down(action: StringName) -> bool:
	return active and Input.is_action_pressed(action)


func hit(action: StringName) -> bool:
	return active and Input.is_action_just_pressed(action)


## 이동 입력. x는 오른쪽, y는 뒤쪽이 양수.
func move() -> Vector2:
	if not active:
		return Vector2.ZERO
	return (stick + Input.get_vector(&"left", &"right", &"forward", &"back")).limit_length(1.0)


## 시점 이동량을 꺼내 쓰고 비운다.
func take_look() -> Vector2:
	var v := look
	look = Vector2.ZERO
	return v
