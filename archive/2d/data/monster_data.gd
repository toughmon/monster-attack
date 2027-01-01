class_name MonsterData
extends Resource
## 몬스터 한 종의 수치와 습성. 새 몬스터는 이 리소스와 그림, 뼈대(tools/rigs.py)를 추가해 만든다.

## 포털 색으로 예고하는 위협. 뒤로 갈수록 먼저 알린다.
enum Threat { NORMAL, SWIFT, MAGIC, ARMOR, FLY, BOSS }
enum LaneShift { NONE, DODGE, DRIFT }

const THREAT_LABEL: Array[String] = ["일반", "돌파", "마법", "장갑", "비행", "보스"]
const THREAT_COLOR: Array[Color] = [
	Color("b070ff"), Color("ffd84a"), Color("5dff7a"), Color("ff9a3c"), Color("6fd4ff"), Color("ff3a3a"),
]

@export var id: StringName
@export var title := ""
@export var threat := Threat.NORMAL

@export_group("수치")
@export var hp := 100.0
@export var atk := 10.0
@export var interval := 1.2
@export var speed := 60.0
## 이동 자세의 화면 높이(레인 원근 적용 전).
@export var height := 150.0
## 영웅을 공격하려고 멈추는 거리.
@export var reach := 100.0
@export var gate_damage := 1
@export var gold := 5
## 관통이 아닌 피해를 이 비율만큼 무시한다.
@export_range(0, 0.9, 0.05) var armor := 0.0
@export var shield := 0.0

@export_group("습성")
@export var fly := false
## 영웅을 지나쳐 성문으로 곧장 간다.
@export var rush := false
## DODGE는 막혔을 때, DRIFT는 아무 때나 레인을 바꾼다.
@export var lane_shift := LaneShift.NONE
## 레인과 상관없이 가장 약해진 영웅을 쏜다.
@export var sniper := false
## 같은 레인에서 사거리 안의 영웅을 모두 맞힌다.
@export var breath := false
## 이웃 레인의 영웅까지 휩쓴다.
@export var sweep := false
@export var charge := false
@export var summon_id: StringName
@export var summon_count := 0
@export var summon_every := 0.0

@export_group("상성")
## 영웅 id마다 받는 피해 배율. 기획서의 카운터 표다.
@export var weak_to: Dictionary[StringName, float] = {}
## 편성 화면에 보여 줄 카운터.
@export var counter := ""
