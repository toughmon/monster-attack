class_name Reticle
extends Control
## 화면 한가운데의 조준선과 명중 표시, 맞은 방향을 알리는 붉은 호.

const _HURT_TIME := 1.1

var _spread := 0.0
var _mark := 0.0
var _mark_color := Color.WHITE
var _mark_size := 1.0
var _hot := 0.0
var _hurts: Array[Dictionary] = []
var _yaw := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func hit(hard: bool, kill: bool) -> void:
	_mark = 1.0
	_mark_color = Color("ff4a3a") if kill else Color("ffcf4a") if hard else Color.WHITE
	_mark_size = 1.5 if kill else 1.25 if hard else 1.0


## dir은 몸이 밀려난 쪽(월드).
func hurt(dir: Vector3) -> void:
	_hurts.append({ angle = atan2(-dir.x, -dir.z), left = _HURT_TIME })


func tick(dt: float, player: Player) -> void:
	_mark = maxf(0.0, _mark - dt * 5.0)
	_yaw = player.yaw
	var moving := clampf(player.velocity.length() / 8.0, 0.0, 1.0)
	var want := 5.0 + moving * 7.0 + (9.0 if player.kit.fighting() else 0.0) - (4.0 if player.aiming else 0.0)
	_spread = lerpf(_spread, want, minf(1.0, dt * 14.0))
	_hot = move_toward(_hot, 1.0 if player.kit.aim_target else 0.0, dt * 9.0)
	for i in range(_hurts.size() - 1, -1, -1):
		_hurts[i].left -= dt
		if _hurts[i].left <= 0.0:
			_hurts.remove_at(i)
	visible = not player.dead
	queue_redraw()


func _draw() -> void:
	var c := size / 2
	var color := Color(1, 1, 1, 0.95).lerp(Color("ff5a48"), _hot)
	var dark := Color(0, 0, 0, 0.55)
	draw_circle(c, 3.6, dark)
	draw_circle(c, 2.4, color)
	for i in 4:
		var d := Vector2.RIGHT.rotated(i * PI / 2)
		draw_line(c + d * (_spread + 5), c + d * (_spread + 18), dark, 6.0)
		draw_line(c + d * (_spread + 6), c + d * (_spread + 17), color, 3.0)
	if _mark > 0.0:
		var far := (12.0 + 10.0 * _mark) * _mark_size
		for i in 4:
			var d := Vector2.RIGHT.rotated(PI / 4 + i * PI / 2)
			draw_line(c + d * far, c + d * (far + 15.0 * _mark_size), Color(0, 0, 0, 0.5 * _mark), 8.0)
			draw_line(c + d * far, c + d * (far + 15.0 * _mark_size), Color(_mark_color, _mark), 4.5)
	for h in _hurts:
		# 적이 있는 쪽. 화면 위쪽이 내가 보는 쪽이다
		var a: float = -(h.angle - _yaw) - PI / 2 + PI
		var k: float = h.left / _HURT_TIME
		draw_arc(c, 190.0, a - 0.36, a + 0.36, 20, Color(1.0, 0.15, 0.08, 0.85 * k), 20.0 * k + 4.0, true)
