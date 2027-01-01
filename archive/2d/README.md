# 몬스터어택

성문으로 몰려오는 몬스터를 세 레인에서 막는 가로화면 디펜스 게임. Godot 4.8, GDScript.

영웅 8명 중 5명을 골라 네 스테이지(초원 성문, 황혼 협곡, 설원 요새, 용암 마왕성)를 지킨다. 기획은 [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md)에 있다.

## 실행

```sh
godot --path .            # 또는 play.bat
godot --path . --editor   # 에디터로 열기
```

## 폰에 설치

```sh
godot --headless --path . --export-debug Android build/android/monster-attack.apk
adb install -r build/android/monster-attack.apk
```

폰에서 개발자 옵션의 USB 디버깅을 켜고 연결해야 한다. `adb`는 Android SDK의 `platform-tools`에 있다.

Windows용은 `--export-release Windows build/windows/monster-attack.exe`로 만든다. 첫 명령 전에 `build/windows`, `build/android` 폴더를 만들어 둔다.

## 테스트

```sh
sh tests/run_all.sh       # 규칙, 에셋, 밸런스, 네 스테이지 자동 플레이를 동시에. 30초쯤 걸린다
sh tests/check_export.sh  # 내보낸 데이터가 원본과 같은지
```

`godot`이 PATH에 없으면 앞에 `GODOT=실행파일경로`를 붙인다. 한 부분만 돌리려면 아래처럼 한다.

```sh
godot --headless --path . --fixed-fps 60 -s res://tests/run_tests.gd -- rules
```

## 구조

| 폴더 | 내용 |
|---|---|
| `data/` | 영웅, 몬스터, 스테이지의 수치와 웨이브(`.tres`). 밸런스는 여기서만 고친다 |
| `sim/` | 화면 없는 전투 규칙(`battle.gd`)과 자동 플레이(`bot.gd`). 씨앗이 같으면 결과도 같다 |
| `battle/` | 전투 화면. `puppet.gd`가 뼈대를, `unit_view.gd`가 공격의 박자를, `battle_fx.gd`가 효과를 맡는다 |
| `ui/` | 타이틀, 스테이지 선택, 편성과 공용 부품(`kit.gd`) |
| `core/` | 저장, 소리, 화면 전환, 그림 찾기 |
| `shaders/` | 몸 휘기와 그림자, 바람, 포털 |
| `art/`, `tools/` | 원본 시트와 그것을 게임용 그림으로 만드는 스크립트 |
| `web-prototype/` | 처음에 웹으로 만든 판. 게임에는 쓰지 않으니 지워도 된다 |

## 밸런스 조정

`data/`의 리소스를 에디터에서 고치고 승률 표를 본다.

```sh
godot --headless --path . -s res://tools/balance.gd -- 12
```

## 그림 다시 만들기

Python과 Pillow, numpy, scipy가 필요하다.

```sh
python tools/build_assets.py   # art/concept의 시트를 잘라 캐릭터, 효과, UI, 배경을 만든다
python tools/build_shapes.py   # 타격, 연기, 칼 궤적 같은 낱장 그림
python tools/build_sfx.py      # 합성 효과음
```

시트 그림을 바꿨다면 `build_assets.py` 위쪽의 `SHEETS`, `DROP`, `PIVOT_X` 표에서 자르는 위치를 맞춘다.

## 몬스터 추가하기

1. 시트를 `art/concept/`에 넣고 `tools/build_assets.py`에 이름을 적는다. 그림 이름은 `monster-<id>-move`, `-attack`, `-hurt`다.
2. `tools/rigs.py`에 관절 위치를 적는다. 뼈는 20개까지다.
3. `data/monsters/`에 `MonsterData`를 만들고 `core/db.gd`의 `MONSTERS`에 넣는다.
4. 스테이지의 `waves`에 넣고 `sh tests/run_all.sh`를 돌린다.
