"""3D에 쓰는 그림의 가져오기 설정을 맞춘다: 밉맵을 만들고(멀리서 자글거리지 않게) 그래픽카드 압축을 쓴다.
새 모델이나 무늬를 넣고 고도가 .import 를 만든 뒤에 돌리고, 다시 가져온다.
python tools/texture_import.py && godot --headless --path . --import
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WANT = {"mipmaps/generate": "true", "compress/mode": "2", "compress/high_quality": "true", "detect_3d/compress_to": "0"}
n = 0
for folder, high in (("models", True), ("assets/ground", True), ("assets/fx", False)):
    for p in (ROOT / folder).rglob("*.import"):
        if not re.search(r"\.(png|webp)\.import$", p.name) or p.name.startswith("fx-"):
            continue
        s = old = p.read_text("utf8")
        for k, v in WANT.items():
            if folder == "assets/fx" and k.startswith("compress"):
                continue
            s = re.sub(rf"(?m)^{re.escape(k)}=.*$", f"{k}={v}", s)
        if s != old:
            p.write_text(s, "utf8", newline="\n")
            n += 1
print(f"바꾼 설정 {n}개")
