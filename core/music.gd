extends Node
## 배경 음악. 부른 곡으로 부드럽게 넘어간다.
## 쉬는 시간이 끝날 때마다 처음부터 다시 나오지 않도록, 물러난 곡은 그 자리에서 멈춰 기다린다.

## 곡마다 [크기(dB), 되풀이할 때 돌아갈 곳(초)]. 돌아갈 곳이 음수면 한 번만 튼다.
## 돌아갈 곳은 tools/build_audio.py가 곡을 구우며 알려 준다.
const TRACKS: Dictionary[StringName, Array] = {
	&"calm": [-9.0, 39.3578],
	&"battle_grassland": [-9.5, 3.9938],
	&"battle_canyon": [-9.5, 4.0403],
	&"battle_snow": [-9.5, 0.0],
	&"battle_lava": [-9.5, 0.0],
	&"boss": [-9.0, 0.0],
	&"win": [-8.0, -1.0],
	&"lose": [-8.0, -1.0],
}
## 1초에 줄어드는 정도와 커지는 정도.
const _OUT := 0.9
const _IN := 0.5

var now: StringName = &"calm"

var _players: Dictionary[StringName, AudioStreamPlayer] = {}
var _gain: Dictionary[StringName, float] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for id in TRACKS:
		var s: AudioStreamOggVorbis = load("res://assets/audio/music/%s.ogg" % id)
		s.loop = TRACKS[id][1] >= 0.0
		s.loop_offset = maxf(0.0, TRACKS[id][1])
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.bus = &"Music"
		add_child(p)
		_players[id] = p
		_gain[id] = 0.0
		if not s.loop: # 승리와 패배 곡이 끝나면 평소 곡으로 돌아온다
			p.finished.connect(func() -> void:
				if now == id:
					play(&"calm"))


func play(id: StringName) -> void:
	if id == now:
		return
	now = id
	if TRACKS[id][1] < 0.0:
		_gain[id] = 0.3 # 첫 음은 들리되 갑자기 크지 않게
		_players[id].stream_paused = false
		_players[id].play()


func _process(delta: float) -> void:
	for id in _players:
		var on := id == now and Save.sound
		_gain[id] = move_toward(_gain[id], 1.0 if on else 0.0, delta * (_IN if on else _OUT))
		var p := _players[id]
		p.stream_paused = _gain[id] <= 0.0
		if _gain[id] <= 0.0:
			continue
		if not p.playing and TRACKS[id][1] >= 0.0:
			p.play()
		p.volume_db = linear_to_db(sin(_gain[id] * PI / 2.0)) + TRACKS[id][0]
