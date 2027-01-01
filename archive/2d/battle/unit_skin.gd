class_name UnitSkin
extends RefCounted
## 그림 한 장의 메시와 뼈대 원본. 같은 그림을 쓰는 유닛끼리 나눠 쓴다.

const MAX_BONES := 20
## 뼈대가 없는 그림을 나누는 칸의 크기(px).
const _CELL := Vector2(30, 26)

enum Kind {
	FIXED, HIP, CHEST, HEAD, ARM, FORE, WEAPON, SACK, PET, LEG, SHIN, WING, NECK, JAW,
	CAPE, HAIR, TAIL, DRAPE, SKIRT, FLAME,
}
const _KIND: Dictionary[String, Kind] = {
	"hip": Kind.HIP, "chest": Kind.CHEST, "head": Kind.HEAD, "arm": Kind.ARM, "fore": Kind.FORE,
	"weapon": Kind.WEAPON, "blade": Kind.WEAPON, "sack": Kind.SACK, "pet": Kind.PET, "leg": Kind.LEG,
	"shin": Kind.SHIN, "wing": Kind.WING, "neck": Kind.NECK, "jaw": Kind.JAW, "cape": Kind.CAPE,
	"hair": Kind.HAIR, "tail": Kind.TAIL, "drape": Kind.DRAPE, "skirt": Kind.SKIRT, "flame": Kind.FLAME,
}


## 뼈 하나의 원본. 좌표는 발바닥 가운데가 원점이다.
class BoneDef:
	var kind := Kind.FIXED
	## 꼬리2, 망토3처럼 이어진 마디의 순서.
	var index := 1
	## 무기를 든 쪽 팔.
	var main_hand := false
	var parent := -1
	var pivot := Vector2.ZERO
	## 몸의 왼쪽(-1)인지 오른쪽(1)인지.
	var side := 1.0


var texture: Texture2D
var mesh: ArrayMesh
var size := Vector2.ZERO
var bones: Array[BoneDef] = []


func _init(frame_id: StringName) -> void:
	var f := Art.frame(frame_id)
	var rect: Rect2 = f.rect
	var pivot: Vector2 = f.pivot
	texture = f.page
	size = rect.size
	var rig := Art.rig(frame_id)
	var points: PackedVector2Array = []
	var indices: PackedInt32Array = []
	if rig.is_empty():
		_grid(points, indices)
	else:
		for i in range(0, rig.v.size(), 2):
			points.append(Vector2(rig.v[i], rig.v[i + 1]))
		for i in range(0, rig.q.size(), 4):
			_quad(indices, rig.q[i], rig.q[i + 1], rig.q[i + 2], rig.q[i + 3])
		for b: Dictionary in rig.b:
			bones.append(_bone(b, pivot))

	var vertices: PackedVector2Array = []
	var uvs: PackedVector2Array = []
	for p in points:
		vertices.append(p - pivot)
		uvs.append((rect.position + p) / texture.get_size())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var format := Mesh.ARRAY_FLAG_USE_2D_VERTICES as int
	if not bones.is_empty():
		arrays[Mesh.ARRAY_CUSTOM0] = _influences(rig.s, 0, 1.0)
		arrays[Mesh.ARRAY_CUSTOM1] = _influences(rig.s, 1, 1.0 / 255.0)
		format |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		format |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
	# 셰이더가 정점을 옮기므로, 화면 가장자리에서 먼저 사라지지 않게 넉넉히 잡는다
	var box := Rect2(-pivot, size).grow(maxf(size.x, size.y) * 0.5)
	mesh.custom_aabb = AABB(Vector3(box.position.x, box.position.y, -1), Vector3(box.size.x, box.size.y, 2))


func _grid(points: PackedVector2Array, indices: PackedInt32Array) -> void:
	var nx := maxi(4, roundi(size.x / _CELL.x))
	var ny := maxi(4, roundi(size.y / _CELL.y))
	for j in ny + 1:
		for i in nx + 1:
			points.append(Vector2(size.x * i / nx, size.y * j / ny))
	for j in ny:
		for i in nx:
			var a := j * (nx + 1) + i
			_quad(indices, a, a + 1, a + nx + 1, a + nx + 2)


func _quad(indices: PackedInt32Array, a: int, b: int, c: int, d: int) -> void:
	indices.append_array([a, b, c, b, c, d])


## 정점마다 [뼈, 무게, 뼈, 무게...]에서 offset번째 값만 네 개씩 모은다.
func _influences(source: Array, offset: int, unit: float) -> PackedFloat32Array:
	var out: PackedFloat32Array = []
	for s: Array in source:
		for i in 4:
			out.append(s[i * 2 + offset] * unit if i * 2 < s.size() else 0.0)
	return out


func _bone(b: Dictionary, pivot: Vector2) -> BoneDef:
	var d := BoneDef.new()
	var id: String = b.n
	var stem := id.rstrip("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
	d.kind = _KIND.get(stem, Kind.FIXED)
	d.main_hand = id.ends_with("B")
	d.index = maxi(1, id.to_int())
	d.parent = b.p
	d.pivot = Vector2(b.x, b.y) - pivot
	d.side = -1.0 if d.pivot.x < 0.0 else 1.0
	return d
