extends Node
## 골드, 영웅 레벨, 별, 고른 영웅과 설정을 user://에 저장한다.

## 테스트는 다른 파일로 바꿔서 실제 저장을 건드리지 않는다.
var path := "user://save3d.json"

var gold := 0
var sound := true
var hero: StringName = &"elf-archer"
## 시점 감도. 1이 기본.
var sensitivity := 1.0

var _levels: Dictionary[StringName, int] = {}
var _stars: Dictionary[StringName, int] = {}


func _ready() -> void:
	reload()


func level(id: StringName) -> int:
	return _levels.get(id, 1)


func stars(stage: StringName) -> int:
	return _stars.get(stage, 0)


func unlocked(index: int) -> bool:
	return index == 0 or stars(Db.STAGES[index - 1].id) > 0


func set_hero(id: StringName) -> void:
	hero = id
	write()


func set_sound(on: bool) -> void:
	sound = on
	write()


func level_up(id: StringName) -> bool:
	var lv := level(id)
	var cost := HeroData.level_cost(lv)
	if lv >= HeroData.MAX_LEVEL or gold < cost:
		return false
	gold -= cost
	_levels[id] = lv + 1
	write()
	return true


func finish(stage: StringName, got_stars: int, got_gold: int) -> void:
	gold += got_gold
	_stars[stage] = maxi(stars(stage), got_stars)
	write()


func reload() -> void:
	gold = 0
	sound = true
	hero = &"elf-archer"
	sensitivity = 1.0
	_levels.clear()
	_stars.clear()
	var text := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var raw: Variant = JSON.parse_string(text) if text else null
	if raw is not Dictionary: # 첫 실행이거나 깨진 파일이면 새로 시작한다
		return
	gold = maxi(0, int(_number(raw.get("gold"))))
	sound = raw.get("sound", true) == true
	sensitivity = clampf(_number(raw.get("sensitivity"), 1.0), 0.2, 3.0)
	var chosen: Variant = raw.get("hero")
	if chosen is String and Db.hero(chosen):
		hero = StringName(chosen)
	var levels: Variant = raw.get("levels")
	if levels is Dictionary:
		for id: String in levels:
			if Db.hero(id):
				_levels[StringName(id)] = clampi(int(_number(levels[id])), 1, HeroData.MAX_LEVEL)
	var won: Variant = raw.get("stars")
	if won is Dictionary:
		for id: String in won:
			_stars[StringName(id)] = clampi(int(_number(won[id])), 0, 3)


func _number(v: Variant, fallback := 0.0) -> float:
	return float(v) if v is float or v is int else fallback


func write() -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("저장하지 못했다: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify({
		gold = gold, sound = sound, hero = hero, sensitivity = sensitivity, levels = _levels, stars = _stars,
	}))
