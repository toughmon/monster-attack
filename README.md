# 몬스터어택

성문으로 몰려오는 몬스터를 직접 쏘고 베어 막는 3인칭 슈팅 디펜스 게임. Godot 4.8, GDScript.

영웅 넷 중 하나를 골라 네 전장(초원 성문, 황혼 협곡, 설원 요새, 용암 마왕성)을 지킨다. 전장마다 웨이브가 일곱 번 오고, 막을 때마다 강화를 하나 고른다. 기획은 [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md)에 있다.

## 실행

```sh
godot --path .            # 또는 play.bat
godot --path . --editor   # 에디터로 열기
```

| 키 | 하는 일 |
|---|---|
| W A S D | 이동 |
| 마우스 / 왼쪽 클릭 / 오른쪽 클릭 | 조준 / 공격 / 확대 |
| Shift | 구르기. 구르는 동안은 맞지 않는다 |
| Space | 점프. 공중에서 한 번 더 |
| Q / R | 스킬 / 궁극기 |
| 1 2 3, E | 돌판 위에서 탑 짓기, 강화하기 |
| G | 다음 웨이브를 일찍 부르기(마석을 더 준다) |
| Esc | 멈춤, 시점 감도 |

폰에서는 왼쪽이 조이스틱, 오른쪽 빈 곳을 밀면 시점이다. PC에서 `-- --touch`를 붙이면 터치 화면을 미리 볼 수 있다.

## 폰에 설치

```sh
godot --headless --path . --export-debug Android build/android/monster-attack.apk
adb install -r build/android/monster-attack.apk
```

폰에서 개발자 옵션의 USB 디버깅을 켜고 연결해야 한다. `adb`는 Android SDK의 `platform-tools`에 있다.

Windows용은 `--export-release Windows build/windows/monster-attack.exe`로 만든다. 첫 명령 전에 `build/windows`, `build/android` 폴더를 만들어 둔다.

## 테스트

```sh
sh tests/run_all.sh       # 규칙 시험과 봇의 네 전장 플레이를 동시에. 30초쯤 걸린다
sh tests/check_export.sh  # 내보낸 데이터가 원본과 같은지
```

`godot`이 PATH에 없으면 앞에 `GODOT=실행파일경로`를 붙인다. 봇에게 한 판만 시키려면 아래처럼 한다. 뒤의 값은 전장, 영웅, 레벨, 솜씨(1이 보통, 0이면 서 있기만), 탑을 지을지다.

```sh
godot --headless --path . --fixed-fps 30 -s res://tests/play.gd -- 0 elf-archer 1 0.6 1
```

## 구조

| 폴더 | 내용 |
|---|---|
| `data/` | 영웅, 몬스터, 전장의 수치와 웨이브(`.tres`). 밸런스는 여기서 고친다 |
| `game/` | 전투. `arena.gd`가 모두의 시간을 흘리고, `player.gd`·`hero_kit.gd`가 영웅, `monster.gd`·`boss.gd`가 적, `director.gd`가 웨이브를 맡는다 |
| `game/rig.gd`, `game/moves.gd` | 몸의 움직임. 걸음과 망토는 식으로, 공격은 자세표로 만든다 |
| `hud/` | 조준선, 체력, 지도, 탑 짓기, 강화 고르기, 터치 조작 |
| `ui/` | 타이틀, 전장 고르기, 영웅 고르기와 공용 부품(`kit.gd`) |
| `core/` | 저장, 소리, 입력, 화면 전환, 그림 찾기 |
| `models/` | 캐릭터(`.glb`, 뼈 있음), 성과 나무와 탑(`models/built/`) |
| `shaders/` | 만화 채색, 먹선, 땅, 풀, 하늘, 포털, 바닥 예고 |
| `tools/` | 모델, 무늬, 소리를 만드는 스크립트 |
| `archive/` | 예전에 만든 판(웹, 2D). 게임에는 쓰지 않으니 지워도 된다 |

## 몬스터 추가하기

1. `tools/gen3d/`로 모델을 만든다. 순서는 [tools/gen3d/README.md](tools/gen3d/README.md)에 있다.
2. `data/monsters/`에 `MonsterData`를 만들고 `core/db.gd`의 `MONSTERS`에 넣는다. 싸우는 방식은 `move`로 고른다.
3. 전장의 `waves`에 넣고 `sh tests/run_all.sh`를 돌린다.

## 그림과 소리의 출처

- 캐릭터 원화와 UI 그림: `art/concept/`의 시트.
- 캐릭터의 3D 모양: 원화를 TripoSG(MIT)로 바꿨다. 원화에 없는 뒷면은 SDXL(CreativeML Open RAIL++-M)과 MV-Adapter(Apache-2.0)로, 땅 무늬는 SDXL로 그렸다. AI가 만든 그림이니 스토어에 올릴 때 그렇게 밝혀야 한다.
- 성, 탑, 나무, 바위: `tools/gen3d/`의 스크립트로 블렌더에서 지었다.
- 글꼴: Black Han Sans, Do Hyeon(OFL). 라이선스 글은 `assets/fonts/`에 있다.
- 효과음과 배경 음악: 모두 CC0로 공개된 실제 녹음과 연주다. 곡과 묶음, 만든 이는 [assets/audio/CREDITS.md](assets/audio/CREDITS.md)에 있다.

## 소리 바꾸기

- 파일만 바꾸려면 `assets/audio/<이름>_<번호>.wav`를 같은 이름으로 덮어쓴다. 변형 수와 크기는 `core/sfx.gd`의 `SOUNDS`에서, 곡의 크기와 되풀이 자리는 `core/music.gd`의 `TRACKS`에서 고친다.
- 겹치는 재료부터 바꾸려면 CREDITS의 묶음을 `폴더 이름`대로 풀어 놓고 `tools/build_audio.py`를 블렌더로 돌린다.
