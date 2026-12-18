extends "res://scripts/combatant.gd"

# ------------------------------------------------------------
# Игрок: top-down 8-directions (Этап 1 roadmap) + способности.
# Гравитация и прыжки убраны; движение — WASD/стрелки + виртуальный
# джойстик (TouchScreenButton'ы шлют те же экшены move_up/down/left/right).
# Анимаций движения в текущем ассете нет — используется flip_h +
# лёгкий «походочный» scale-tilt, чтобы не плодить арт.
# ------------------------------------------------------------

const JOYSTICK_STICK_FACTOR := 1.0   # чувствительность джойстика (0.5..2)

@onready var caster: AbilityCaster = get_node_or_null("AbilityCaster")

var audio_player: AudioStreamPlayer2D = null
var level_up_sound: AudioStream = preload("res://sounds/LevelUp.ogg") if ResourceLoader.exists("res://sounds/LevelUp.ogg") else null

var _move_dir := Vector2.ZERO
var _walk_time := 0.0
var _facing_y := false        # смотрим вверх/вниз (для future 4-dir анимаций)

func _ready():
	# --- Совместимость со старыми именами полей ввода ---
	_register_compat_actions()
	super._ready()
	add_to_group("player")

	audio_player = AudioStreamPlayer2D.new()
	audio_player.max_distance = 300
	audio_player.attenuation = 1.0
	add_child(audio_player)

	# Загрузка данных персонажа
	var data = GameManager.get_current_player()
	if data:
		max_health = data.max_health
		current_health = max_health
		max_mana = data.max_mana
		current_mana = max_mana
		strength = data.strength
		agility = data.agility
		intelligence = data.intelligence
		skill_points = data.skill_points
		gold = data.gold
		weapon_damage = data.weapon_damage
		armor = data.armor
		level = data.level
		current_xp = data.current_xp
		xp_to_next_level = data.xp_to_next_level
		move_speed = 100.0 + agility * 0.5
		var tex = load(data.skin_path)
		if tex:
			UIManager.set_avatar_texture(tex)
	else:
		skill_points = 1

	_update_attack_damage()
	UIManager.update_health(current_health, max_health)
	UIManager.update_mana(current_mana, max_mana)
	UIManager.update_xp(current_xp, xp_to_next_level)
	UIManager.update_gold(gold)
	UIManager.update_player_info(
		GameManager.get_current_player().name if GameManager.get_current_player() else "Игрок", level)

	# Стартовый инвентарь
	if data:
		Inventory.load_entries(data.inventory)
	else:
		Inventory.clear()
		var hp = load("res://Items/HealthPotion.tres")
		var mp = load("res://Items/ManaPotion.tres")
		if hp: Inventory.add_item(hp, 2)
		if mp: Inventory.add_item(mp, 2)
	Inventory.inventory_updated.connect(_save_progress)

	# Способности: подписка на HUD-кнопки скиллбара
	if caster:
		if UIManager.has_signal("ability_requested"):
			UIManager.ability_requested.connect(_on_ability_requested)
		# автоизучение ветки под класс персонажа (демо-режим до UI древа)
		_auto_learn_for_class()

func _register_compat_actions() -> void:
	# Старый проект использовал Move_Left/Move_Right/Jump.
	# Регистрируем новые action'ы top-down, оставляя старые как алиасы.
	_add_key_action("move_up", [KEY_W, KEY_UP])
	_add_key_action("move_down", [KEY_S, KEY_DOWN])
	_add_key_action("move_left", [KEY_A, KEY_LEFT])
	_add_key_action("move_right", [KEY_D, KEY_RIGHT])
	_add_key_action("cast_1", [KEY_1])
	_add_key_action("cast_2", [KEY_2])
	_add_key_action("cast_3", [KEY_3])

func _add_key_action(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)

# ------------------------------------------------------------
# Ввод: клавиатура + джойстик ( joystick emits via TouchScreenButton
# с press_action — см. virtual_joystick.gd )
# ------------------------------------------------------------
func get_input_direction() -> Vector2:
	var x := Input.get_axis("move_left", "move_right")
	var y := Input.get_axis("move_up", "move_down")
	# Внешний джойстик (пишет в _move_dir напрямую)
	if absf(x) < 0.01 and absf(y) < 0.01:
		if _move_dir != Vector2.ZERO:
			return _move_dir.limit_length(1.0)
		return Vector2.ZERO
	return Vector2(x, y).limit_length(1.0)

