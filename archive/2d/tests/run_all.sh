#!/bin/sh
# 테스트를 부분마다 프로세스로 나눠 동시에 돌린다. 실행: sh tests/run_all.sh
cd "$(dirname "$0")/.." || exit 1
godot=${GODOT:-godot}
logs=$(mktemp -d)
parts="rules assets balance play1 play2 play3 play4"
for p in $parts; do
	( timeout 300 "$godot" --headless --path . --fixed-fps 60 -s res://tests/run_tests.gd -- "$p" > "$logs/$p" 2>&1; echo $? > "$logs/$p.code" ) &
done
wait
failed=0
for p in $parts; do
	printf '%s: ' "$p"
	grep '개 확인' "$logs/$p" || echo "끝나지 않았다"
	if [ "$(cat "$logs/$p.code")" != 0 ]; then
		failed=1
		grep -vE '개 확인|^Godot|^ *$' "$logs/$p" | head -20
	fi
done
rm -rf "$logs"
exit $failed
