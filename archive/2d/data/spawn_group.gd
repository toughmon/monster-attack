class_name SpawnGroup
extends Resource
## 웨이브 안에서 한 레인으로 나오는 몬스터 한 무리.

@export var monster: StringName
@export_range(0, 2) var lane := 1
@export var count := 1
## 무리 안에서 한 마리씩 나오는 간격(초).
@export var gap := 1.1
## 웨이브가 시작되고 나서 나오기까지(초).
@export var at := 0.0
