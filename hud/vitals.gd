class_name Vitals
extends Control
## 왼쪽 아래의 내 상태: 얼굴, 체력, 구르기 횟수, 얻은 강화.

const SIZE := Vector2(560, 170)

var _player: Player
var _bar: Bar
var _lag: Bar
var _text: Label
var _boons := Control.new()
var _shown := -1


func _init(player: Player) -> void:
	_player = player
	size = SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	_lag = Bar.new(Vector2(346, 92), Vector2(400, 40), Color("fff0c0"))
	_bar = Bar.new(Vector2(346, 92), Vector2(400, 40), Color("67d84a"))
	_bar._edge.bg_color = Color(0, 0, 0, 0)
	add_child(_lag)
	add_child(_bar)
	_text = Kit.label(self, Vector2(346, 91), "", { size = 26, outline = 9 })
	Kit.label(self, Vector2(152, 48), player.hero.title, { size = 32, bold = true, outline = 10, align = -1 })
	var face := Kit.picture(self, Vector2(74, 88), Art.tex(StringName("face-%s" % player.hero.id)), 136.0)
	face.z_index = 1
	_boons.position = Vector2(8, -30)
	_boons.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_boons)


func tick(dt: float, arena: Arena) -> void:
	var k := _player.hp / _player.max_hp
	_bar.value = k
	_lag.value = maxf(k, lerpf(_lag.value, k, minf(1.0, dt * 3.5)))
	_bar.color = Color("ff5a3a") if k < 0.3 else Color("f0b030") if k < 0.55 else Color("67d84a")
	_text.text = "%d / %d" % [ceili(_player.hp), roundi(_player.max_hp)]
	var n := 0
	for id in arena.boons.taken():
		n += arena.boons.count(id)
	if n != _shown:
		_shown = n
		_list_boons(arena.boons)
	queue_redraw()


func _draw() -> void:
	# 구르기 칸
	for i in _player.max_dodges():
		var at := Vector2(160 + i * 62, 128)
		var on := i < _player.dodges
		draw_line(at, at + Vector2(50, 0), Color(Kit.INK, 0.9), 15.0)
		draw_line(at + Vector2(3, 0), at + Vector2(47, 0), Color("7fd8ff") if on else Color(0.25, 0.32, 0.45), 8.0)


func _list_boons(boons: Boons) -> void:
	for c in _boons.get_children():
		c.queue_free()
	var i := 0
	for id in boons.taken():
		if id == &"mend":
			continue
		var p := Vector2(28 + i * 58, 0)
		Kit.picture(_boons, p, Art.tex(Boons.LIST[id][2]), 46.0)
		if boons.count(id) > 1:
			Kit.label(_boons, p + Vector2(18, 16), str(boons.count(id)), { size = 24, bold = true, outline = 9, color = Kit.GOLD })
		i += 1
