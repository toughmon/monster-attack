extends TestCase
## 화면 없이 전투 규칙만 확인한다.

const _DT := 1.0 / 60.0


func run() -> void:
	_test_determinism()
	_test_slots()
	_test_swap()
	_test_counters()
	_test_sanctuary()
	_test_revive()
	_test_boss()


## 시험용 스테이지에서 바로 시작한 전투. groups의 원소는 [몬스터, 레인, 수, 간격].
func _fight(party: Array[StringName], groups: Array[Array], level := 1) -> Battle:
	var wave := WaveData.new()
	for g in groups:
		var s := SpawnGroup.new()
		s.monster = g[0]
		s.lane = g[1]
		s.count = g[2]
		s.gap = g[3]
		wave.groups.append(s)
	var stage := StageData.new()
	stage.waves = [wave]
	var slots := Battle.default_slots(party)
	var members: Array[Dictionary] = []
	for i in party.size():
		members.append({ hero = Db.hero(party[i]), level = level, slot = slots[i] })
	var b := Battle.new(stage, members, 7)
	b.start()
	return b


## done이 참이 되거나 시간이 다 될 때까지 돌리고, 그동안의 사건을 모두 돌려준다.
func _advance(b: Battle, seconds: float, done := func() -> bool: return false) -> Array[Dictionary]:
	var log: Array[Dictionary] = []
	var t := 0.0
	while t < seconds and not done.call():
		b.step(_DT)
		log.append_array(b.events)
		b.events.clear()
		t += _DT
	return log


func _saw(log: Array[Dictionary], type: StringName, key := &"", value: Variant = null) -> bool:
	return log.any(func(e: Dictionary) -> bool: return e.t == type and (key == &"" or e.get(key) == value))


func _test_determinism() -> void:
	var a := Bot.play(Db.STAGES[1], Db.DEFAULT_PARTY, 3, 42)
	check(a == Bot.play(Db.STAGES[1], Db.DEFAULT_PARTY, 3, 42), "씨앗이 같으면 전투도 같다")


func _test_slots() -> void:
	for party: Array[StringName] in [Db.DEFAULT_PARTY, [&"elf-archer", &"dwarf-cannoneer", &"assassin", &"priestess", &"druid"] as Array[StringName]]:
		var slots := Battle.default_slots(party)
		var seen := {}
		for s in slots:
			seen[s] = true
		check(seen.size() == party.size(), "영웅마다 다른 칸에 선다")
	check(Battle.default_slots([&"swordsman"])[0] % 2 == 1, "근접 영웅은 앞줄에 선다")


func _test_swap() -> void:
	var b := _fight(Db.DEFAULT_PARTY, [])
	var a := b.heroes()[0]
	var c := b.heroes()[1]
	var from := a.slot
	var to := c.slot
	check(b.move_hero(a.id, to) and a.slot == to and c.slot == from, "찬 칸으로 옮기면 자리를 맞바꾼다")
	check(a.lane == Field.SLOT_LANE[to], "칸을 옮기면 레인도 바뀐다")
	check(not b.move_hero(a.id, from), "옮긴 직후에는 다시 옮기지 못한다")


func _test_counters() -> void:
	var b := _fight([&"swordsman"], [[&"harpy", 1, 1, 1.0]])
	var log := _advance(b, 60.0, func() -> bool: return b.phase == Battle.Phase.WON)
	check(b.phase == Battle.Phase.WON and _saw(log, &"gate") and _saw(log, &"zap"), "대공 영웅이 없어도 수정이 비행 몬스터를 잡는다")

	b = _fight([&"paladin"], [[&"goblin", 1, 1, 1.0]])
	_advance(b, 30.0, func() -> bool: return not b.mobs.is_empty() and b.mobs[0].lane != 1)
	check(b.mobs[0].lane != 1, "고블린은 막힌 레인을 피한다")

	b = _fight([&"paladin"], [[&"mimic", 1, 1, 1.0]])
	log = _advance(b, 40.0, func() -> bool: return b.gate < Battle.GATE_MAX)
	check(b.gate < Battle.GATE_MAX and not _saw(log, &"hit", &"kind", &"hero"), "미믹은 영웅을 지나쳐 성문으로 간다")

	check(_first_hit_ratio(&"elf-archer") < 0.5, "골렘의 장갑은 화살을 막는다")
	check(_first_hit_ratio(&"dwarf-cannoneer") > 1.3, "포탄은 장갑을 뚫는다")


## 골렘이 처음 맞은 피해를 영웅의 공격력으로 나눈 값.
func _first_hit_ratio(hero: StringName) -> float:
	var b := _fight([hero], [[&"golem", 1, 1, 1.0]])
	var log := _advance(b, 60.0, func() -> bool: return not b.mobs.is_empty() and b.mobs[0].hp < b.mobs[0].max_hp)
	for e in log:
		if e.t == &"hit" and e.kind == &"mob":
			return e.amount / Db.hero(hero).atk
	return 0.0


func _test_sanctuary() -> void:
	var b := _fight([&"paladin"], [[&"mimic", 1, 2, 0.5], [&"orc", 1, 1, 1.0]])
	_advance(b, 60.0, func() -> bool: return b.gate < Battle.GATE_MAX)
	b.ult = 100.0
	check(b.cast_ult(b.heroes()[0].id), "게이지가 차면 궁극기를 쓴다")
	var gate := b.gate
	var log := _advance(b, 5.5)
	check(b.gate == gate and not _saw(log, &"hit", &"kind", &"hero"), "빛의 성역 안에서는 성문도 영웅도 다치지 않는다")


func _test_revive() -> void:
	var b := _fight([&"priestess", &"swordsman"], [[&"slime", 0, 1, 1.0]])
	_advance(b, 2.5)
	var fallen := b.heroes()[1]
	fallen.dead = true
	fallen.hp = 0.0
	fallen.revive_in = 14.0
	b.ult = 100.0
	b.cast_ult(b.heroes()[0].id)
	check(not fallen.dead and fallen.hp == fallen.max_hp, "부활의 빛은 쓰러진 영웅을 바로 일으킨다")
	fallen.dead = true
	fallen.hp = 0.0
	fallen.revive_in = 3.0
	_advance(b, 3.2, func() -> bool: return not fallen.dead)
	check(not fallen.dead, "쓰러진 영웅은 시간이 지나면 돌아온다")


func _test_boss() -> void:
	var winding := func(b: Battle) -> bool: return not b.mobs.is_empty() and b.mobs[0].windup > 0.0
	var idle := _fight([&"priestess"], [[&"boss", 1, 1, 1.0]])
	_advance(idle, 90.0, winding.bind(idle))
	check(_saw(_advance(idle, 3.5), &"boss", &"what", &"slam") and idle.gate == 17, "막지 못한 성문 강타는 성문을 3 깎는다")

	var busy := _fight([&"swordsman"], [[&"boss", 1, 1, 1.0]], 20)
	_advance(busy, 90.0, winding.bind(busy))
	busy.ult = 100.0
	busy.cast_ult(busy.heroes()[0].id)
	check(_saw(_advance(busy, 2.0), &"boss", &"what", &"stagger") and busy.gate == Battle.GATE_MAX, "피해를 몰아치면 성문 강타가 끊긴다")
