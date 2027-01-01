extends TestCase
## 실제 화면을 사람처럼 거쳐 가며 한 스테이지를 끝까지 한다. 오류와 노드 누수를 잡는다.

## 전투를 마치고 나갔을 때 늘어나도 되는 노드 수.
const _SLACK := 4
const _PARTIES: Array[Array] = [
	[&"swordsman", &"paladin", &"mage", &"elf-archer", &"priestess"],
	[&"assassin", &"paladin", &"mage", &"elf-archer", &"druid"],
	[&"swordsman", &"paladin", &"dwarf-cannoneer", &"elf-archer", &"druid"],
	[&"swordsman", &"paladin", &"mage", &"elf-archer", &"priestess"],
]


var _index := 0
var _save := ""


func _init(stage: int) -> void:
	_index = stage
	_save = "user://test_save_%d_%d.json" % [stage, OS.get_process_id()] # 동시에 돌려도 섞이지 않게 나눈다


func run() -> void:
	seed(int(OS.get_environment("TEST_SEED")) if OS.has_environment("TEST_SEED") else 1)
	DirAccess.remove_absolute(_save)
	Save.path = _save
	Save.reload()
	Save.sound = false
	if _index == 0:
		await _open(Nav.TITLE)
		await _tap("게임 시작")
		check(_at("stages"), "타이틀에서 스테이지로 간다")
		await _test_party()
	await _play_stage(_index)
	_test_save()
	DirAccess.remove_absolute(_save)


func _test_party() -> void:
	Nav.stage_index = 0
	await _open(Nav.PARTY)
	Save.gold = 1000
	var screen := tree.current_scene
	screen._tap_card(&"mage")
	await _frames(2)
	await _tap("파티에서 빼기")
	check(screen._party.size() == 4, "파티에서 뺀다")
	screen._depart()
	await _frames(30)
	check(_at("party"), "다섯 명이 차지 않으면 출전하지 못한다")
	screen._tap_card(&"druid")
	await _frames(2)
	await _tap("파티에 넣기")
	check(&"druid" in screen._party, "파티에 넣는다")
	screen._level_up()
	check(Save.level(&"druid") == 2 and Save.gold == 1000 - HeroData.level_cost(1), "골드로 강화한다")
	await _tap("출전!")
	check(_at("battle") and &"druid" in Save.party and &"mage" not in Save.party, "고른 파티로 출전한다")
	tree.current_scene._open_pause()
	await _frames(2)
	await _tap("나가기")
	check(_at("stages"), "일시정지에서 나간다")


func _play_stage(index: int) -> void:
	Save.set_party(Array(_PARTIES[index], TYPE_STRING_NAME, &"", null))
	for h in Db.HEROES:
		Save._levels[h.id] = Db.STAGES[index].recommend + 6
	await _open(Nav.STAGES)
	var nodes := tree.get_node_count()
	Nav.stage_index = index
	await _open(Nav.BATTLE)
	var screen := tree.current_scene
	if screen._speed == 1:
		screen._hud.speed_pressed.emit()
	await _tap("전투 시작")
	var battle: Battle = screen._battle
	var frame := 0
	while not screen._over and frame < 60 * 400:
		await tree.process_frame
		frame += 1
		if frame % 20 == 0:
			_act(screen, battle, frame)
	check(battle.phase == Battle.Phase.WON, "%s: 추천보다 6레벨 높으면 이긴다 (%s)" % [Db.STAGES[index].title, _describe(battle)])
	await _frames(120)
	check(_button("다시 하기") != null, "결과 창이 뜬다")
	check(Save.stars(Db.STAGES[index].id) > 0, "별을 저장한다")
	check(screen._fx._live.size() < 40, "효과가 쌓이지 않는다: %d개" % screen._fx._live.size())
	await _tap("다음 성문" if index + 1 < Db.STAGES.size() else "스테이지")
	check(_at("party") if index + 1 < Db.STAGES.size() else _at("stages"), "결과 창에서 다음으로 간다")
	await _open(Nav.STAGES)
	near(tree.get_node_count(), 0, nodes + _SLACK, "%s를 마친 뒤의 노드 수" % Db.STAGES[index].title)
	near(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), 0, 0, "떠도는 노드")


func _describe(b: Battle) -> String:
	var left := b.mobs.map(func(m: Mob) -> String: return "%s %d/%d x%d" % [m.data.id, m.hp, m.max_hp, m.x])
	return "단계 %d, %d초, 웨이브 %d, 성문 %d, 남은 적 %s" % [b.phase, b.time, b.wave + 1, b.gate, left]


## 사람처럼 자리도 옮기고 스킬과 궁극기를 돌아가며 쓴다.
func _act(screen: Node, battle: Battle, frame: int) -> void:
	for h in battle.heroes():
		if battle.skill_ready(h) and not battle.mobs.is_empty():
			screen._use_skill(h)
			break
	var boss := battle.mobs.any(func(m: Mob) -> bool: return m.is_boss)
	var winding := battle.mobs.any(func(m: Mob) -> bool: return m.windup > 0.0)
	# 보스가 있으면 성문 강타를 끊을 때까지 아껴 둔다
	if battle.ult >= 100.0 and (winding if boss else battle.mobs.size() > 2):
		var standing := battle.heroes().filter(func(h: Ally) -> bool: return not h.dead)
		if boss:
			standing.sort_custom(func(a: Ally, b: Ally) -> bool: return a.hero.atk > b.hero.atk)
		if standing:
			screen._select(standing[0 if boss else (frame / 20) % standing.size()], false)
			screen._use_ult()
	# 첫 웨이브 동안 첫 영웅을 이웃 칸으로 옮겼다가 되돌린다
	if battle.wave == 0 and frame % 300 == 0:
		var hero := battle.heroes()[0]
		screen._select(hero, true)
		screen._tap_slot(hero.slot + (1 if hero.slot % 2 == 0 else -1))


func _test_save() -> void:
	var gold: int = Save.gold
	var party: Array[StringName] = Save.party.duplicate()
	Save.reload()
	check(Save.gold == gold and Save.party == party, "저장한 것을 그대로 읽는다")
	var file := FileAccess.open(_save, FileAccess.WRITE)
	file.store_string('{"party": ["nobody", 3], "gold": "x", "slots": [9, 9]}')
	file.close()
	Save.reload()
	check(Save.party == Db.DEFAULT_PARTY and Save.slots.size() == 5, "깨진 저장 파일이면 기본 파티로 시작한다")


func _open(scene: String) -> void:
	tree.change_scene_to_file(scene)
	await _frames(4)


func _at(id: String) -> bool:
	return tree.current_scene != null and tree.current_scene.scene_file_path.get_file().get_basename() == id


func _frames(count: int) -> void:
	for i in count:
		await tree.process_frame


func _button(text: String) -> Button:
	for b: Button in tree.current_scene.find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree() and not b.is_queued_for_deletion():
			return b
	return null


## 글자로 버튼을 찾아 누르고 화면이 바뀔 시간을 준다.
func _tap(text: String) -> void:
	var b := _button(text)
	check(b != null and not b.disabled, "누를 수 있는 버튼이 없다: %s" % text)
	if b:
		b.pressed.emit()
		await _frames(40)
