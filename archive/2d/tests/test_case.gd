class_name TestCase
extends RefCounted
## 테스트 묶음 하나. run()을 덮어쓰고 check로 확인한다.

var tree: SceneTree
var checks := 0
var failures: Array[String] = []


func run() -> void:
	pass


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures.append(what)


func near(value: float, low: float, high: float, what: String) -> void:
	check(value >= low and value <= high, "%s: %s는 %s~%s를 벗어난다" % [what, value, low, high])
