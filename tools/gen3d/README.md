# 모델 만들기

원화 한 장을 뼈대가 있는 게임 모델로 바꾼다. 가중치와 파이썬 환경은 `D:/seoul-attack-work`의 것을 쓰고, 중간 파일은 `D:/monster-attack-work`에 쌓인다. 그래픽카드 메모리 8GB에서 돈다.

`PY`는 `D:/seoul-attack-work/triposg/env/Scripts/python`, `W`는 `D:/monster-attack-work`다. 나머지는 보통 파이썬으로 돌린다.

| 순서 | 명령 | 하는 일 | 걸리는 시간 |
|---|---|---|---|
| 1 | `python cut.py W/cut` | 시트에서 캐릭터를 오린다 | 1분 |
| 2 | `PY shape.py W/cut W/shape 이름` | 3D 모양 | 40초 |
| 3 | `python trim.py W/shape 이름`, `python pose.py W/cut W/shape W/shape/pose.json 이름=이름:q` | 부스러기를 떼고 원화의 시점을 찾는다 | 10초 |
| 4 | `python paint.py W/cut W/shape W/shape/pose.json 이름` | 원화의 색을 입힌다 | 10초 |
| 5 | `PY views.py W/cut W/shape 이름` 다음 4번을 한 번 더 | 원화에 없는 옆과 뒤를 그려 합친다 | 70초 |
| 6 | `blender -b --factory-startup -P bake.py -- W/shape W/model 이름:삼각형수` | 게임용으로 줄이고 텍스처를 굽는다 | 40초 |
| 7 | `python grid.py W/shape W/grid 이름` | 관절 자리를 볼 눈금 그림. 보고 `skeletons.py`에 적는다 | 5초 |
| 8 | `python rig.py W/model ../../models 이름` | 뼈대를 심어 `.glb`로 | 5초 |

땅 무늬는 `tiles.py`가 그리고, 그것을 `assets/ground/`에 webp로 옮긴다.

성, 탑, 나무, 바위는 그림 생성 없이 블렌더에서 바로 짓는다. 무늬를 실제 크기로 입히므로 가까이서도 흐려지지 않는다.

```sh
blender -b --factory-startup -P tools/gen3d/castle.py -- models/built          # 성문, 성벽
blender -b --factory-startup -P tools/gen3d/rocks.py  -- models/built [이름]   # 포털, 바위, 얼음, 흑요석, 돌판...
blender -b --factory-startup -P tools/gen3d/plants.py -- models/built [이름]   # 나무, 덤불, 선인장
blender -b --factory-startup -P tools/gen3d/towers.py -- models/built [이름]   # 발리스타, 박격포, 서리탑, 성채
python tools/build_patterns.py                                                 # 기와, 널빤지, 껍질, 잎 무늬
godot --path . -s res://tools/tower_pictures.gd                                # 건설 카드의 탑 그림
```

경로는 절대 경로로 적는다. 재질 이름과 무늬의 짝은 `game/prop.gd` 위쪽 표에 있다.

넣은 뒤에는 `python tools/texture_import.py`로 가져오기 설정을 맞춘다.

GPU를 다른 일과 함께 쓰면 메모리가 넘쳐 열 배 느려진다. 게임과 동시에 돌리지 않는 편이 낫다.
