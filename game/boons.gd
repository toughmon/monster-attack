class_name Boons
extends RefCounted
## 웨이브를 막을 때마다 고르는 강화. 같은 것을 거듭 고르면 쌓인다.

## id: [이름, 설명, 아이콘, 최대 횟수]. 아이콘은 Art의 그림 이름이다.
const LIST: Dictionary[StringName, Array] = {
	&"rate": ["속사", "공격 속도 +18%", "btn-forward", 5],
	&"power": ["강타", "공격력 +20%", "fx-explosion", 5],
	&"split": ["갈래", "투사체가 하나 더 나간다", "fx-arrow-rain", 2],
	&"pierce": ["관통", "투사체가 적 하나를 더 뚫는다", "fx-arrow", 3],
	&"crit": ["급소", "치명타 확률 +12%, 급소 피해 증가", "icon-skull", 4],
	&"burn": ["화상", "공격이 적을 불태운다", "fx-flame", 3],
	&"frost": ["서리", "공격이 적을 느리게 한다", "fx-ice", 2],
	&"chain": ["연쇄 번개", "공격이 가끔 주위로 번개를 튀긴다", "fx-lightning", 3],
	&"corpse": ["시체 폭발", "쓰러뜨린 적이 터진다", "fx-fireball", 3],
	&"leech": ["흡혈", "처치할 때마다 체력을 얻는다", "fx-heal", 3],
	&"wind": ["질풍", "이동 속도 +10%, 회피가 빨리 찬다", "btn-forward", 3],
	&"focus": ["집중", "스킬 재사용 -18%", "fx-holy-sword", 3],
	&"rapture": ["환희", "궁극기가 35% 빨리 찬다", "icon-star", 3],
	&"vigor": ["강철 몸", "최대 체력 +25%, 모두 회복", "icon-potion", 4],
	&"mason": ["건축가", "탑 공격력 +35%, 건설비 -10%", "icon-gate", 3],
	&"mend": ["성문 수리", "성문을 20 고친다", "icon-shield", 9],
}

var _stacks: Dictionary[StringName, int] = {}


func count(id: StringName) -> int:
	return _stacks.get(id, 0)


func add(id: StringName) -> void:
	_stacks[id] = count(id) + 1


func taken() -> Dictionary[StringName, int]:
	return _stacks


## 아직 더 쌓을 수 있는 것 중에서 서로 다른 세 가지.
func offer(rng: RandomNumberGenerator, gate_hurt: bool) -> Array[StringName]:
	var pool: Array[StringName] = []
	for id in LIST:
		if count(id) < LIST[id][3] and (id != &"mend" or gate_hurt):
			pool.append(id)
	var picked: Array[StringName] = []
	while picked.size() < 3 and not pool.is_empty():
		picked.append(pool.pop_at(rng.randi() % pool.size()))
	return picked


func damage() -> float:
	return 1.0 + 0.2 * count(&"power")


func rate() -> float:
	return 1.0 + 0.18 * count(&"rate")


func speed() -> float:
	return 1.0 + 0.1 * count(&"wind")


func cooldown() -> float:
	return pow(0.82, count(&"focus"))


func crit_chance() -> float:
	return 0.05 + 0.12 * count(&"crit")


func crit_power() -> float:
	return 1.8 + 0.2 * count(&"crit")


func tower_damage() -> float:
	return 1.0 + 0.35 * count(&"mason")


func tower_price() -> float:
	return 1.0 - 0.1 * count(&"mason")
