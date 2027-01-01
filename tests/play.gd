extends SceneTree
## 봇이 한 판을 끝까지 둔다. 화면 없이 30프레임 고정으로 돌려 몇 초면 끝난다.
## godot --headless --fixed-fps 30 -s tests/play.gd -- <스테이지> <영웅> <레벨> [솜씨] [탑 0/1]


func _initialize() -> void:
	var a := Array(OS.get_cmdline_user_args()).filter(func(x: String) -> bool: return not x.begins_with("--"))
	await process_frame
	var save: Node = root.get_node(^"Save")
	save.path = "user://test3d.json"
	save.sound = false
	save.hero = StringName(a[1])
	save._levels[StringName(a[1])] = int(a[2])
	root.get_node(^"Nav").stage_index = int(a[0])
	change_scene_to_file("res://game/battle.tscn")
	await process_frame
	await process_frame
	var arena: Node = current_scene
	var bot: RefCounted = load("res://tests/bot.gd").new(arena, float(a[3]) if a.size() > 3 else 1.0)
	bot.build = a.size() < 5 or a[4] == "1"
	var deaths := [0]
	var was_dead := [false]
	var log_line := PackedStringArray()
	var wave := 0
	var mark := 0.0
	var ended := [false, false]
	arena.finished.connect(func(won: bool) -> void:
		ended[0] = true
		ended[1] = won)
	while not ended[0] and arena.clock < 900.0:
		await process_frame
		bot.think(1.0 / 30.0)
		if arena.player.dead and not was_dead[0]:
			deaths[0] += 1
		was_dead[0] = arena.player.dead
		if arena.director.wave != wave:
			log_line.append("%d:%ds/문%d" % [wave, int(arena.clock - mark), int(arena.gate_hp)])
			wave = arena.director.wave
			mark = arena.clock
	bot.stop()
	print("RESULT %s st%s lv%s %s  시간 %d초  웨이브 %d/%d  성문 %d  처치 %d  쓰러짐 %d  마석 %d | %s" % [a[1], a[0], a[2], "승" if ended[1] else "패", int(arena.clock), arena.director.wave, arena.director.waves(), ceili(arena.gate_hp), arena.kills, deaths[0], arena.gems, " ".join(log_line)])
	quit()
