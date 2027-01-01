extends SceneTree
## 실행: godot --headless --path . --fixed-fps 60 -s res://tests/run_tests.gd
## 뒤에 "-- rules", "-- assets", "-- balance", "-- play1"~"-- play4"(스테이지 번호)를 붙이면 그 부분만 돌린다.
## tests/run_all.sh는 이들을 동시에 돌려서 빨리 끝낸다.
## 실패나 엔진 오류가 하나라도 있으면 종료 코드 1.

const _PARTS: Array[String] = ["rules", "assets", "balance", "play1", "play2", "play3", "play4"]


## 테스트 중에 난 스크립트 오류와 경고를 모은다. 화면에 티가 안 나는 오류도 실패로 친다.
class ErrorCounter:
	extends Logger

	var messages: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			messages.append("%s:%d %s" % [file, line, rationale if rationale else code])


var _errors := ErrorCounter.new()
var _done := false


func _initialize() -> void:
	OS.add_logger(_errors)
	_run.call_deferred()


## 오류로 코루틴이 끊기면 영원히 기다리게 되므로, 그때는 바로 끝낸다.
func _process(_delta: float) -> bool:
	if not _done and not _errors.messages.is_empty():
		_finish(0, [])
	return false


func _run() -> void:
	await process_frame
	var chosen := OS.get_cmdline_user_args()
	var checks := 0
	var failures: Array[String] = []
	for part in _PARTS:
		if not chosen.is_empty() and part not in chosen:
			continue
		# 오토로드를 쓰는 스크립트는 여기서 읽어야 컴파일된다
		var script: GDScript = load("res://tests/test_%s.gd" % part.rstrip("0123456789"))
		var test: TestCase = script.new(part.to_int() - 1) if part.begins_with("play") else script.new()
		test.tree = self
		await test.run()
		checks += test.checks
		failures.append_array(test.failures)
	_finish(checks, failures)


func _finish(checks: int, failures: Array[String]) -> void:
	if _done:
		return
	_done = true
	for f in failures:
		print("  실패: ", f)
	for e in _errors.messages:
		print("  오류: ", e)
	print("%d개 확인, 실패 %d개, 오류 %d개" % [checks, failures.size(), _errors.messages.size()])
	quit(1 if checks == 0 or failures or _errors.messages else 0)
