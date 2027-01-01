extends Node
## 골드, 영웅 레벨, 별, 편성을 user://에 저장한다.

## 테스트는 다른 파일로 바꿔서 실제 저장을 건드리지 않는다.
var path := "user://save.json"

var gold := 0
var sound := true
var party: Array[StringName] = []
## party와 같은 순서의 배치 칸.
var slots: Array[int] = []

var _levels: Dictionary[StringName, int] = {}
var _stars: Dictionary[StringName, int] = {}
var _tips: Array[StringName] = []


func _ready() -> void:
	reload()


func level(hero: StringName) -> int:
	return _levels.get(hero, 1)


func stars(stage: StringName) -> int:
	return _stars.get(stage, 0)


func unlocked(index: int) -> bool:
	return index == 0 or stars(Db.STAGES[index - 1].id) > 0


func set_party(heroes: Array[StringName]) -> void:
	party = heroes.duplicate()
	slots = Battle.default_slots(party)
	_write()


func set_slots(list: Array[int]) -> void:
	slots = list
	_write()


func set_sound(on: bool) -> void:
	sound = on
	_write()


func level_up(hero: StringName) -> bool:
	var lv := level(hero)
	var cost := HeroData.level_cost(lv)
	if lv >= HeroData.MAX_LEVEL or gold < cost:
		return false
	gold -= cost
	_levels[hero] = lv + 1
	_write()
	return true


func finish(stage: StringName, got_stars: int, got_gold: int) -> void:
	gold += got_gold
	_stars[stage] = maxi(stars(stage), got_stars)
	_write()


## 이 안내를 처음 보여 주는 것이면 true.
func first_time(tip: StringName) -> bool:
	if tip in _tips:
		return false
	_tips.append(tip)
	_write()
	return true


func reload() -> void:
	gold = 0
	_levels.clear()
	_stars.clear()
	_tips.clear()
	party = Db.DEFAULT_PARTY.duplicate()
	slots = Battle.default_slots(party)
	var text := FileAccess.get_file_as_string(path)
	var raw: Variant = JSON.parse_string(text) if text else null
	if raw is not Dictionary: # 첫 실행이거나 깨진 파일이면 새로 시작한다
		return
	var number := func(v: Variant) -> int: return int(v) if v is float or v is int else 0
	gold = number.call(raw.get("gold"))
	sound = raw.get("sound", true) == true
	var levels: Variant = raw.get("levels")
	if levels is Dictionary:
		for id: String in levels:
			if Db.hero(id):
				_levels[StringName(id)] = clampi(number.call(levels[id]), 1, HeroData.MAX_LEVEL)
	var won: Variant = raw.get("stars")
	if won is Dictionary:
		for id: String in won:
			_stars[StringName(id)] = clampi(number.call(won[id]), 0, 3)
	for id: String in _strings(raw.get("tips")):
		_tips.append(StringName(id))
	var saved: Array[StringName] = []
	for id: String in _strings(raw.get("party")):
		if Db.hero(id) and StringName(id) not in saved:
			saved.append(StringName(id))
	if saved.size() != Db.DEFAULT_PARTY.size():
		return
	party = saved
	slots = Battle.default_slots(party)
	var placed: Array[int] = []
	var spots: Variant = raw.get("slots")
	for s: Variant in spots if spots is Array else []:
		if (s is float or s is int) and s >= 0 and s < Field.SLOT_X.size() and int(s) not in placed:
			placed.append(int(s))
	if placed.size() == party.size():
		slots = placed


func _strings(list: Variant) -> Array:
	return list.filter(func(v: Variant) -> bool: return v is String) if list is Array else []


func _write() -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("저장하지 못했다: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify({
		gold = gold, sound = sound, party = party, slots = slots, levels = _levels, stars = _stars, tips = _tips,
	}))
