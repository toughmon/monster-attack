class_name StageData
extends Resource
## 스테이지 하나. 길과 탑 자리의 좌표는 (x, z) 미터이고, 성문은 z = 34, 포털은 북쪽(-z)에 있다.

@export var id: StringName
@export var title := ""
@export var subtitle := ""
@export var picture: Texture2D
@export var recommend := 1
@export var clear_gold := 200
@export var hp_scale := 1.0
@export var damage_scale := 1.0
## 스테이지 카드에 소개할 몬스터.
@export var cast: Array[StringName] = []
@export var waves: Array[WaveData] = []

@export_group("지형")
@export var path_left: PackedVector2Array = PackedVector2Array()
@export var path_center: PackedVector2Array = PackedVector2Array()
@export var path_right: PackedVector2Array = PackedVector2Array()
@export var pads: PackedVector2Array = PackedVector2Array()
@export var map_seed := 1

@export_group("모습")
@export var ground: Texture2D
@export var path: Texture2D
@export var cliff: Texture2D
@export var grass_colors: PackedColorArray = PackedColorArray()
## 풀이 우거진 정도.
@export var grass_density := 1.0
## 숲을 이루는 키 큰 소품과 바닥에 흩어 놓는 작은 소품.
@export var tall: Array[StringName] = []
@export var small: Array[StringName] = []
@export var sky_top := Color("3f86e0")
@export var sky_horizon := Color("cfe6f5")
@export var sun_color := Color("fff0d0")
@export var sun_energy := 1.3
## 해의 높이와 방향(도).
@export var sun_angle := Vector2(-48, 35)
@export var ambient := Color("9fb6d8")
@export var fog := Color("c8dcec")
@export var fog_density := 0.006
@export_enum("leaf", "flake", "ember", "dust") var weather := "leaf"


func paths() -> Array[PackedVector2Array]:
	return [path_left, path_center, path_right]
