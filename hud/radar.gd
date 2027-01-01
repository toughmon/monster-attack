class_name Radar
extends Control
## 전장을 위에서 본 작은 지도. 위쪽이 포털, 아래쪽이 성문이다.

const SIZE := Vector2(190, 290)

var _arena: Arena
var _k := 1.0


func _init(arena: Arena) -> void:
	_arena = arena
	size = SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	_k = minf((SIZE.x - 20) / Terrain.FIELD.size.x, (SIZE.y - 24) / Terrain.FIELD.size.y)


func _spot(x: float, z: float) -> Vector2:
	return SIZE / 2 + (Vector2(x, z) - Terrain.FIELD.get_center()) * _k


func tick() -> void:
	queue_redraw()


func _draw() -> void:
	draw_style_box(_plate(), Rect2(Vector2.ZERO, SIZE))
	var busy := _arena.director.busy_portals()
	for i in _arena.terrain.paths.size():
		var line := PackedVector2Array()
		for p in _arena.terrain.paths[i]:
			line.append(_spot(p.x, p.y))
		draw_polyline(line, Color(0.75, 0.62, 0.45, 0.5), 7.0, true)
		var hot := i in busy
		var beat := 1.0 + 0.2 * sin(Time.get_ticks_msec() * 0.008)
		draw_circle(line[0], 7.0 * (beat if hot else 0.8), Color("b070ff") if hot else Color(0.45, 0.4, 0.6, 0.7))
	for t in _arena.towers:
		var p := _spot(t.position.x, t.position.z)
		draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), Tower.TABLE[t.kind].color if t.kind else Color(1, 1, 1, 0.28))
	var gate := _spot(0, Terrain.GATE_Z)
	draw_rect(Rect2(gate - Vector2(20, 4), Vector2(40, 8)), Color("ff5a48") if _arena.gate_alarm > 0.0 and fmod(_arena.clock, 0.4) < 0.2 else Color("ffd873"))
	for m in _arena.monsters:
		if not m.dead:
			draw_circle(_spot(m.position.x, m.position.z), 7.0 if m.data.elite else 3.8, Color("ff4a3a"))
	var me := _arena.player
	var at := _spot(me.position.x, me.position.z)
	var d := Vector2(-sin(me.yaw), -cos(me.yaw))
	var s := d.orthogonal()
	draw_colored_polygon([at + d * 60 + s * 30, at, at + d * 60 - s * 30], Color(1, 1, 1, 0.12))
	draw_colored_polygon([at + d * 12, at - d * 7 + s * 8, at - d * 3, at - d * 7 - s * 8], Color("7dff8a") if not me.dead else Color(0.5, 0.5, 0.5))


static var _box: StyleBoxFlat


static func _plate() -> StyleBoxFlat:
	if _box == null:
		_box = StyleBoxFlat.new()
		_box.bg_color = Color(0.04, 0.07, 0.15, 0.62)
		_box.set_corner_radius_all(16)
		_box.border_color = Color(0.72, 0.62, 0.4, 0.8)
		_box.set_border_width_all(3)
	return _box
