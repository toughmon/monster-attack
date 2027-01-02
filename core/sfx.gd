extends Node
## 효과음. assets/audio/<이름>_<번호>.wav 가운데 하나를 고르되 바로 앞의 것은 피한다.
## 자리를 주면 카메라에서 본 방향과 거리대로 들린다.

const _VOICES := 28
const _FLAT_VOICES := 12

## 이름마다 [변형 수, 크기(dB), 같은 소리가 다시 날 때까지의 최소 간격(ms)].
## 파일은 귀에 느껴지는 크기가 같도록 구워 두었으므로 여기 숫자가 곧 서로의 비중이다.
## 쉬는 동안의 음악이 -10쯤이다. 0에 가까운 것은 깜짝 놀라기 쉬우니 더 키우지 않는다.
const SOUNDS: Dictionary[StringName, Array] = {
	# 영웅의 공격
	&"bow": [4, -4.5, 45], &"fire": [3, -2.5, 45], &"cannon": [3, -2.5, 45], &"slash": [4, -4.0, 45], &"pierce": [2, -2.0, 45],
	&"ult_elf-archer": [1, -2.0, 200], &"ult_mage": [1, -2.0, 200], &"ult_swordsman": [1, -2.0, 200], &"ult_dwarf-cannoneer": [1, -2.0, 200],
	# 맞고 쓰러지는 소리
	&"hit": [5, -6.0, 50], &"crit": [3, -3.5, 60], &"clang": [4, -8.0, 70], &"kill": [4, -3.5, 60],
	# 폭발과 탑
	&"boom": [4, -2.5, 70], &"bigboom": [3, 0.0, 90], &"arrow": [3, -8.5, 50], &"zap": [3, -3.0, 90], &"frost": [2, -9.0, 120], &"build": [1, -4.0, 100],
	# 몬스터
	&"skill": [3, -4.0, 120], &"charge": [2, -2.5, 200], &"roar": [3, -1.0, 400], &"gate": [3, -1.5, 90],
	# 영웅의 몸
	&"ouch": [3, -2.5, 90], &"down": [1, -1.0, 200], &"dodge": [2, -7.0, 90], &"perfect": [1, -2.5, 200], &"jump": [2, -10.5, 60],
	&"step": [6, -15.5, 90], &"step_snow": [6, -15.0, 90], &"step_stone": [6, -16.0, 90],
	# 진행과 화면
	&"wave": [1, -5.0, 400], &"boss": [1, -1.0, 400], &"coin": [4, -14.0, 50], &"heal": [1, -4.5, 200], &"level": [1, -3.5, 200], &"tap": [1, -10.0, 30], &"deny": [1, -6.0, 90],
}

var _streams: Dictionary[StringName, AudioStreamRandomizer] = {}
var _spots: Array[AudioStreamPlayer3D] = []
var _flats: Array[AudioStreamPlayer] = []
var _next_spot := 0
var _next_flat := 0
var _last: Dictionary[StringName, int] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for id in SOUNDS:
		var r := AudioStreamRandomizer.new()
		r.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
		r.random_pitch = 1.05
		r.random_volume_offset_db = 1.0
		for i: int in SOUNDS[id][0]:
			r.add_stream(-1, load("res://assets/audio/%s_%d.wav" % [id, i + 1]))
		_streams[id] = r
	for i in _VOICES:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"Sfx"
		p.unit_size = 15.0 # 멀리서 맞힌 것도 손맛이 있어야 한다
		p.max_distance = 110.0
		p.panning_strength = 1.7
		p.attenuation_filter_cutoff_hz = 7000.0
		p.attenuation_filter_db = -16.0
		add_child(p)
		_spots.append(p)
	for i in _FLAT_VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = &"Sfx"
		add_child(p)
		_flats.append(p)


func play(id: StringName, at := Vector3.INF) -> void:
	var now := Time.get_ticks_msec()
	var gap: int = SOUNDS[id][2]
	if not Save.sound or now - _last.get(id, -gap) < gap:
		return
	_last[id] = now
	var loud: float = SOUNDS[id][1]
	if at == Vector3.INF:
		_next_flat = _free(_flats, _next_flat)
		var p := _flats[_next_flat]
		p.stream = _streams[id]
		p.volume_db = loud
		p.play()
		return
	_next_spot = _free(_spots, _next_spot)
	var s := _spots[_next_spot]
	s.stream = _streams[id]
	s.volume_db = loud
	s.max_db = loud # 바로 옆에서 나도 정해 둔 크기를 넘지 않는다
	s.position = at
	s.play()


## 쉬고 있는 자리. 다 차 있으면 가장 먼저 쓰기 시작한 것을 빼앗는다.
func _free(list: Array, last: int) -> int:
	for i in list.size():
		var k := (last + 1 + i) % list.size()
		if not list[k].playing:
			return k
	return (last + 1) % list.size()
