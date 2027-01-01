class_name StageData
extends Resource
## 스테이지 하나. 웨이브는 인스펙터에서 바로 고칠 수 있다.

@export var id: StringName
@export var title := ""
@export var subtitle := ""
@export var background: Texture2D
@export var mood: StageMood
@export var hp_scale := 1.0
@export var atk_scale := 1.0
@export var recommend := 1
@export var clear_gold := 200
## 스테이지 카드와 편성 화면에 소개할 몬스터.
@export var cast: Array[StringName] = []
@export var waves: Array[WaveData] = []

@export_group("얼음판")
## 이 구간에서는 지상 몬스터가 느려진다. 길이가 0이면 없다.
@export var ice_from := 0.0
@export var ice_to := 0.0
@export var ice_slow := 0.6


func has_ice() -> bool:
	return ice_to > ice_from
