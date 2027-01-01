#!/bin/sh
# 규칙 시험과 봇의 네 전장 플레이를 동시에 돌린다. 30초쯤 걸린다. 실행: sh tests/run_all.sh
cd "$(dirname "$0")/.." || exit 1
godot=${GODOT:-godot}
logs=$(mktemp -d)
run() { # 이름 스크립트 인자...
	name=$1; script=$2; shift 2
	timeout 200 "$godot" --headless --path . --fixed-fps 30 -s "res://tests/$script" -- "$@" --no-grab > "$logs/$name" 2>&1
	echo $? > "$logs/$name.code"
}
run rules rules.gd &
run play1 play.gd 0 elf-archer 1 &
run play2 play.gd 1 mage 4 &
run play3 play.gd 2 swordsman 7 &
run play4 play.gd 3 dwarf-cannoneer 12 &
wait
failed=0
for f in rules play1 play2 play3 play4; do
	grep -aE 'RULES|RESULT|실패' "$logs/$f" || { echo "$f: 끝나지 않았다"; failed=1; }
	if [ "$(cat "$logs/$f.code")" != 0 ] || grep -aq 'SCRIPT ERROR' "$logs/$f"; then
		failed=1
		grep -aE -A2 'SCRIPT ERROR' "$logs/$f" | head -12
	fi
	grep -a 'RESULT' "$logs/$f" | grep -q '패' && failed=1
done
rm -rf "$logs"
[ $failed = 0 ] && echo "모두 통과" || echo "문제가 있다"
exit $failed
