class_name Field
extends RefCounted
## 전장의 자리. 1920x1080 기준 좌표다.

const WIDTH := 1920.0
const HEIGHT := 1080.0
## 배경 그림을 이만큼 올려서 앞 레인이 카드 패널에 가리지 않게 한다.
const BG_Y := -130.0
const PANEL_Y := 888.0

const LANE_Y: Array[float] = [540.0, 645.0, 800.0]
## 멀리 있는 레인일수록 유닛이 작다.
const LANE_SCALE: Array[float] = [0.86, 0.93, 1.05]
## 몬스터가 여기까지 오면 성문을 때린다.
const GATE_X: Array[float] = [455.0, 365.0, 315.0]
const SPAWN_X: Array[float] = [1700.0, 1740.0, 1810.0]

## 배치 칸 6개. 2열 x 3레인이고 짝수가 뒷줄이다.
const SLOT_LANE: Array[int] = [0, 0, 1, 1, 2, 2]
const SLOT_X: Array[float] = [610.0, 815.0, 530.0, 755.0, 455.0, 695.0]
