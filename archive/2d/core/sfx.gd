extends Node
## 효과음. 지금은 합성음이고, assets/audio의 같은 이름 파일을 바꾸면 그대로 쓰인다.

const _VOICES := 12
## 무리가 한꺼번에 맞아도 같은 소리는 이 간격으로만 난다(ms).
const _GAP_MS := 45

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
}

var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last: Dictionary[StringName, int] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in _VOICES:
		var p := AudioStreamPlayer.new()
		p.volume_db = -9.0
		add_child(p)
		_players.append(p)


func play(id: StringName) -> void:
	var now := Time.get_ticks_msec()
	if not Save.sound or now - _last.get(id, -_GAP_MS) < _GAP_MS:
		return
	_last[id] = now
	var p := _players[_next]
	_next = (_next + 1) % _VOICES
	p.stream = _SOUNDS[id]
	p.pitch_scale = randf_range(0.95, 1.05)
	p.play()
