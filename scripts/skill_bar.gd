@tool
extends Node

# ------------------------------------------------------------
# SkillBar — скиллбар + виртуальный джойстик для Android
# (Этапы 1–2 roadmap). Создаёт UI программно, без новых ассетов:
#   • слева внизу — круглая зона джойстика (drag → вектор движения)
#   • справа внизу — 3 кнопки способностей с кулдун-затемнением
# Кнопки шлют UIManager.ability_requested; игрок подписывается сам.
# Узел добавляется в HUD автоматически из show_hud() (см. ниже)
# либо кладётся в сцену уровня как дочерний Control.
# ------------------------------------------------------------

const BAR_SIZE := Vector2(300, 96)
const BTN_SIZE := 78.0
const JOY_RADIUS := 64.0
const KNOB_RADIUS := 26.0

var joy_zone: Control
var joy_knob: Polygon2D
var joy_vector := Vector2.ZERO
var _joy_touch_id := -1

var buttons: Array[Button] = []
var cooldown_overlays: Array[ColorRect] = []
var bound_caster: AbilityCaster = null

func _ready() -> void:
	if not (get_parent() is CanvasLayer) and not (get_parent() is Control):
		push_warning("SkillBar лучше класть в CanvasLayer HUD")
	set_process(true)
	_build_joystick()
	_build_buttons()

func _build_joystick() -> void:
	joy_zone = Control.new()
	joy_zone.name = "JoystickZone"
	joy_zone.mouse_filter = Control.MOUSE_FILTER_STOP
	# позиция: низ экрана слева (учитываем safe area через anchors)
	joy_zone.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joy_zone.position = Vector2(24, -BAR_SIZE.y - 24)
	joy_zone.size = Vector2(BAR_SIZE.y + 40, BAR_SIZE.y + 40)
	joy_zone.gui_input.connect(_on_joy_gui_input)
	add_child(joy_zone)

	var base := Polygon2D.new()
	base.name = "Base"
	base.polygon = _circle_points(JOY_RADIUS)
	base.color = Color(1, 1, 1, 0.15)
	base.position = joy_zone.size / 2
	joy_zone.add_child(base)

	joy_knob = Polygon2D.new()
	joy_knob.name = "Knob"
	joy_knob.polygon = _circle_points(KNOB_RADIUS)
	joy_knob.color = Color(1, 1, 1, 0.45)
	joy_knob.position = joy_zone.size / 2
	joy_zone.add_child(joy_knob)

func _build_buttons() -> void:
	var holder := HBoxContainer.new()
	holder.name = "AbilityButtons"
	holder.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	holder.position = Vector2(-BAR_SIZE.x - 24, -BTN_SIZE - 24)
	holder.add_theme_constant_override("separation", 12)
	add_child(holder)
	for i in 3:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(BTN_SIZE, BTN_SIZE)
		btn.text = str(i + 1)
		btn.focus_mode = Control.FOCUS_NONE
		var clip := Panel.new() # фон-скругление имитируем тенью
		btn.add_child(clip)
		btn.modulate = Color(0.9, 0.85, 0.7)
		var idx := i
		btn.pressed.connect(func(): _on_ability_button(idx))
		holder.add_child(btn)
		buttons.append(btn)

		var cd := ColorRect.new()
		cd.color = Color(0, 0, 0, 0.55)
		cd.visible = false
		cd.set_anchors_preset(Control.PRESET_TOP_WIDE)
		cd.offset_left = 0
		cd.offset_right = 0
		cd.offset_top = 0
		cd.offset_bottom = BTN_SIZE
		btn.add_child(cd)
		cooldown_overlays.append(cd)

func _circle_points(r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(Vector2(cos(a), sin(a)) * r)
	return pts

# -------------------- джойстик --------------------
func _on_joy_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_joy_touch_id = event.index
			_update_joy(event.position)
		else:
			if event.index == _joy_touch_id:
				_joy_touch_id = -1
				_reset_joy()
	elif event is InputEventScreenDrag and event.index == _joy_touch_id:
		_update_joy(event.position)
	elif event is InputEventMouseButton:
		# десктоп-отладка мышью (emulate_touch включён, но и мышь ловим)
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_update_joy(event.position)
		else:
			_reset_joy()
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_update_joy(event.position)

func _update_joy(pos: Vector2) -> void:
	var center := joy_zone.global_position + joy_zone.size / 2
	var v := pos - center
	if v.length() > JOY_RADIUS:
		v = v.normalized() * JOY_RADIUS
	joy_knob.position = joy_zone.size / 2 + v
	joy_vector = v / JOY_RADIUS
	_push_to_player()

func _reset_joy() -> void:
	joy_vector = Vector2.ZERO
	joy_knob.position = joy_zone.size / 2
	_push_to_player()

func _push_to_player() -> void:
	for p in get_tree().get_nodes_in_group("player"):
		if p.has_method("set_joystick_vector"):
			p.set_joystick_vector(joy_vector)

# -------------------- способности --------------------
func _on_ability_button(index: int) -> void:
	if bound_caster == null:
		_find_caster()
	var ab_id := _slot_id(index)
	if ab_id == &"":
		return
	# сначала напрямую в кастер, затем — через шину UIManager
	if bound_caster != null and bound_caster.cast(ab_id):
		return
	if has_node("/root/UIManager") and UIManager.has_signal("ability_requested"):
		UIManager.ability_requested.emit(ab_id)

func bind_caster(caster: AbilityCaster) -> void:
	bound_caster = caster

func _find_caster() -> void:
	for p in get_tree().get_nodes_in_group("player"):
		var c := p.get_node_or_null("AbilityCaster")
		if c is AbilityCaster:
			bind_caster(c)
			return

func _process(delta: float) -> void:
	if bound_caster == null:
		_find_caster()
		_refresh_labels()
		return
	for i in buttons.size():
		var ab_id: StringName = _slot_id(i)
		var remaining: float = bound_caster.remaining_cooldown(ab_id) if bound_caster.knows(ab_id) else 0.0
		var overlay: ColorRect = cooldown_overlays[i]
		if remaining > 0.0:
			overlay.visible = true
			var ab = _resolve(ab_id)
			var frac: float = clampf(remaining / maxf(ab.cooldown, 0.1), 0.0, 1.0) if ab else 0.0
			overlay.offset_top = -BTN_SIZE * (1.0 - frac)
			buttons[i].text = "%.0f" % remaining
		else:
			overlay.visible = false
			_refresh_label(i)

func _slot_id(i: int) -> StringName:
	# слоты соответствуют первым трём выученным умениям кастера
	if bound_caster == null:
		return &""
	var ids: Array = bound_caster.learned.keys()
	return StringName(ids[i]) if i < ids.size() else &""

func _refresh_labels() -> void:
	for i in buttons.size():
		_refresh_label(i)

func _refresh_label(i: int) -> void:
	if bound_caster == null:
		return
	var id := _slot_id(i)
	var ab = _resolve(id)
	if ab:
		buttons[i].text = ab.display_name.left(6)
		buttons[i].tooltip_text = "%s\n%s" % [ab.display_name, ab.description]
	else:
		buttons[i].text = str(i + 1)

func _resolve(id: StringName) -> Ability:
	if id == &"":
		return null
	if has_node("/root/AbilityRegistry"):
		return AbilityRegistry.get_ability(id)
	return null
