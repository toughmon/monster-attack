class_name HeroData
extends Resource
## 영웅 한 명의 수치와 글. 밸런스는 data/heroes/*.tres에서만 고친다.

## 기본 공격의 종류. 사거리, 투사체, 궤적 효과가 여기에 따라 달라진다.
enum Attack { SLASH, BASH, FIRE, ARROW, CANNON, STAB, HOLY, VINE }

const MAX_LEVEL := 20

## 그림 이름과 저장 데이터에 쓰는 이름. 바꾸면 세이브가 끊긴다.
@export var id: StringName
@export var title := ""
@export var role := ""
@export var color := Color.WHITE

@export_group("전투")
@export var hp := 600.0
@export var atk := 40.0
## 기본 공격 간격(초).
@export var interval := 1.0
@export var reach := 200.0
## 위아래로 몇 레인까지 닿는지.
@export_range(0, 2) var lane_reach := 0
@export var hits_air := false
## 받는 피해를 이 비율만큼 무시한다.
@export_range(0, 0.9, 0.05) var guard := 0.0
@export var attack := Attack.SLASH
## 기본 배치에서 앞줄에 서는지.
@export var front_row := false

@export_group("스킬")
@export var skill_title := ""
@export_multiline var skill_desc := ""
@export var skill_cooldown := 10.0

@export_group("궁극기")
@export var ult_title := ""
@export_multiline var ult_desc := ""
## assets/fx 아틀라스의 그림 이름.
@export var ult_icon: StringName


static func level_scale(level: int) -> float:
	return 1.0 + (level - 1) * 0.12


static func level_cost(level: int) -> int:
	return roundi(45.0 * pow(level, 1.2) / 5.0) * 5
