extends SceneTree
## 스테이지, 파티, 레벨별 승률 표.
## 실행: godot --headless --path . -s res://tools/balance.gd -- 12   (뒤의 수는 칸마다 돌리는 판 수)

const _PARTIES: Dictionary[String, Array] = {
	"기본": [&"swordsman", &"paladin", &"mage", &"elf-archer", &"priestess"],
	"포수": [&"swordsman", &"paladin", &"dwarf-cannoneer", &"elf-archer", &"priestess"],
	"암살": [&"assassin", &"paladin", &"mage", &"elf-archer", &"druid"],
	"대공 없음": [&"swordsman", &"paladin", &"dwarf-cannoneer", &"assassin", &"druid"],
}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var runs := maxi(1, args[0].to_int()) if args else 12
	print("칸마다 %d판: 승률, 도달 웨이브, 남은 성문, 쓰러진 횟수, 걸린 시간" % runs)
	for s in Db.STAGES:
		print("\n%s (추천 레벨 %d)" % [s.title, s.recommend])
		var levels := {}
		for level: int in [1, maxi(1, s.recommend - 2), s.recommend, s.recommend + 3]:
			levels[level] = true
		for title in _PARTIES:
			var cells: Array[String] = []
			for level: int in levels:
				var results := Trials.many(s, Array(_PARTIES[title], TYPE_STRING_NAME, &"", null), level, runs)
				cells.append("Lv%-2d %3d%% w%.1f %4.1f %4.1f %3d초" % [
					level, roundi(_mean(results, &"won") * 100.0), _mean(results, &"wave"), _mean(results, &"gate"), _mean(results, &"downs"), roundi(_mean(results, &"time")),
				])
			print("  ", " | ".join(cells), "  ", title)
	quit()


func _mean(results: Array, key: StringName) -> float:
	var sum := 0.0
	for r: Dictionary in results:
		sum += float(r[key])
	return sum / results.size()
