class_name Moves
extends RefCounted
## 동작의 자세표. 동작 하나는 [시각, 자세, 완급] 줄의 모음이다.
## 자세의 값은 팔, 다리, 무기면 뻗을 방향이고(+x 캐릭터의 왼쪽, +y 위, +z 앞),
## hips, chest, head면 더할 각도(앞으로 숙임, 왼쪽으로 돌림, 오른쪽으로 기욺)다.

const _V := Vector3.ZERO

## 겨눌 때의 기본 자세.
const _STANCE: Dictionary[StringName, Dictionary] = {
	&"elf-archer": {
		"chest": Vector3(0.0, -0.75, 0.0), "head": Vector3(0.0, 0.7, 0.0),
		"armL": Vector3(0.15, 0.02, 1.0), "foreL": Vector3(0.05, 0.02, 1.0), "weapon": Vector3(0.0, 1.0, 0.12),
		"armR": Vector3(-0.75, 0.05, 0.35), "foreR": Vector3(0.75, 0.10, 0.65),
	},
	&"mage": {
		"chest": Vector3(0.0, 0.25, 0.0),
		"armR": Vector3(-0.35, -0.35, 0.85), "foreR": Vector3(-0.05, 0.15, 1.0), "weapon": Vector3(-0.1, 1.0, 0.45),
		"armL": Vector3(0.5, -0.5, 0.5), "foreL": Vector3(0.1, 0.1, 1.0),
	},
	&"dwarf-cannoneer": {
		"chest": Vector3(0.05, 0.3, 0.0),
		"armR": Vector3(-0.35, -0.45, 0.8), "foreR": Vector3(0.15, 0.05, 1.0), "weapon": Vector3(0.02, 0.0, 1.0),
		"armL": Vector3(0.35, -0.5, 0.75), "foreL": Vector3(-0.55, 0.05, 0.85),
	},
	&"swordsman": {
		"chest": Vector3(0.08, 0.3, 0.0),
		"armR": Vector3(-0.55, -0.75, 0.25), "foreR": Vector3(-0.35, -0.1, 0.9), "weapon": Vector3(-0.25, 0.75, 0.75),
		"armL": Vector3(0.45, -0.6, 0.6), "foreL": Vector3(0.0, 0.1, 1.0),
	},
}

