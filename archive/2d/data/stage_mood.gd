class_name StageMood
extends Resource
## 스테이지의 빛과 날씨. 좌표는 모두 폭 1936인 배경 그림 기준이다.
## Packed 배열의 기본값은 []가 아니라 타입으로 적는다. []로 적으면 내보낼 때 값이 사라진다(tests/check_export.sh).

## 모든 유닛에 곱하는 빛. 그림이 배경에서 떠 보이지 않게 한다.
@export var light := Color.WHITE
## 발걸음과 충격에 이는 먼지.
@export var dust := Color.WHITE
@export var torch := Color.ORANGE
@export var torches: PackedVector2Array = PackedVector2Array()
## 바람에 흔들리는 나무. 중심과 크기.
@export var trees: Array[Rect2] = []
@export var tree_sway: PackedFloat32Array = PackedFloat32Array()
## 펄럭이는 깃발과 현수막.
@export var cloths: Array[Rect2] = []
@export var cloth_sway: PackedFloat32Array = PackedFloat32Array()
@export var cloud_shadows := false
## 알파가 0이면 빛줄기가 없다.
@export var rays := Color(0, 0, 0, 0)
@export var haze := Color(0, 0, 0, 0)

@export_group("날씨")
@export_enum("leaf", "flake", "glow") var weather_shape := "leaf"
@export var weather_count := 30
@export var weather_size := Vector2(8, 14)
@export var weather_tints: PackedColorArray = PackedColorArray()
@export var weather_velocity := Vector2(-40, 30)
@export var weather_glow := false
