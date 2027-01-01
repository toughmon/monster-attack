class_name HeroData
extends Resource
## 조종할 영웅 한 명의 수치와 글. 싸우는 방식은 game/hero_kit.gd가 id를 보고 고른다.

const MAX_LEVEL := 20

@export var id: StringName
@export var title := ""
@export var role := ""
@export_multiline var about := ""
@export var color := Color.WHITE

@export_group("몸")
@export var hp := 300.0
@export var speed := 6.4
## 모델의 키(m).
@export var height := 1.75

@export_group("기본 공격")
@export var attack_title := ""
@export var damage := 24.0
## 초당 공격 횟수.
@export var rate := 3.0

@export_group("스킬")
@export var skill_title := ""
@export_multiline var skill_desc := ""
@export var skill_cooldown := 8.0
@export var skill_icon: StringName

@export_group("궁극기")
@export var ult_title := ""
@export_multiline var ult_desc := ""
@export var ult_icon: StringName


static func level_scale(level: int) -> float:
	return 1.0 + (level - 1) * 0.1


static func level_cost(level: int) -> int:
	return roundi(45.0 * pow(level, 1.2) / 5.0) * 5