# Вызывается из джойстика
func set_joystick_vector(v: Vector2) -> void:
	_move_dir = v * JOYSTICK_STICK_FACTOR

func _physics_process(delta: float) -> void:
	super(delta)
	if is_dead:
		return
	_animate_walk(delta)

func _animate_walk(delta: float) -> void:
	if sprite_node == null:
		return
	var moving: bool = velocity.length_squared() > 16.0
	if moving:
		_walk_time += delta * 9.0
		sprite_node.scale.y = 1.0 + sin(_walk_time) * 0.06
	else:
		_walk_time = 0.0
		sprite_node.scale.y = move_toward(sprite_node.scale.y, 1.0, delta * 4.0)

# ------------------------------------------------------------
# Хуки UI
# ------------------------------------------------------------
func _on_health_changed() -> void:
	UIManager.update_health(current_health, max_health)

func _on_mana_changed() -> void:
	UIManager.update_mana(current_mana, max_mana)

func die(killer: Node = null) -> void:
	super(killer)
	print("Игрок погиб! Респавн через ", respawn_time, " сек.")

func _do_respawn() -> void:
	super()
	print("Игрок возродился!")

func level_up() -> void:
	super()
	UIManager.update_player_level(level)
	UIManager._update_stats_panel()
	if level_up_sound and audio_player:
		audio_player.global_position = global_position
		audio_player.stream = level_up_sound
		audio_player.play()
	_save_progress()

# Сохранение / прокачка — без изменений логики, поверх Combatant
func sync_to_data() -> void:
	var data = GameManager.get_current_player()
	if data == null:
		return
	data.level = level
	data.current_xp = current_xp
	data.xp_to_next_level = xp_to_next_level
	data.gold = gold
	data.strength = strength
	data.agility = agility
	data.intelligence = intelligence
	data.skill_points = skill_points
	data.max_health = max_health
	data.max_mana = max_mana
	data.weapon_damage = weapon_damage
	data.armor = armor
	data.inventory = Inventory.to_entries()
	# выученные способности
	if caster:
		data.abilities = caster.learned.keys().map(func(x): return String(x))

func _save_progress() -> void:
	sync_to_data()
	GameManager.save_current_player()

func increase_strength():
	if skill_points > 0:
		strength += 1
		skill_points -= 1
		_update_attack_damage()
		UIManager._update_stats_panel()
		_save_progress()

func increase_agility():
	if skill_points > 0:
		agility += 1
		skill_points -= 1
		move_speed = 100.0 + agility * 0.5
		UIManager._update_stats_panel()
		_save_progress()

func increase_intelligence():
	if skill_points > 0:
		intelligence += 1
		skill_points -= 1
		UIManager._update_stats_panel()
		_save_progress()

func add_gold(amount: int) -> void:
	gold += amount
	UIManager.update_gold(gold)
	_save_progress()

func equip_weapon(bonus: int) -> void:
	weapon_damage += bonus
	_update_attack_damage()
	UIManager._update_stats_panel()
	_save_progress()

func add_item(item: Item, count: int = 1) -> bool:
	return Inventory.add_item(item, count)

# ------------------------------------------------------------
# Способности
# ------------------------------------------------------------
func _on_ability_requested(ability_id: StringName) -> void:
	if caster and caster.cast(ability_id):
		pass

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cast_1"):
		_try_cast_slot(0)
	elif event.is_action_pressed("cast_2"):
		_try_cast_slot(1)
	elif event.is_action_pressed("cast_3"):
		_try_cast_slot(2)

func _try_cast_slot(slot: int) -> void:
	if caster == null or caster.learned.is_empty():
		return
	var ids := caster.learned.keys()
	if slot < ids.size():
		caster.cast(ids[slot])

# Демо-автоизучение: до появления UI дерева навыков выдаём
# способность ветки, соответствующей классу персонажа.
func _auto_learn_for_class() -> void:
	if caster == null:
		return
	var data = GameManager.get_current_player()
	var cls := "warrior"
	if data:
		cls = data.class_key()
	var branch_first := {"warrior": &"power_strike", "rogue": &"backstab", "mage": &"firebolt"}
	var branch_second := {"warrior": &"war_cry", "rogue": &"evasion", "mage": &"venom"}
	# восстанавливаем выученное из сейва
	if data and data.abilities.size() > 0:
		for a in data.abilities:
			caster.learned[StringName(a)] = true
		return
	# иначе учим бесплатную стартовую (skill_point_cost списываем из стартовых очков)
	var first: StringName = branch_first.get(cls, &"power_strike")
	caster.learn(first)
