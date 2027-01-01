extends MenuScreen

## 표지 그림에서 바람에 흔들리는 곳: 가운데 x, y, 너비, 높이, 흔들림. 앞의 다섯은 천이다.
const _LIVING: Array[Array] = [
	[300, 690, 250, 260, 9], [612, 420, 130, 200, 7], [1050, 590, 110, 200, 6], [330, 355, 70, 200, 5], [450, 235, 60, 130, 4],
	[385, 250, 110, 200, 4], [940, 490, 130, 130, 3], [1160, 480, 90, 120, 3], [1660, 170, 210, 170, 6], [1420, 100, 190, 150, 7],
	[1540, 130, 60, 60, 3], [60, 700, 200, 150, 5], [1840, 1010, 230, 170, 5], [1480, 330, 120, 160, 4],
]
const _CLOTHS := 5
## 포털과 횃불의 빛: x, y, 지름, 색.
const _FLARES: Array[Array] = [
	[1745, 250, 620, Color("a050ff")], [1455, 440, 300, Color("a050ff")], [30, 360, 190, Color("ffa040")],
	[262, 388, 170, Color("ffa040")], [40, 455, 150, Color("ffb050")], [286, 462, 130, Color("ffb050")],
]
const _ART := preload("res://assets/bg/title.webp")

var _flares: Array[Sprite2D] = []
var _leaves: Motes
var _clock := 0.0


func _ready() -> void:
	super()
	paint(_ART)
	for i in _LIVING.size():
		var p := _LIVING[i]
		var extent := Vector2(p[2], p[3])
		backdrop.add_child(SwayPatch.new(_ART, Field.WIDTH, Rect2(Vector2(p[0], p[1]) - extent / 2, extent), p[4], i < _CLOTHS))
	for f in _FLARES:
		var s := Kit.picture(backdrop, Vector2(f[0], f[1]), Art.shape(&"glow"), f[2])
		s.modulate = f[3]
		s.material = Art.additive
		_flares.append(s)
	var breeze := StageMood.new()
	breeze.weather_count = 30
	breeze.weather_tints = [Color.WHITE, Color("a8d05a"), Color("d8e070"), Color("f0c860")]
	breeze.weather_velocity = Vector2(-52, 32)
	_leaves = Motes.new(breeze, false)
	backdrop.add_child(_leaves)

	var logo := Kit.picture(board, Vector2(960, 150), Art.tex(&"logo"))
	logo.scale = Vector2.ONE * 1.05
	_bob(logo, 162.0, 1.8)
	var play := TapButton.new(Vector2(960, 955), Vector2(420, 150), "게임 시작", &"btn-gold", 62)
	play.pressed.connect(Nav.go.bind(Nav.STAGES))
	board.add_child(play)
	_bob(play, play.position.y - 8.0, 0.9)
	var sound := TapButton.new(Vector2(1770, 985), Vector2(210, 100), _sound_text(), &"panel", 32)
	sound.pressed.connect(func() -> void:
		Save.set_sound(not Save.sound)
		sound.text = _sound_text())
	board.add_child(sound)
	Kit.label(board, Vector2(24, 1050), "v%s" % ProjectSettings.get_setting("application/config/version"), { size = 22, align = -1, outline = 6 })


func _process(delta: float) -> void:
	_clock += delta
	_leaves.tick(delta)
	for i in _flares.size():
		_flares[i].modulate.a = 0.3 + sin(_clock * 1.8 + i) * 0.12 if i < 2 else 0.4 + sin(_clock * 13.0 + i * 2) * 0.06 + sin(_clock * 27.0 + i) * 0.05


func go_back() -> void:
	get_tree().quit()


func _sound_text() -> String:
	return "소리 켬" if Save.sound else "소리 끔"


func _bob(node: CanvasItem, to: float, time: float) -> void:
	var from: float = node.position.y
	var t := node.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	t.tween_property(node, ^"position:y", to, time)
	t.tween_property(node, ^"position:y", from, time)
