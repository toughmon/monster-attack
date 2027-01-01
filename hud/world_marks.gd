class_name WorldMarks
extends Control
## 세상의 자리에 붙는 글자와 막대: 피해 숫자, 체력 막대, 화면 밖을 가리키는 표시.

class Number:
	var at := Vector3.ZERO
	var text := ""
	var size := 30
	var color := Color.WHITE
	var age := 0.0
	var life := 0.7
	var drift := Vector2.ZERO


const _EDGE := 90.0

var _list: Array[Number] = []
var _arena: Arena


func _init(arena: Arena) -> void:
	_arena = arena
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func add(at: Vector3, amount: float, hard: bool, blocked: bool, color: Color, small: bool) -> void:
	var n := Number.new()
	n.at = at + Vector3(randf_range(-0.25, 0.25), randf_range(0, 0.25), 0)
	n.text = Kit.comma(maxi(1, roundi(amount)))
	n.size = 54 if hard else 36
	n.color = Color("ffc83a") if hard else color
	n.life = 0.85 if hard else 0.65
	if blocked:
		n.size = 24 # 방패에 막힌 피해는 작고 흐리게
		n.color = Color(0.66, 0.72, 0.85, 0.8)
	elif small:
		n.size = 26
		n.color = Color(color, 0.85)
	n.drift = Vector2(randf_range(-46, 46), randf_range(-130, -90))
	_list.append(n)
	if _list.size() > 70:
		_list.pop_front()


func tick(dt: float) -> void:
	for i in range(_list.size() - 1, -1, -1):
		_list[i].age += dt
		if _list[i].age > _list[i].life:
			_list.remove_at(i)
	queue_redraw()


func _draw() -> void:
	var camera := _arena.camera
	_draw_bars(camera)
	for n in _list:
		if camera.is_position_behind(n.at):
			continue
		var k := n.age / n.life
		var e := Ease.cubic_out(k)
		var pop := 1.0 + 0.7 * maxf(0.0, 1.0 - k * 6.0)
		var far := camera.global_position.distance_to(n.at)
		var s := int(n.size * pop * clampf(17.0 / (far + 5.0), 0.72, 1.2))
		var at := camera.unproject_position(n.at) + n.drift * e
		var fade := 1.0 - smoothstep(0.65, 1.0, k)
		var w := Kit.BOLD.get_string_size(n.text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
		at.x -= w / 2
		draw_string_outline(Kit.BOLD, at, n.text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, maxi(6, s / 4), Color(Kit.INK, fade))
		draw_string(Kit.BOLD, at, n.text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, Color(n.color, n.color.a * fade))


func _draw_bars(camera: Camera3D) -> void:
	for m in _arena.monsters:
		if m.dead or m.data.elite:
			if not m.dead and m.data.elite:
				_point_at(camera, m.chest(), Art.tex(&"icon-skull"), Color("ff6a5a"))
			continue
		if m.marked <= 0.0:
			continue
		var top := m.position + Vector3(0, m.tall * 1.08 + 0.2, 0)
		if camera.is_position_behind(top):
			continue
		var far := camera.global_position.distance_to(top)
		if far > 45.0:
			continue
		var at := camera.unproject_position(top)
		var w := clampf(620.0 / (far + 2.0), 34.0, 110.0) * (1.0 + minf(0.6, m.data.mass * 0.1))
		var h := maxf(5.0, w * 0.09)
		var a := minf(1.0, m.marked * 2.0)
		var box := Rect2(at.x - w / 2, at.y - h, w, h)
		draw_rect(box.grow(2.5), Color(Kit.INK, 0.85 * a))
		draw_rect(Rect2(box.position, Vector2(w * m.hp / m.max_hp, h)), Color(Color("ff5a48") if m.slow_t <= 0.0 else Color("7fd8ff"), a))
	if _arena.director.resting:
		_draw_pads(camera)
	if _arena.gate_alarm > 0.0:
		_point_at(camera, _arena.gate_point() + Vector3(0, 2.5, 0), Art.tex(&"icon-gate"), Color("ff6a5a"), true)


## 쉬는 동안 지을 수 있는 빈 자리를 알려 준다.
func _draw_pads(camera: Camera3D) -> void:
	var cost := Tower.price_of(Tower.Kind.BALLISTA, 1, _arena.boons.tower_price())
	if _arena.gems < cost:
		return
	var icon := Art.tex(&"icon-crystal")
	for t in _arena.towers:
		var spot := t.position + Vector3(0, 1.5 + 0.12 * sin(Time.get_ticks_msec() * 0.005), 0)
		var far := camera.global_position.distance_to(spot)
		if t.kind != Tower.Kind.NONE or camera.is_position_behind(spot) or far > 60.0:
			continue
		var at := camera.unproject_position(spot)
		if not Rect2(Vector2.ZERO, size).grow(60.0).has_point(at):
			continue
		var k := clampf(14.0 / far, 0.5, 1.1)
		draw_circle(at, 30.0 * k, Color(Kit.INK, 0.75))
		draw_arc(at, 30.0 * k, 0, TAU, 32, Kit.GOLD, 3.0, true)
		var s := icon.get_size() * 36.0 * k / maxf(icon.get_width(), icon.get_height())
		draw_texture_rect(icon, Rect2(at - s / 2, s), false)
		draw_colored_polygon([at + Vector2(-9, 34) * k, at + Vector2(9, 34) * k, at + Vector2(0, 48) * k], Kit.GOLD)


## 화면 밖이면 가장자리에 붙여 어느 쪽인지 알린다.
func _point_at(camera: Camera3D, spot: Vector3, icon: Texture2D, color: Color, always := false) -> void:
	var at := camera.unproject_position(spot)
	var box := Rect2(Vector2.ZERO, size).grow(-_EDGE)
	var behind := camera.is_position_behind(spot)
	if not behind and box.has_point(at) and not always:
		return
	var c := size / 2
	var dir := (at - c).normalized() * (-1.0 if behind else 1.0)
	if behind:
		dir.y = absf(dir.y) # 뒤에 있는 것은 아래쪽 가장자리로
	if behind or not box.has_point(at):
		var k := minf(box.size.x / 2 / maxf(0.001, absf(dir.x)), box.size.y / 2 / maxf(0.001, absf(dir.y)))
		at = c + dir * k
		var side := dir.orthogonal()
		draw_colored_polygon([at + dir * 56, at + dir * 34 + side * 16, at + dir * 34 - side * 16], color)
	var beat := 1.0 + 0.12 * sin(Time.get_ticks_msec() * 0.012)
	draw_circle(at, 33.0 * beat, Color(Kit.INK, 0.85))
	draw_arc(at, 33.0 * beat, 0, TAU, 32, color, 4.0, true)
	var s := icon.get_size() * 42.0 / maxf(icon.get_width(), icon.get_height())
	draw_texture_rect(icon, Rect2(at - s / 2, s), false)
