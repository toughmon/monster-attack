class_name HeroCard
extends Control
## 아래 패널의 영웅 카드. 왼쪽 얼굴은 선택, 오른쪽은 스킬 버튼이다.

signal face_tapped
signal skill_tapped

const SIZE := Vector2(304, 184)
const _FACE := Vector2(82, 76)
const _SKILL := Vector2(224, 76)
## 스킬 아이콘: 그림 이름, 크기, 각도. shape/로 시작하면 낱장 그림이다.
const _ICONS: Dictionary[StringName, Array] = {
	&"swordsman": ["shape/slash", 84, -0.9],
	&"paladin": ["icon-shield", 82, 0.0],
	&"mage": ["fx-fireball", 86, 0.0],
	&"elf-archer": ["fx-arrow", 104, -0.6],
	&"dwarf-cannoneer": ["fx-explosion", 92, 0.0],
	&"assassin": ["fx-shadow-slash", 86, 0.0],
	&"priestess": ["fx-heal", 86, 0.0],
	&"druid": ["hero-druid-bear", 82, 0.0],
}

var hero: Ally

var _plate: Sprite2D
var _face: Node2D
var _portrait: Sprite2D
var _timer: Label
var _skill := Node2D.new()
var _glow: Sprite2D
var _button: Panel
var _icon: Sprite2D
var _icon_scale := Vector2.ONE
var _cover := ColorRect.new()
var _bar: Bar
var _ready_now := false
var _pop := 0.0


func _init(ally: Ally) -> void:
	hero = ally
	size = SIZE
	_plate = Kit.picture(self, SIZE / 2, Art.shape(&"card"))

	_face = Node2D.new()
	_face.position = _FACE
	add_child(_face)
	_portrait = Kit.picture(_face, Vector2.ZERO, Art.tex("face-%s" % ally.hero.id), 116.0)
	Kit.picture(_face, Vector2.ZERO, Art.shape(&"face_frame"), 134.0)
	Kit.label(_face, Vector2(56, 44), "Lv.%d" % ally.level, { size = 25, bold = true, outline = 12, align = 1 })
	_timer = Kit.label(_face, Vector2.ZERO, "", { size = 62, bold = true, outline = 16 })

	_skill.position = _SKILL
	add_child(_skill)
	_glow = Kit.picture(_skill, Vector2.ZERO, Art.shape(&"glow"), 230.0)
	_glow.modulate = Color("ffc24a")
	_glow.material = Art.additive
	_button = Kit.panel(_skill, Vector2.ZERO, Vector2(132, 134), &"btn-blue")
	var look := _ICONS[ally.hero.id]
	var id: String = look[0]
	_icon = Kit.picture(_skill, Vector2(0, -14), Art.shape(id.trim_prefix("shape/")) if id.begins_with("shape/") else Art.tex(id), look[1])
	_icon.rotation = look[2]
	_icon_scale = _icon.scale
	# 충전되는 만큼 어두운 덮개가 걷힌다
	_cover.color = Color(Kit.INK, 0.66)
	_cover.position = Vector2(-55, -54)
	_cover.size = Vector2(110, 108)
	_cover.mouse_filter = MOUSE_FILTER_IGNORE
	_skill.add_child(_cover)
	Kit.label(_skill, Vector2(0, 46), ally.hero.skill_title, { size = 24, bold = true, outline = 12 })
	_bar = Bar.new(Vector2(SIZE.x / 2, 159), Vector2(SIZE.x - 40.0, 22))
	add_child(_bar)


## 두 손가락으로 스킬을 잇달아 누를 수 있게 둘째 손가락부터는 터치를 직접 받는다.
## 첫 손가락은 엔진이 마우스로 바꿔 보내 준다.
func _gui_input(event: InputEvent) -> void:
	var at := Vector2.ZERO
	var touch := event as InputEventScreenTouch
	var click := event as InputEventMouseButton
	if touch and touch.pressed and touch.index > 0:
		at = touch.position
	elif click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		at = click.position
	else:
		return
	accept_event()
	var on_face := at.x < SIZE.x / 2
	var part := _face if on_face else _skill
	part.scale = Vector2.ONE * 0.9
	create_tween().tween_property(part, ^"scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if on_face:
		Sfx.play(&"tap")
		face_tapped.emit()
	else:
		if not _ready_now:
			Sfx.play(&"deny")
		skill_tapped.emit()


func set_selected(on: bool) -> void:
	_plate.texture = Art.shape(&"card_on" if on else &"card")


func skill_center() -> Vector2:
	return get_global_transform() * _SKILL


func tick(dt: float, pulse: float, usable: bool) -> void:
	_bar.value = hero.hp_ratio()
	_bar.color = Color("f0a030") if _bar.value < 0.35 else Color("67d84a")
	if usable != _ready_now:
		_ready_now = usable
		_pop = 1.0 if usable else 0.0
		_button.add_theme_stylebox_override(&"panel", Kit.style(&"btn-gold" if usable else &"btn-blue"))
	_pop *= exp(-dt * 7.0)
	_cover.visible = not usable
	_cover.scale.y = 1.0 if hero.dead else 1.0 - hero.gauge / 100.0
	_icon.scale = _icon_scale * (1.0 + _pop * 0.5 + (pulse * 0.05 if usable else 0.0))
	_glow.visible = usable
	_glow.modulate.a = 0.35 + pulse * 0.4
	_portrait.modulate = Color("4a5068") if hero.dead else Color.WHITE
	_timer.text = str(ceili(hero.revive_in)) if hero.dead else ""
