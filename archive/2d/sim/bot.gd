class_name Bot
extends RefCounted
## 평범한 사람처럼 스테이지를 깨 보는 자동 플레이. 밸런스를 재는 데 쓴다.


## { won, wave, gate, stars, gold, time, downs }
static func play(stage: StageData, party: Array[StringName], level: int, rng_seed := 1, use_skills := true) -> Dictionary:
	var slots := Battle.default_slots(party)
	var members: Array[Dictionary] = []
	for i in party.size():
		members.append({ hero = Db.hero(party[i]), level = level, slot = slots[i] })
	var b := Battle.new(stage, members, rng_seed)
	b.start()
	const DT := 1.0 / 60.0 # 화면과 같은 걸음. 성기게 돌리면 실제보다 쉽게 나온다
	var think := 0.0
	var downs := 0
	while b.phase != Battle.Phase.WON and b.phase != Battle.Phase.LOST and b.time < 900.0:
		b.step(DT)
		for e in b.events:
			if e.t == &"down":
				downs += 1
		b.events.clear()
		think -= DT
		if think > 0.0 or not use_skills:
			continue
		think = 1.0 # 사람 손은 1초에 한 번쯤 판단한다
		_decide(b)
	return {
		won = b.phase == Battle.Phase.WON, wave = b.wave + 1, gate = b.gate, stars = b.stars(),
		gold = b.gold, time = roundi(b.time), downs = downs,
	}


static func _decide(b: Battle) -> void:
	var heroes := b.heroes()
	var hurt := 0
	for h in heroes:
		if h.dead or h.hp < h.max_hp * 0.6:
			hurt += 1
	for h in heroes:
		if b.skill_ready(h) and (h.hero.id != &"priestess" or hurt > 0):
			if b.cast_skill(h.id):
				return
			break
	var crowd := 0.0
	var windup := false
	for m in b.mobs:
		crowd += minf(6.0, 1.0 + m.max_hp / 400.0)
		windup = windup or m.windup > 0.0
	if b.ult >= 100.0 and (crowd >= 7.0 or windup):
		var caster: Ally = null
		for h in heroes:
			if not h.dead and (caster == null or h.hero.atk > caster.hero.atk):
				caster = h
		if caster != null:
			b.cast_ult(caster.id)
