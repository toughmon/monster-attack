extends Node
## 효과음. 지금은 합성음이고, assets/audio의 같은 이름 파일을 바꾸면 그대로 쓰인다.

const _VOICES := 20
## 무리가 한꺼번에 맞아도 같은 소리는 이 간격으로만 난다(ms).
const _GAP_MS := 45

## 기본 크기(-9dB)와 다른 것만 적는다.
const _LOUD: Dictionary[StringName, float] = {
	&"step": -20.0, &"coin": -16.0, &"hit": -12.0, &"bow": -12.0, &"jump": -15.0, &"arrow": -14.0, &"boom": -7.0, &"bigboom": -4.0, &"cannon": -5.0, &"roar": -4.0, &"frost": -18.0,
}
const _SOUNDS: Dictionary[StringName, AudioStream] = {
	&"tap": preload("res://assets/audio/tap.wav"),
	&"deny": preload("res://assets/audio/deny.wav"),
	&"hit": preload("res://assets/audio/hit.wav"),
	&"arrow": preload("res://assets/audio/arrow.wav"),
	&"boom": preload("res://assets/audio/boom.wav"),
	&"bigboom": preload("res://assets/audio/bigboom.wav"),
	&"heal": preload("res://assets/audio/heal.wav"),
	&"skill": preload("res://assets/audio/skill.wav"),
	&"ult": preload("res://assets/audio/ult.wav"),
	&"gate": preload("res://assets/audio/gate.wav"),
	&"coin": preload("res://assets/audio/coin.wav"),
	&"wave": preload("res://assets/audio/wave.wav"),
	&"down": preload("res://assets/audio/down.wav"),
	&"win": preload("res://assets/audio/win.wav"),
	&"lose": preload("res://assets/audio/lose.wav"),
	&"level": preload("res://assets/audio/level.wav"),
	&"roar": preload("res://assets/audio/roar.wav"),
	&"bow": preload("res://assets/audio/bow.wav"),
	&"fire": preload("res://assets/audio/fire.wav"),
	&"cannon": preload("res://assets/audio/cannon.wav"),
	&"slash": preload("res://assets/audio/slash.wav"),
	&"pierce": preload("res://assets/audio/pierce.wav"),
	&"crit": preload("res://assets/audio/crit.wav"),
	&"clang": preload("res://assets/audio/clang.wav"),
	&"kill": preload("res://assets/audio/kill.wav"),
	&"ouch": preload("res://assets/audio/ouch.wav"),
	&"dodge": preload("res://assets/audio/dodge.wav"),
	&"perfect": preload("res://assets/audio/perfect.wav"),
	&"jump": preload("res://assets/audio/jump.wav"),
	&"step": preload("res://assets/audio/step.wav"),
	&"zap": preload("res://assets/audio/zap.wav"),
	&"frost": preload("res://assets/audio/frost.wav"),
	&"build": preload("res://assets/audio/build.wav"),
	&"charge": preload("res://assets/audio/charge.wav"),
}

var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last: Dictionary[StringName, int] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in _VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


## at을 주면 카메라에서 멀수록 작고 흐리게 들린다.
func play(id: StringName, at := Vector3.INF) -> void:
	var now := Time.get_ticks_msec()
	if not Save.sound or now - _last.get(id, -_GAP_MS) < _GAP_MS:
		return
	var loud := _LOUD.get(id, -9.0) as float
	if at != Vector3.INF:
		var camera := get_viewport().get_camera_3d()
		if camera:
			loud -= clampf((camera.global_position.distance_to(at) - 6.0) * 0.45, 0.0, 26.0)
	if loud < -32.0:
		return
	_last[id] = now
	var p := _players[_next]
	_next = (_next + 1) % _VOICES
	p.stream = _SOUNDS[id]
	p.volume_db = loud
	p.pitch_scale = randf_range(0.93, 1.07)
	p.play()