const TABLE: Dictionary[StringName, Array] = {
	# ---- 영웅
	&"bow": [
		[0.0, { "foreR": Vector3(0.55, 0.05, 0.9), "chest": Vector3(0.0, -0.75, 0.0), "armR": Vector3(-0.35, 0.02, 0.9) }],
		[0.07, { "foreR": Vector3(0.8, 0.12, 0.35), "chest": Vector3(0.0, -1.0, 0.0), "armR": Vector3(-0.95, 0.15, -0.1) }, "out"],
		[0.10, { "foreR": Vector3(-0.2, 0.3, 0.4), "chest": Vector3(-0.05, -0.9, 0.0), "armR": Vector3(-0.95, 0.2, -0.45), "armL": Vector3(0.1, 0.06, 1.0) }, "out"],
		[0.26, { "foreR": Vector3(0.75, 0.10, 0.65), "chest": Vector3(0.0, -0.75, 0.0), "armR": Vector3(-0.75, 0.05, 0.35), "armL": Vector3(0.15, 0.02, 1.0) }],
	],
	&"cast": [
		[0.0, {}],
		[0.09, { "chest": Vector3(-0.15, -0.35, 0.0), "armR": Vector3(-0.6, 0.35, -0.2), "foreR": Vector3(-0.3, 0.8, 0.1), "weapon": Vector3(-0.1, 0.9, -0.5) }, "out"],
		[0.17, { "chest": Vector3(0.25, 0.5, 0.0), "armR": Vector3(0.0, -0.05, 1.0), "foreR": Vector3(0.05, 0.05, 1.0), "weapon": Vector3(0.0, 0.25, 1.0), "push": 0.05 }, "out"],
		[0.30, { "chest": Vector3(0.15, 0.4, 0.0), "armR": Vector3(0.0, -0.1, 1.0), "foreR": Vector3(0.05, 0.05, 1.0), "weapon": Vector3(0.0, 0.45, 1.0) }],
		[0.50, {}],
	],
	&"cannon": [
		[0.0, { "push": 0.0 }],
		[0.05, { "push": -0.12, "chest": Vector3(-0.30, 0.35, 0.0), "armR": Vector3(-0.5, -0.1, 0.6), "foreR": Vector3(0.0, 0.6, 0.9), "weapon": Vector3(0.0, 0.55, 0.9), "squash": 0.10 }, "out"],
		[0.24, { "push": -0.03, "chest": Vector3(-0.05, 0.2, 0.0), "armR": Vector3(-0.35, -0.4, 0.8), "foreR": Vector3(0.1, 0.15, 1.0), "weapon": Vector3(0.0, 0.15, 1.0) }],
		[0.42, { "push": 0.0 }],
	],
	&"cut1": [
		[0.0, {}],
		[0.09, { "chest": Vector3(0.05, -0.85, 0.0), "hips": Vector3(0.0, -0.3, 0.0), "armR": Vector3(-1.0, 0.25, -0.35), "foreR": Vector3(-0.9, 0.5, -0.3), "weapon": Vector3(-0.6, 0.6, -0.9) }, "out"],
		[0.19, { "chest": Vector3(0.22, 0.85, 0.0), "hips": Vector3(0.1, 0.3, 0.0), "armR": Vector3(0.55, -0.25, 0.9), "foreR": Vector3(0.95, -0.15, 0.55), "weapon": Vector3(1.0, -0.25, 0.25), "push": 0.10, "legR": Vector3(-0.15, -1.0, -0.55), "legL": Vector3(0.15, -1.0, 0.6) }, "out"],
		[0.34, { "chest": Vector3(0.2, 0.9, 0.0), "armR": Vector3(0.6, -0.3, 0.8), "foreR": Vector3(1.0, -0.2, 0.4), "weapon": Vector3(0.95, -0.35, 0.0), "push": 0.08 }],
		[0.52, {}],
	],
	&"cut2": [
		[0.0, { "chest": Vector3(0.1, 0.9, 0.0), "armR": Vector3(0.6, -0.2, 0.7), "foreR": Vector3(1.0, 0.1, 0.3), "weapon": Vector3(0.9, 0.4, -0.3) }],
		[0.07, { "chest": Vector3(0.05, 1.05, 0.0), "armR": Vector3(0.65, 0.0, 0.6), "foreR": Vector3(1.0, 0.3, 0.1), "weapon": Vector3(0.7, 0.5, -0.7) }, "out"],
		[0.17, { "chest": Vector3(0.15, -0.85, 0.0), "hips": Vector3(0.1, -0.35, 0.0), "armR": Vector3(-0.85, 0.0, 0.7), "foreR": Vector3(-1.0, 0.05, 0.45), "weapon": Vector3(-1.0, 0.1, 0.1), "push": 0.10, "legL": Vector3(0.15, -1.0, -0.55), "legR": Vector3(-0.15, -1.0, 0.6) }, "out"],
		[0.32, { "chest": Vector3(0.1, -0.9, 0.0), "armR": Vector3(-0.95, 0.0, 0.4), "foreR": Vector3(-1.0, 0.1, 0.2), "weapon": Vector3(-0.9, 0.2, -0.3), "push": 0.07 }],
		[0.50, {}],
	],
	&"cut3": [
		[0.0, {}],
		[0.12, { "chest": Vector3(-0.35, -0.25, 0.0), "armR": Vector3(-0.35, 1.0, -0.2), "foreR": Vector3(-0.1, 1.0, -0.4), "weapon": Vector3(0.1, 0.35, -1.0), "lift": 0.14, "squash": -0.08 }, "out"],
		[0.22, { "chest": Vector3(0.55, 0.2, 0.0), "hips": Vector3(0.15, 0.0, 0.0), "armR": Vector3(0.0, -0.45, 1.0), "foreR": Vector3(0.05, -0.55, 0.9), "weapon": Vector3(0.0, -0.45, 1.0), "push": 0.14, "squash": 0.14, "legL": Vector3(0.15, -1.0, 0.7), "legR": Vector3(-0.15, -1.0, -0.6) }, "out"],
		[0.42, { "chest": Vector3(0.5, 0.2, 0.0), "armR": Vector3(0.0, -0.55, 0.9), "foreR": Vector3(0.05, -0.6, 0.8), "weapon": Vector3(0.0, -0.5, 1.0), "push": 0.12, "squash": 0.06 }],
		[0.62, {}],
	],
	&"spin": [
		[0.0, {}],
		[0.08, { "chest": Vector3(0.1, -0.7, 0.0), "armR": Vector3(-1.0, 0.1, -0.2), "foreR": Vector3(-1.0, 0.1, 0.0), "weapon": Vector3(-1.0, 0.1, 0.0), "armL": Vector3(1.0, 0.1, 0.0), "foreL": Vector3(1.0, 0.1, 0.0), "squash": 0.1 }, "out"],
		[0.45, { "chest": Vector3(0.1, 0.5, 0.0), "armR": Vector3(-1.0, 0.0, 0.2), "foreR": Vector3(-1.0, 0.0, 0.1), "weapon": Vector3(-1.0, 0.0, 0.1), "armL": Vector3(1.0, 0.1, 0.0), "foreL": Vector3(1.0, 0.1, 0.0), "lift": 0.08 }],
		[0.62, {}],
	],
	&"throw": [
		[0.0, {}],
		[0.13, { "chest": Vector3(-0.3, 0.7, 0.0), "armL": Vector3(0.6, 0.8, -0.6), "foreL": Vector3(0.1, 1.0, -0.3) }, "out"],
		[0.24, { "chest": Vector3(0.35, -0.5, 0.0), "armL": Vector3(0.0, 0.1, 1.0), "foreL": Vector3(-0.1, -0.1, 1.0), "push": 0.06 }, "out"],
		[0.50, {}],
	],
	&"raise": [
		[0.0, {}],
		[0.20, { "chest": Vector3(-0.3, 0.0, 0.0), "head": Vector3(-0.35, 0.0, 0.0), "armR": Vector3(-0.3, 1.0, 0.1), "foreR": Vector3(-0.05, 1.0, 0.1), "weapon": Vector3(0.0, 1.0, 0.1), "armL": Vector3(0.7, 0.6, 0.2), "foreL": Vector3(0.4, 1.0, 0.1), "lift": 0.06 }, "out"],
		[0.55, { "chest": Vector3(-0.25, 0.0, 0.0), "head": Vector3(-0.3, 0.0, 0.0), "armR": Vector3(-0.3, 1.0, 0.1), "foreR": Vector3(-0.05, 1.0, 0.1), "weapon": Vector3(0.0, 1.0, 0.1), "armL": Vector3(0.7, 0.6, 0.2), "foreL": Vector3(0.4, 1.0, 0.1), "lift": 0.10 }],
		[0.72, { "chest": Vector3(0.35, 0.0, 0.0), "armR": Vector3(-0.1, -0.1, 1.0), "foreR": Vector3(0.0, -0.3, 1.0), "weapon": Vector3(0.0, 0.1, 1.0), "armL": Vector3(0.4, -0.3, 0.8), "foreL": Vector3(0.1, -0.1, 1.0), "squash": 0.10 }, "out"],
		[1.0, {}],
	],
	&"land": [[0.0, { "squash": 0.16 }], [0.22, { "squash": 0.0 }]],
	# ---- 몬스터. 0.45초에 맞는다고 보고, 예비 동작 길이에 맞춰 늘린다
	&"swipe": [
		[0.0, {}],
		[0.30, { "chest": Vector3(-0.15, -0.8, 0.0), "armR": Vector3(-0.8, 0.7, -0.4), "foreR": Vector3(-0.4, 1.0, -0.2), "weapon": Vector3(-0.3, 0.9, -0.7), "squash": 0.04 }, "out"],
		[0.38, { "chest": Vector3(-0.18, -0.9, 0.0), "armR": Vector3(-0.8, 0.8, -0.5), "foreR": Vector3(-0.4, 1.0, -0.3), "weapon": Vector3(-0.2, 0.8, -0.8), "squash": 0.06 }],
		[0.47, { "chest": Vector3(0.35, 0.8, 0.0), "armR": Vector3(0.4, -0.4, 1.0), "foreR": Vector3(0.6, -0.5, 0.8), "weapon": Vector3(0.7, -0.5, 0.8), "push": 0.14 }, "out"],
		[0.62, { "chest": Vector3(0.3, 0.85, 0.0), "armR": Vector3(0.45, -0.5, 0.8), "foreR": Vector3(0.65, -0.6, 0.6), "weapon": Vector3(0.8, -0.6, 0.4), "push": 0.10 }],
		[0.85, {}],
	],
	&"smash": [
		[0.0, {}],
		[0.28, { "chest": Vector3(-0.45, -0.2, 0.0), "head": Vector3(-0.1, 0.1, 0.0), "armR": Vector3(-0.4, 1.0, -0.2), "foreR": Vector3(0.0, 1.0, -0.3), "armL": Vector3(0.4, 1.0, -0.2), "foreL": Vector3(0.0, 1.0, -0.3), "weapon": Vector3(0.1, 0.5, -1.0), "lift": 0.03, "squash": -0.05 }, "out"],
		[0.40, { "chest": Vector3(-0.5, -0.2, 0.0), "head": Vector3(-0.1, 0.1, 0.0), "armR": Vector3(-0.4, 1.0, -0.3), "foreR": Vector3(0.0, 1.0, -0.4), "armL": Vector3(0.4, 1.0, -0.3), "foreL": Vector3(0.0, 1.0, -0.4), "weapon": Vector3(0.1, 0.4, -1.0), "lift": 0.05, "squash": -0.07 }],
		[0.47, { "chest": Vector3(0.75, 0.1, 0.0), "hips": Vector3(0.15, 0.0, 0.0), "armR": Vector3(-0.15, -0.7, 0.9), "foreR": Vector3(0.0, -0.9, 0.6), "armL": Vector3(0.15, -0.7, 0.9), "foreL": Vector3(0.0, -0.9, 0.6), "weapon": Vector3(0.0, -0.6, 1.0), "squash": 0.16, "push": 0.08 }, "out"],
		[0.75, { "chest": Vector3(0.65, 0.1, 0.0), "armR": Vector3(-0.15, -0.8, 0.8), "foreR": Vector3(0.0, -0.9, 0.5), "armL": Vector3(0.15, -0.8, 0.8), "foreL": Vector3(0.0, -0.9, 0.5), "weapon": Vector3(0.0, -0.6, 1.0), "squash": 0.06 }],
		[1.05, {}],
	],
	&"hex": [
		[0.0, {}],
		[0.30, { "chest": Vector3(-0.25, 0.0, 0.0), "armR": Vector3(-0.5, 0.9, 0.1), "foreR": Vector3(-0.1, 1.0, 0.1), "weapon": Vector3(0.0, 1.0, 0.0), "armL": Vector3(0.6, 0.5, 0.5), "foreL": Vector3(0.2, 1.0, 0.4), "lift": 0.07 }, "out"],
		[0.40, { "chest": Vector3(-0.28, 0.0, 0.0), "armR": Vector3(-0.5, 0.95, 0.0), "foreR": Vector3(-0.1, 1.0, 0.0), "weapon": Vector3(0.0, 1.0, -0.1), "armL": Vector3(0.6, 0.6, 0.5), "foreL": Vector3(0.2, 1.0, 0.4), "lift": 0.09 }],
		[0.47, { "chest": Vector3(0.35, 0.2, 0.0), "armR": Vector3(-0.1, 0.0, 1.0), "foreR": Vector3(0.0, 0.1, 1.0), "weapon": Vector3(0.0, 0.5, 1.0), "armL": Vector3(0.3, 0.0, 1.0), "foreL": Vector3(0.0, 0.1, 1.0), "push": 0.06 }, "out"],
		[0.80, {}],
	],
	&"spit": [
		[0.0, {}],
		[0.34, { "chest": Vector3(-0.35, 0.0, 0.0), "head": Vector3(-0.35, 0.0, 0.0), "neckA1": Vector3(-0.35, 0.0, 0.0), "neckB1": Vector3(-0.35, 0.0, 0.0), "neckC1": Vector3(-0.35, 0.0, 0.0), "squash": 0.05, "push": -0.05 }, "out"],
		[0.46, { "chest": Vector3(0.30, 0.0, 0.0), "head": Vector3(0.30, 0.0, 0.0), "neckA1": Vector3(0.45, 0.0, 0.0), "neckB1": Vector3(0.45, 0.0, 0.0), "neckC1": Vector3(0.45, 0.0, 0.0), "push": 0.10 }, "out"],
		[0.85, {}],
	],
	&"pounce": [
		[0.0, {}],
		[0.36, { "squash": 0.34, "push": -0.05 }, "out"],
		[0.44, { "squash": 0.38 }],
		[0.50, { "squash": -0.30 }, "out"],
		[0.80, { "squash": -0.05 }],
		[0.90, { "squash": 0.30 }, "out"],
		[1.15, { "squash": 0.0 }],
	],
	&"bite": [
		[0.0, {}],
		[0.33, { "jaw": Vector3(-0.75, 0.0, 0.0), "hips": Vector3(-0.25, 0.0, 0.0), "squash": 0.08, "push": -0.06 }, "out"],
		[0.45, { "jaw": Vector3(0.25, 0.0, 0.0), "hips": Vector3(0.25, 0.0, 0.0), "push": 0.22 }, "out"],
		[0.75, {}],
	],
	&"claw": [
		[0.0, {}],
		[0.35, { "chest": Vector3(-0.35, 0.0, 0.0), "armR": Vector3(-0.7, 0.8, 0.0), "foreR": Vector3(-0.2, 1.0, 0.3), "armL": Vector3(0.7, 0.8, 0.0), "foreL": Vector3(0.2, 1.0, 0.3) }, "out"],
		[0.46, { "chest": Vector3(0.5, 0.0, 0.0), "armR": Vector3(0.1, -0.5, 1.0), "foreR": Vector3(0.1, -0.5, 1.0), "armL": Vector3(-0.1, -0.5, 1.0), "foreL": Vector3(-0.1, -0.5, 1.0), "push": 0.1 }, "out"],
		[0.85, {}],
	],
	&"lunge": [
		[0.0, {}],
		[0.34, { "chest": Vector3(0.1, -0.9, 0.0), "hips": Vector3(0.1, -0.2, 0.0), "armR": Vector3(-0.8, 0.1, -0.7), "foreR": Vector3(-0.3, 0.2, -0.6), "weapon": Vector3(0.1, 0.1, 1.0), "armL": Vector3(0.3, 0.0, 1.0), "foreL": Vector3(0.0, 0.1, 1.0), "squash": 0.12 }, "out"],
		[0.44, { "chest": Vector3(0.1, -0.95, 0.0), "hips": Vector3(0.1, -0.2, 0.0), "armR": Vector3(-0.8, 0.1, -0.8), "foreR": Vector3(-0.3, 0.2, -0.6), "weapon": Vector3(0.1, 0.1, 1.0), "armL": Vector3(0.3, 0.0, 1.0), "foreL": Vector3(0.0, 0.1, 1.0), "squash": 0.14 }],
		[0.50, { "chest": Vector3(0.45, 0.7, 0.0), "hips": Vector3(0.25, 0.2, 0.0), "armR": Vector3(0.1, 0.0, 1.0), "foreR": Vector3(0.1, 0.0, 1.0), "weapon": Vector3(0.0, 0.0, 1.0), "armL": Vector3(0.7, -0.3, -0.5), "push": 0.18 }, "out"],
		[0.95, { "chest": Vector3(0.4, 0.7, 0.0), "hips": Vector3(0.2, 0.2, 0.0), "armR": Vector3(0.1, 0.0, 1.0), "foreR": Vector3(0.1, 0.0, 1.0), "weapon": Vector3(0.0, 0.0, 1.0), "push": 0.14 }],
		[1.25, {}],
	],
	&"roar": [
		[0.0, {}],
		[0.25, { "chest": Vector3(0.35, 0.0, 0.0), "head": Vector3(0.3, 0.0, 0.0), "squash": 0.12 }, "out"],
		[0.50, { "chest": Vector3(-0.5, 0.0, 0.0), "head": Vector3(-0.5, 0.0, 0.0), "armR": Vector3(-1.0, 0.2, 0.1), "foreR": Vector3(-0.7, 0.9, 0.2), "armL": Vector3(1.0, 0.0, 0.1), "foreL": Vector3(0.7, 0.9, 0.2), "squash": -0.06 }, "out"],
		[1.30, { "chest": Vector3(-0.45, 0.0, 0.0), "head": Vector3(-0.45, 0.0, 0.0), "armR": Vector3(-1.0, 0.2, 0.1), "foreR": Vector3(-0.7, 0.9, 0.2), "armL": Vector3(1.0, 0.0, 0.1), "foreL": Vector3(0.7, 0.9, 0.2), "squash": -0.04 }],
		[1.60, {}],
	],
	&"reel": [
		[0.0, {}],
		[0.12, { "chest": Vector3(-0.5, 0.25, 0.1), "head": Vector3(-0.3, 0.2, 0.0), "armR": Vector3(-0.9, 0.2, 0.4), "armL": Vector3(0.9, 0.3, 0.4), "push": -0.06 }, "out"],
		[0.45, {}],
	],
}


static func stance(id: StringName) -> Dictionary:
	return _STANCE.get(id, {})


## 무기 뼈가 뻗은 방향. rig.py가 끝점을 적지 않으므로 자식 뼈 "weapon_tip"이 있으면 그것을, 없으면 살의 모양에서 얻는다.
static func weapon_axis(skeleton: Skeleton3D, index: int) -> Vector3:
	for i in skeleton.get_bone_count():
		if skeleton.get_bone_parent(i) == index:
			return skeleton.get_bone_rest(i).origin.normalized()
	return Vector3.UP
