class_name Body
extends RefCounted
## 전투에서 체력이 있는 것들의 공통 상태.

var id := 0
var lane := 0
var x := 0.0
var hp := 0.0
var max_hp := 0.0
var atk := 0.0
var cd := 0.0
var shield := 0.0
var stun := 0.0
var dead := false


func hp_ratio() -> float:
	return hp / max_hp
