extends Node
## 배경 음악. 잔잔한 겹과 싸움 겹을 늘 함께 틀고, 웨이브가 오면 싸움 겹을 키운다.

const _QUIET := -60.0

## 0이면 잔잔하게, 1이면 싸움.
var heat := 0.0

var _calm := AudioStreamPlayer.new()
var _fight := AudioStreamPlayer.new()
var _now := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for pair: Array in [[_calm, preload("res://assets/audio/music_calm.wav")], [_fight, preload("res://assets/audio/music_fight.wav")]]:
		var p: AudioStreamPlayer = pair[0]
		var s: AudioStreamWAV = pair[1]
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate)
		p.stream = s
		p.volume_db = _QUIET
		add_child(p)
		p.play()


func _process(delta: float) -> void:
	_now = move_toward(_now, heat, delta * 0.7)
	_calm.volume_db = lerpf(-19.0, -24.0, _now) if Save.sound else _QUIET
	_fight.volume_db = linear_to_db(maxf(0.001, _now)) - 15.0 if Save.sound else _QUIET
