extends TestCase
## 만들어 둔 그림과 데이터가 서로 맞는지 확인한다.


func run() -> void:
	var resting: Array[StringName] = []
	for h in Db.HEROES:
		for id in ["hero-%s-idle" % h.id, "hero-%s-attack" % h.id, "face-%s" % h.id, h.ult_icon]:
			check(Art.has(id), "그림이 없다: %s" % id)
		resting.append("hero-%s-idle" % h.id)
	for m in Db.MONSTERS:
		var rest := Art.rest_frame("monster-%s" % m.id)
		check(Art.has(rest), "그림이 없다: monster-%s" % m.id)
		check(m.id == &"boss" or Art.has("monster-%s-attack" % m.id), "공격 그림이 없다: %s" % m.id)
		resting.append(rest)
		for hero in m.weak_to:
			check(Db.hero(hero) != null, "%s의 상성에 없는 영웅: %s" % [m.id, hero])
	for id in resting:
		_check_rig(id)
	_check_stages()


func _check_rig(id: StringName) -> void:
	var f := Art.frame(id)
	var pivot: Vector2 = f.pivot / f.rect.size
	check(pivot.y > 0.9 and pivot.x > 0.15 and pivot.x < 0.85, "%s: 발 위치가 이상하다 %s" % [id, pivot])
	var rig := Art.rig(id)
	check(not rig.is_empty(), "%s: 뼈대가 없다" % id)
	if rig.is_empty():
		return
	check(rig.b.size() <= UnitSkin.MAX_BONES, "%s: 셰이더가 받는 것보다 뼈가 많다" % id)
	check(rig.s.size() * 2 == rig.v.size(), "%s: 정점과 무게의 수가 다르다" % id)
	for i in rig.b.size():
		check(rig.b[i].p < i, "%s: %s의 부모가 먼저 풀려야 한다" % [id, rig.b[i].n])
	for s: Array in rig.s:
		var sum := 0.0
		var ok := s.size() <= 6 # 셰이더는 정점마다 뼈를 셋까지 섞는다
		for i in range(0, s.size(), 2):
			ok = ok and s[i] < rig.b.size()
			sum += s[i + 1]
		if not ok or absf(sum - 255.0) > 8.0:
			check(false, "%s: 무게가 잘못됐다 %s" % [id, s])
			return


func _check_stages() -> void:
	for s in Db.STAGES:
		check(s.background != null and s.mood != null, "%s: 배경이나 분위기가 없다" % s.id)
		check(s.cast.size() == 5, "%s: 소개할 몬스터는 다섯이다" % s.id)
		check(s.mood.trees.size() == s.mood.tree_sway.size() and s.mood.cloths.size() == s.mood.cloth_sway.size(), "%s: 흔들림 개수가 다르다" % s.id)
		for w in s.waves:
			for g in w.groups:
				check(Db.monster(g.monster) != null and g.lane in [0, 1, 2], "%s: 잘못된 무리 %s" % [s.id, g.monster])
