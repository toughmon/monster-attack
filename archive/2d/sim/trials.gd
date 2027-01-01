class_name Trials
extends RefCounted
## 전투를 여러 판 동시에 돌려 본다. 규칙이 노드를 쓰지 않아서 스레드로 나눌 수 있다.

## 이보다 늘리면 GDScript끼리 잠금을 다투느라 한 줄로 돌릴 때보다 느려진다(24코어에서 8개가 6배 느렸다).
const _THREADS := 4


## 일마다의 결과를 같은 순서로 돌려준다.
static func run(jobs: Array[Callable]) -> Array:
	var results := []
	results.resize(jobs.size())
	var task := WorkerThreadPool.add_group_task(func(i: int) -> void: results[i] = jobs[i].call(), jobs.size(), _THREADS)
	WorkerThreadPool.wait_for_group_task_completion(task)
	return results


static func many(stage: StageData, party: Array[StringName], level: int, runs: int) -> Array:
	var jobs: Array[Callable] = []
	for i in runs:
		jobs.append(Bot.play.bind(stage, party, level, i + 1))
	return run(jobs)


static func win_rate(stage: StageData, party: Array[StringName], level: int, runs: int) -> float:
	var wins := many(stage, party, level, runs).filter(func(r: Dictionary) -> bool: return r.won)
	return float(wins.size()) / runs
