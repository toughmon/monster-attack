class_name Db
extends RefCounted
## 영웅, 몬스터, 스테이지 리소스를 이름으로 찾는 곳.
## 오토로드가 아니라 정적 클래스라서 화면 없는 시뮬레이션과 테스트에서도 그대로 쓴다.

const HEROES: Array[HeroData] = [
	preload("res://data/heroes/swordsman.tres"),
	preload("res://data/heroes/paladin.tres"),
	preload("res://data/heroes/mage.tres"),
	preload("res://data/heroes/elf_archer.tres"),
	preload("res://data/heroes/dwarf_cannoneer.tres"),
	preload("res://data/heroes/assassin.tres"),
	preload("res://data/heroes/priestess.tres"),
	preload("res://data/heroes/druid.tres"),
]
const MONSTERS: Array[MonsterData] = [
	preload("res://data/monsters/slime.tres"),
	preload("res://data/monsters/goblin.tres"),
	preload("res://data/monsters/skeleton.tres"),
	preload("res://data/monsters/orc.tres"),
	preload("res://data/monsters/harpy.tres"),
	preload("res://data/monsters/mimic.tres"),
	preload("res://data/monsters/dark_mage.tres"),
	preload("res://data/monsters/golem.tres"),
	preload("res://data/monsters/wyvern.tres"),
	preload("res://data/monsters/lich.tres"),
	preload("res://data/monsters/hydra.tres"),
	preload("res://data/monsters/shadow_knight.tres"),
	preload("res://data/monsters/boss.tres"),
]
const STAGES: Array[StageData] = [
	preload("res://data/stages/grassland.tres"),
	preload("res://data/stages/canyon.tres"),
	preload("res://data/stages/snow.tres"),
	preload("res://data/stages/lava.tres"),
]
const DEFAULT_PARTY: Array[StringName] = [&"swordsman", &"paladin", &"mage", &"elf-archer", &"priestess"]

static var _heroes := _index(HEROES)
static var _monsters := _index(MONSTERS)


static func hero(id: StringName) -> HeroData:
	return _heroes.get(id)


static func monster(id: StringName) -> MonsterData:
	return _monsters.get(id)


static func _index(list: Array) -> Dictionary[StringName, Resource]:
	var map: Dictionary[StringName, Resource] = {}
	for r in list:
		map[r.id] = r
	return map
