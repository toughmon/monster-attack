class_name MonsterData
extends Resource
## 몬스터 한 종의 수치와 습성.

## 싸우는 방식. 저마다 예비 동작과 피하는 법이 다르다.
enum Move {
	MELEE, ## 다가와 친다
	LEAP, ## 몸을 던져 덮친다
	SLAM, ## 바닥에 원을 보여 주고 내려친다
	BOLT, ## 멀리서 탄을 쏜다
	SPIT, ## 부채꼴로 세 발을 뱉는다
	DIVE, ## 하늘에서 내리꽂는다
	CHARGE, ## 줄을 긋고 돌진한다
	BOSS,
}

@export var id: StringName
@export var title := ""
## 포털과 알림에 쓰는 색.
@export var color := Color("b070ff")

@export_group("몸")
@export var hp := 100.0
@export var speed := 2.6
## 모델의 키(m).
@export var height := 1.5
@export var radius := 0.5
## 넉백과 경직에 버티는 정도. 1이 보통.
@export var mass := 1.0
## 하늘을 나는 높이. 0이면 걷는다.
@export var hover := 0.0
## 체력 막대를 화면 위에 크게 띄우는 강적.
@export var elite := false
## 머리로 치는 높이의 비율. 이보다 위를 맞히면 급소다.
@export_range(0, 1, 0.01) var head := 0.66

@export_group("공격")
@export var move := Move.MELEE
@export var damage := 12.0
@export var reach := 1.4
@export var interval := 1.6
## 예비 동작(초). 플레이어가 보고 피할 시간이다.
@export var windup := 0.45
## 이 거리 안에 들어온 플레이어를 쫓는다. 0이면 성문만 본다.
@export var aggro := 9.0
@export var gate_damage := 1
@export var gold := 5

@export_group("습성")
## 정면의 공격을 이 비율만큼 막는다(방패).
@export_range(0, 0.95, 0.05) var block := 0.0
## 급소가 아닌 피해를 이 비율만큼 줄인다(장갑).
@export_range(0, 0.9, 0.05) var armor := 0.0
@export var summon: StringName
@export var summon_count := 0
@export var summon_every := 9.0
## 죽으면 이 몬스터로 갈라진다.
@export var split: StringName
@export var split_count := 0
