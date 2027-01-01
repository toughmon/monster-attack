class_name Actor
extends Node3D
## 전장에 서 있는 것들의 공통점. 몸은 세로로 선 캡슐로 본다.

var arena: Arena
var rig: Rig
var hp := 1.0
var max_hp := 1.0
var radius := 0.45
var tall := 1.7
var velocity := Vector3.ZERO
var dead := false
var grounded := true


func chest() -> Vector3:
	return position + Vector3(0, tall * 0.55, 0)


func flat_to(other: Vector3) -> Vector3:
	return Vector3(other.x - position.x, 0, other.z - position.z)


## 몸이 바라보는 쪽(수평).
func facing() -> Vector3:
	return -global_basis.z


## dir을 보도록 초당 rate(라디안)까지 돌린다.
func turn_to(dir: Vector3, rate: float, dt: float) -> void:
	if dir.length_squared() > 0.0001:
		rotation.y = rotate_toward(rotation.y, atan2(-dir.x, -dir.z), rate * dt)


## from에서 to로 가는 반지름 r의 공이 이 몸에 닿는 곳. 안 닿으면 INF.
func swept(from: Vector3, to: Vector3, r: float) -> Vector3:
	var low := position + Vector3(0, minf(radius, tall * 0.4), 0)
	var high := position + Vector3(0, maxf(tall - radius * 0.6, tall * 0.5), 0)
	var near := Geometry3D.get_closest_points_between_segments(from, to, low, high)
	return near[0] if near[0].distance_to(near[1]) <= radius + r else Vector3.INF
