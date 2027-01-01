extends TestCase
## 봇이 스테이지를 여러 번 깨 보며 난이도를 확인한다. 표로 보려면 tools/balance.gd를 쓴다.

const _RUNS := 12
const _HEAVY: Array[StringName] = [&"swordsman", &"paladin", &"dwarf-cannoneer", &"elf-archer", &"priestess"]


func run() -> void:
	_test_every_fight_ends()
	check(Trials.win_rate(Db.STAGES[0], Db.DEFAULT_PARTY, 1, _RUNS) == 1.0, "첫 스테이지는 처음 하는 사람도 깬다")
	var second := Db.STAGES[1]
	near(Trials.win_rate(second, Db.DEFAULT_PARTY, second.recommend, _RUNS), 0.8, 1.0, "%s 추천 레벨 승률" % second.title)
	for s: StageData in Db.STAGES.slice(2):
		var best := maxf(Trials.win_rate(s, Db.DEFAULT_PARTY, s.recommend, _RUNS), Trials.win_rate(s, _HEAVY, s.recommend, _RUNS))
		near(best, 0.6, 1.0, "%s 추천 레벨 승률" % s.title)
		near(Trials.win_rate(s, Db.DEFAULT_PARTY, 1, _RUNS), 0.0, 0.5, "%s 레벨 1 승률" % s.title)


## 사거리 밖의 저격형과 치유가 맞서면 끝나지 않던 적이 있다.
func _test_every_fight_ends() -> void:
	var parties: Array[Array] = [
		Db.DEFAULT_PARTY,
		[&"priestess", &"paladin", &"druid", &"assassin", &"swordsman"],
		[&"dwarf-cannoneer", &"mage", &"elf-archer", &"assassin", &"druid"],
	]
	var jobs: Array[Callable] = []
	for s in Db.STAGES:
		for p in parties:
			for level: int in [1, s.recommend + 4]:
				for skills: bool in [true, false]:
					jobs.append(Bot.play.bind(s, Array(p, TYPE_STRING_NAME, &"", null), level, 3, skills))
	for r: Dictionary in Trials.run(jobs):
		check(r.time < 600, "전투가 %d초 동안 끝나지 않았다" % r.time)
