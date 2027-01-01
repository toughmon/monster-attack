class_name LivingUnit
extends Node2D
## 메뉴에서 숨 쉬고 망토를 날리며 서 있는 유닛. 원점이 발이다.

var _puppet: Puppet
var _motion := Puppet.Motion.new()


func _init(prefix: StringName, height: float) -> void:
	_puppet = Puppet.new(Art.rest_frame(prefix))
	_puppet.scale = Vector2.ONE * height / _puppet.size.y
	_puppet.shadow.modulate.a = 0.34
	add_child(_puppet)


func _process(delta: float) -> void:
	_motion.dt = delta
	_motion.clock += delta
	_motion.speed = 60.0 + sin(_motion.clock * 0.7) * 50.0 # 산들바람
	_puppet.move(_motion)
