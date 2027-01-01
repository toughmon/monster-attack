class_name WaveData
extends Resource

@export var groups: Array[SpawnGroup] = []


func total() -> int:
	var n := 0
	for g in groups:
		n += g.count
	return n
