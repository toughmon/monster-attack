class_name BattleNumbers
extends Node2D
## 피해와 회복 숫자. 한 노드가 모두 그려서 많이 떠도 가볍다.

const _FONT := preload("res://assets/fonts/BlackHanSans-Regular.ttf")
const _LIFE := 0.75


class Entry:
	var text := ""
	var at := Vector2.ZERO
	var drift := 0.0
	var size := 32
	var width := 0.0
	var color := Color.WHITE
	var age := 0.0


var _entries: Array[Entry] = []


## kind는 전투 사건의 종류: mob, hero, heal, shield.
func pop(at: Vector2, amount: int, kind: StringName, weak: bool) -> void:
	var e := Entry.new()
	e.at = at
	e.drift = randf_range(-26.0, 26.0)
	e.text = "+%d" % amount if kind == &"heal" else str(amount)
	e.size = 36
	match kind:
		&"heal":
			e.color = Color("8dff7a")
		&"hero":
			e.color = Color("ff7a68")
		&"shield":
			e.color = Color("a8dcff")
		_:
			var big := weak or amount >= 300
			e.size = 58 if amount >= 300 else 46 if big else 34
			e.color = Color("ffd34a") if big else Color.WHITE
	# 한꺼번에 맞은 무리의 숫자는 위로 쌓아 겹치지 않게 한다
	for other in _entries:
		if other.age < 0.2 and absf(other.at.x - e.at.x) < 88.0 and absf(other.at.y - e.at.y) < 34.0:
			e.at.y = other.at.y - 36.0
			e.drift = other.drift
	e.width = _FONT.get_string_size(e.text, HORIZONTAL_ALIGNMENT_LEFT, -1, e.size).x
	_entries.append(e)


func tick(dt: float) -> void:
	if _entries.is_empty():
		return
	for e in _entries:
		e.age += dt
	_entries = _entries.filter(func(e: Entry) -> bool: return e.age < _LIFE)
	queue_redraw()


func _draw() -> void:
	for e in _entries:
		var k := e.age / _LIFE
		var grow := lerpf(1.5, 1.0, k / 0.15) if k < 0.15 else 1.0
		var alpha := 1.0 - (k - 0.65) / 0.35 if k > 0.65 else 1.0
		draw_set_transform(e.at + Vector2(e.drift * k, -66.0 * Ease.cubic_out(k)), 0.0, Vector2.ONE * grow)
		var base := Vector2(-e.width / 2, e.size * 0.35)
		draw_string_outline(_FONT, base, e.text, HORIZONTAL_ALIGNMENT_LEFT, -1, e.size, maxi(8, e.size / 4), Color(0.04, 0.06, 0.15, alpha))
		draw_string(_FONT, base, e.text, HORIZONTAL_ALIGNMENT_LEFT, -1, e.size, Color(e.color, alpha))
