class_name SpawnGroup
extends Resource
## 웨이브 안에서 한 포털로 나오는 몬스터 한 무리.

@export var monster: StringName
@export_range(0, 2) var portal := 1
@export var count := 1
@export var gap := 0.8
## 웨이브가 시작되고 나서 나오기까지(초).
@export var at := 0.0
