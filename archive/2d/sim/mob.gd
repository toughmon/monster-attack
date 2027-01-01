class_name Mob
extends Body

var data: MonsterData
## 레인을 바꾸는 동안 떠나온 레인.
var from_lane := 0
var shift_t := 0.0
var shift_cd := 0.0
var shifts := 0
var slow_t := 0.0
var slow := 1.0
var rooted := 0.0
var armor_break := 0.0
var summon_cd := INF
var charging := false
var charged := false
var at_gate := false
var age := 0.0
## 무리가 한 점에 겹치지 않도록 멈추는 거리를 흩뜨린다.
var spread := 0.0

# 보스 전용
var is_boss := false
## 성문 강타를 모으는 중이면 남은 시간.
var windup := 0.0
var next_slam := 14.0
## 모으는 동안 받은 피해. need를 넘으면 끊긴다.
var taken := 0.0
var need := 0.0
var enraged := false


## 레인을 바꾼 정도(0~1).
func shift_progress() -> float:
	return 1.0 - shift_t / Battle.LANE_SHIFT_TIME
