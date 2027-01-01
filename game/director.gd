class_name Director
extends RefCounted
## 웨이브 진행. 쉬는 시간, 포털에서 내보내기, 강화 고르기, 이기는 때를 정한다.

const FIRST_REST := 16.0
const REST := 11.0
## 한꺼번에 살아 있는 몬스터가 이보다 많으면 포털이 잠깐 기다린다.
const _CROWD := 44
## 쉬는 시간을 줄여 일찍 부르면 남은 1초마다 얻는 마석.
const _HASTE := 3

var arena: Arena
## 지금 웨이브. 0이면 아직 시작 전.
var wave := 0
var resting := true
var rest := FIRST_REST
var total := 0

var _queue: Array[Dictionary] = []
var _t := 0.0


func _init(a: Arena) -> void:
	arena = a


func waves() -> int:
	return arena.stage.waves.size()


func last() -> bool:
	return wave >= waves()


func tick(dt: float) -> void:
	if resting:
		rest -= dt
		if Controls.hit(&"call") and rest > 1.0:
			arena.gems += roundi(rest) * _HASTE
			arena.hud.toast("일찍 불렀다!  마석 +%d" % (roundi(rest) * _HASTE))
			rest = 0.0
		if rest <= 0.0:
			_begin()
		return
	_t += dt
	while not _queue.is_empty() and _queue[0].at <= _t and arena.alive() < _CROWD:
		var q: Dictionary = _queue.pop_front()
		_send(q)
	if _queue.is_empty() and arena.alive() == 0:
		_clear()


## 아직 안 나온 것까지 합해 남은 수.
func left() -> int:
	return _queue.size() + arena.alive()


## 다음(또는 지금) 웨이브에 몬스터가 나오는 포털들.
func busy_portals() -> Array[int]:
	var out: Array[int] = []
	var w := arena.stage.waves[mini(wave, waves() - 1) if resting else wave - 1]
	for g in w.groups:
		if g.portal not in out:
			out.append(g.portal)
	return out


## 지금 어울리는 음악.
func tune() -> StringName:
	if resting:
		return &"calm"
	for m in arena.monsters:
		if m.boss and not m.dead:
			return &"boss"
	var own := StringName("battle_%s" % arena.stage.id)
	return own if Music.TRACKS.has(own) else &"battle_grassland"


func _begin() -> void:
	wave += 1
	resting = false
	_t = 0.0
	_queue.clear()
	var w := arena.stage.waves[wave - 1]
	total = w.total()
	for g in w.groups:
		for i in g.count:
			_queue.append({ id = g.monster, portal = g.portal, at = g.at + i * g.gap })
	_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at < b.at)
	arena.hud.announce_wave(wave, waves())
	Sfx.play(&"wave")


func _send(q: Dictionary) -> void:
	var line := arena.terrain.paths[q.portal]
	var at := arena.terrain.at(line[0].x, line[0].y)
	var m := arena.spawn(q.id, line, at)
	arena.scenery.portal_pulse(q.portal)
	arena.fx.bit(Fx.Cell.GLOW, m.chest(), m.tall * 2.2, 0.3, Color(m.data.color, 0.8), { glow = 1.0 })


func _clear() -> void:
	if last():
		arena.end(true)
		return
	resting = true
	rest = REST
	arena.gems += 20 + wave * 5
	arena.player.heal(arena.player.max_hp * 0.3)
	arena.hud.toast("웨이브 %d 방어 성공!" % wave)
	# 마지막 몬스터가 날아가는 것은 보고 나서 고른다
	arena.after(0.9, func() -> void:
		if arena.state == Arena.State.PLAY:
			arena.offer_boons())
