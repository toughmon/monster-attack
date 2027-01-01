class_name BuildMenu
extends Control
## 탑 자리 가까이 가면 아래쪽에 뜨는 건설 판.

const _CARD := Vector2(300, 176)

var _arena: Arena
var _tower: Tower
var _sign := ""
var _cards: Array[TapButton] = []
var _show := 0.0


func _init(arena: Arena) -> void:
	_arena = arena
	size = Vector2(980, 230)
	pivot_offset = Vector2(490, 230)
	mouse_filter = MOUSE_FILTER_IGNORE


func tick(dt: float) -> void:
	_find()
	_show = move_toward(_show, 1.0 if _tower else 0.0, dt * 7.0)
	modulate.a = _show
	scale = Vector2.ONE * lerpf(0.9, 1.0, Ease.cubic_out(_show))
	visible = _show > 0.01
	if _tower == null:
		return
	_refresh()
	if _tower.kind == Tower.Kind.NONE:
		for i in 3:
			if Controls.hit([&"one", &"two", &"three"][i]):
				_buy([Tower.Kind.BALLISTA, Tower.Kind.MORTAR, Tower.Kind.FROST][i])
	elif Controls.hit(&"use") or Controls.hit(&"one"):
		_buy(_tower.kind)


func _find() -> void:
	_tower = null
	if _arena.player.dead or _arena.state != Arena.State.PLAY:
		return
	var best := Tower.USE_RANGE
	for t in _arena.towers:
		var d := t.position.distance_to(_arena.player.position)
		if d < best:
			best = d
			_tower = t


func _buy(kind: Tower.Kind) -> void:
	if _tower.build(kind):
		return
	Sfx.play(&"deny")
	if _tower.level < Tower.MAX_LEVEL:
		_arena.hud.toast("마석이 모자라요")


## 상태가 바뀔 때만 다시 그린다.
func _refresh() -> void:
	var now := "%s/%d/%d/%d" % [_tower.name, _tower.kind, _tower.level, _arena.gems]
	if now == _sign:
		return
	_sign = now
	for c in get_children():
		c.queue_free()
	_cards.clear()
	if _tower.kind == Tower.Kind.NONE:
		var i := 0
		for kind: Tower.Kind in [Tower.Kind.BALLISTA, Tower.Kind.MORTAR, Tower.Kind.FROST]:
			_add_card(Vector2(170 + i * 320, 130), kind, str(i + 1), false)
			i += 1
	else:
		_add_card(Vector2(490, 130), _tower.kind, "E", true)


func _add_card(at: Vector2, kind: Tower.Kind, key: String, upgrade: bool) -> void:
	var info := Tower.TABLE[kind]
	var full := upgrade and _tower.level >= Tower.MAX_LEVEL
	var cost := 0 if full else _tower.price(kind)
	var rich := _arena.gems >= cost
	var card := TapButton.new(at, _CARD, "", &"panel")
	card.deny = full or not rich
	card.pressed.connect(_buy.bind(kind))
	add_child(card)
	_cards.append(card)
	Kit.picture(card, Vector2(70, 88), load("res://assets/pictures/tower-%s.webp" % info.prop), 118.0)
	Kit.label(card, Vector2(136, 38), info.title + ("" if not upgrade else "  Lv.%d" % _tower.level), { size = 25, bold = true, align = -1, color = info.color })
	var about: String = info.about
	if full:
		about = "가장 강한 단계"
	elif upgrade:
		about = "공격력 %d → %d" % [roundi(_tower.damage()), roundi(_tower.damage() * 1.75)]
	Kit.label(card, Vector2(212, 84), about, { size = 19, wrap = 152.0, align = -1, spacing = 1 })
	if not full:
		Kit.picture(card, Vector2(150, 142), Art.tex(&"icon-crystal"), 32.0)
		Kit.label(card, Vector2(174, 141), str(cost), { size = 30, bold = true, align = -1, color = Kit.CREAM if rich else Kit.RED })
	if not Controls.touch and not full:
		var chip := Panel.new()
		chip.mouse_filter = MOUSE_FILTER_IGNORE
		chip.add_theme_stylebox_override(&"panel", Radar._plate())
		chip.size = Vector2(46, 42)
		chip.position = Vector2(_CARD.x / 2 - 23, -24)
		card.add_child(chip)
		Kit.label(chip, chip.size / 2, key, { size = 26 })
