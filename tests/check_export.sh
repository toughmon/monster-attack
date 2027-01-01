#!/bin/sh
# 내보낸 데이터가 원본과 같은지 확인한다. 실행: sh tests/check_export.sh
# 내보낼 때 .tres가 이진으로 바뀌면서 값이 사라진 적이 있는데, 에디터에서는 드러나지 않는다.
cd "$(dirname "$0")/.." || exit 1
godot=${GODOT:-godot}
out=$(mktemp -d)
here=$(pwd -W 2>/dev/null || pwd)
there=$(cd "$out" && (pwd -W 2>/dev/null || pwd))
rm -rf .godot/exported # 내보내기 캐시. 스크립트만 바뀌면 옛 변환을 그대로 쓴다
timeout 120 "$godot" --headless --path . --export-pack Windows "$there/game.pck" > "$out/export.log" 2>&1
"$godot" --headless --path . -s res://tests/dump_data.gd > "$out/before" 2>&1
(cd "$out" && "$godot" --headless --main-pack "$there/game.pck" -s "$here/tests/dump_data.gd" > after 2>&1)
if [ "$(wc -l < "$out/before")" -gt 100 ] && diff "$out/before" "$out/after" > "$out/diff"; then
	echo "내보낸 데이터가 원본과 같다 ($(wc -l < "$out/before")줄)"
	code=0
else
	echo "내보낸 데이터가 다르다. 기록: $out"
	head -20 "$out/diff"
	code=1
fi
[ $code = 0 ] && rm -rf "$out"
exit $code
