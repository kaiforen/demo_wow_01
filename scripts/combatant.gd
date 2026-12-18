@tool
class_name Combatant
extends CharacterBody2D

# ------------------------------------------------------------
# Combatant — общий базовый класс для всех боевых сущностей
# (игрок, боты, враги). Этап 0 roadmap: устранение дублирования
# character_body_2d.gd / BotPlayer.gd / enemy.gd.
#
# Содержит: HP/ману, урон с бронёй и шансом уклонения, всплывающий
# текст урона/уклона, таймер атаки по цели в радиусе, смерть с
# заглушкой коллизий и респавном, реген HP/маны вне боя.
#
# ВНИМАНИЕ: этот скрипт вешается на корневые узлы уже существующих
# сцен (Player / Enemy / Bot), которые сами объявляют `extends
# CharacterBody2D`. Поэтому класс помечен @tool — иначе Godot
# отказывается загружать ресурс-скрипт с другим базовым классом
# поверх готовой сцены. Наследование через `extends Combatant`
# будет использоваться для новых сущностей.
# ------------------------------------------------------------

signal died(combatant: Combatant, killer: Node)
signal leveled_up(combatant: Combatant)
signal damage_taken(combatant: Combatant, amount: int, attacker: Node)
signal healed(combatant: Combatant, amount: int)

# ------------------------------------------------------------
# Параметры движения (top-down, без гравитации)
# ------------------------------------------------------------
## Скорость передвижения, пикс/сек
@export var move_speed: float = 100.0

# ------------------------------------------------------------
# Здоровье и мана
# ------------------------------------------------------------
@export var max_health: int = 100
var current_health: int = 100 :
	set(value):
		current_health = clampi(value, 0, max_health)
		if is_inside_tree():
			_on_health_changed()

@export var max_mana: int = 50
var current_mana: int = 50 :
	set(value):
		current_mana = clampi(value, 0, max_mana)
		if is_inside_tree():
			_on_mana_changed()

# ------------------------------------------------------------
# Опыт и уровень
# ------------------------------------------------------------
@export var xp_to_next_level: int = 100
@export var xp_gain_per_level: float = 1.2   # множитель стоимости след. уровня
@export var health_per_level: int = 10
@export var mana_per_level: int = 5
@export var skill_points_per_level: int = 1
var current_xp: int = 0
var level: int = 1

# ------------------------------------------------------------
# Характеристики
# ------------------------------------------------------------
@export var strength: int = 5
@export var agility: int = 5
@export var intelligence: int = 5
var skill_points: int = 0
const MAX_DODGE_CHANCE := 75

# ------------------------------------------------------------
# Боевые параметры
# ------------------------------------------------------------
@export var weapon_damage: int = 1
@export var armor: int = 1
@export var backstab_multiplier: float = 1.5
var attack_damage: int = 0

@export var attack_cooldown: float = 1.0
@export var attack_range: float = 50.0

# ------------------------------------------------------------
# Регенерация
# ------------------------------------------------------------
@export var health_regen_amount: int = 1
@export var health_regen_interval: float = 1.0
@export var mana_regen_amount: int = 1

# ------------------------------------------------------------
# Смерть / респавн
# ------------------------------------------------------------
@export var respawn_time: float = 30.0
var spawn_position: Vector2 = Vector2.ZERO
var is_dead: bool = false

# ------------------------------------------------------------
# Цели в радиусе атаки
# ------------------------------------------------------------
var targets_in_range: Array = []

# Внутренние ссылки (ищутся мягко — структура сцен может отличаться)
var sprite_node: Node = null
var attack_area: Area2D = null
var attack_timer: Timer = null
var regen_timer: Timer = null
var respawn_timer: Timer = null
var _base_collision_layer: int = 0
var _base_collision_mask: int = 0
var _in_combat: bool = false

func _ready() -> void:
	_base_collision_layer = collision_layer
	_base_collision_mask = collision_mask
	sprite_node = _find_sprite()
	attack_area = get_node_or_null("AttackArea") if get_node_or_null("AttackArea") != null else get_node_or_null("DamageArea")
	spawn_position = global_position
	current_health = max_health
	current_mana = max_mana
	_update_attack_damage()
	_build_timers()
	_connect_attack_area()

# Мягкий поиск спрайта: AnimatedSprite2D или Sprite2D среди детей
func _find_sprite() -> Node:
	for c in get_children():
		if c is AnimatedSprite2D or c is Sprite2D:
			return c
	return null

func _build_timers() -> void:
	attack_timer = Timer.new()
	attack_timer.wait_time = attack_cooldown
	attack_timer.one_shot = false
	attack_timer.timeout.connect(_on_attack_timer_timeout)
	add_child(attack_timer)

	regen_timer = Timer.new()
	regen_timer.wait_time = health_regen_interval
	regen_timer.one_shot = false
	regen_timer.timeout.connect(_on_regen_timer_timeout)
	add_child(regen_timer)
	regen_timer.start()

	respawn_timer = Timer.new()
	respawn_timer.one_shot = true
	respawn_timer.wait_time = respawn_time
	respawn_timer.timeout.connect(_do_respawn)
	add_child(respawn_timer)

func _connect_attack_area() -> void:
	if attack_area == null:
		return
	if not attack_area.body_entered.is_connected(_on_attack_area_body_entered):
		attack_area.body_entered.connect(_on_attack_area_body_entered)
	if not attack_area.body_exited.is_connected(_on_attack_area_body_exited):
		attack_area.body_exited.connect(_on_attack_area_body_exited)

# ------------------------------------------------------------
# Итоговый урон / уклонение
# ------------------------------------------------------------
func _update_attack_damage() -> void:
	attack_damage = strength + weapon_damage

func get_dodge_chance() -> int:
	return mini(agility, MAX_DODGE_CHANCE)

# Группа, members которой считаются врагами этой сущности.
# Переопределяется в потомках/через export ниже.
@export var target_group: String = "enemy"

func _is_valid_target(other: Node) -> bool:
	if other == self or not is_instance_valid(other):
		return false
	if not other.is_in_group(target_group):
		return false
	var hp = other.get("current_health")
	if hp != null and hp <= 0:
		return false
	return true

# ------------------------------------------------------------
# Движение: top-down 8-directions (без гравитации)
# ------------------------------------------------------------
func get_input_direction() -> Vector2:
	# По умолчанию стоит; игрок переопределяет через Input,
	# боты задают velocity из своего AI напрямую.
	return Vector2.ZERO

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	var dir := get_input_direction()
	if dir != Vector2.ZERO:
		velocity = dir * move_speed
		_apply_facing(dir)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, move_speed)
	move_and_slide()
	_refresh_targets()

func _apply_facing(dir: Vector2) -> void:
	if sprite_node == null:
		return
	if dir.x > 0.05:
		sprite_node.flip_h = false
	elif dir.x < -0.05:
		sprite_node.flip_h = true

func _refresh_targets() -> void:
	for other in get_tree().get_nodes_in_group(target_group):
		if not _is_valid_target(other):
			if other in targets_in_range:
				targets_in_range.erase(other)
			continue
		var dist: float = global_position.distance_to(other.global_position)
		if dist <= attack_range:
			if other not in targets_in_range:
				targets_in_range.append(other)
				if attack_timer.is_stopped():
					attack_timer.start()
		elif other in targets_in_range:
			targets_in_range.erase(other)
	if targets_in_range.is_empty():
		attack_timer.stop()
		_in_combat = false
	else:
		_in_combat = true

# ------------------------------------------------------------
# Зона атаки (Area2D-события дополняют проверку по радиусу)
# ------------------------------------------------------------
func _on_attack_area_body_entered(body: Node2D) -> void:
	if not _is_valid_target(body):
		return
	if body not in targets_in_range:
		targets_in_range.append(body)
		if attack_timer.is_stopped():
			attack_timer.start()

func _on_attack_area_body_exited(body: Node2D) -> void:
	if body in targets_in_range:
		targets_in_range.erase(body)
		if targets_in_range.is_empty():
			attack_timer.stop()

func on_enemy_respawned(enemy: Node) -> void:
	# Совместимость с текущим GameManager.notify_enemy_respawned
	_refresh_targets()

# ------------------------------------------------------------
# Таймер атаки
# ------------------------------------------------------------
func _on_attack_timer_timeout() -> void:
	for target in targets_in_range.duplicate():
		if not _is_valid_target(target):
			targets_in_range.erase(target)
			continue
		if target.has_method("take_damage"):
			target.take_damage(attack_damage, self)
		else:
			targets_in_range.erase(target)
	if targets_in_range.is_empty():
		attack_timer.stop()

# ------------------------------------------------------------
# Получение урона (уклонение, броня, бонус со спины)
# ------------------------------------------------------------
func take_damage(amount: int, attacker: Node = null) -> void:
	if is_dead or current_health <= 0:
		return
	if randf() * 100.0 < get_dodge_chance():
		show_floating_text("Увернулся!", Color.GREEN, 30)
		damage_taken.emit(self, 0, attacker)
		return
	var final_damage := amount
	# Бонус «со спины»: для top-down — атака со стороны, противоположной взгляду
	if attacker is Node2D and sprite_node != null:
		var from_left := attacker.global_position.x < global_position.x
		var facing_left := sprite_node.flip_h
		if from_left == facing_left:
			final_damage = int(amount * backstab_multiplier)
	final_damage = maxi(0, final_damage - armor)
	current_health -= final_damage
	show_floating_text("-%d" % final_damage, Color.RED, 40)
	damage_taken.emit(self, final_damage, attacker)
	if current_health <= 0:
		die(attacker)

func heal(amount: int) -> void:
	if is_dead:
		return
	var before := current_health
	current_health += amount
	if current_health > before:
		healed.emit(self, current_health - before)

func add_mana(amount: int) -> void:
	current_mana += amount

func use_mana(amount: int) -> bool:
	if current_mana >= amount:
		current_mana -= amount
		return true
	return false

# ------------------------------------------------------------
# Регенерация (ускоренная вне боя)
# ------------------------------------------------------------
func _on_regen_timer_timeout() -> void:
	if is_dead:
		return
	var hp_mult := 1 if _in_combat else 3
	var mp_mult := 1 if _in_combat else 3
	if current_health < max_health:
		current_health += health_regen_amount * hp_mult
	if current_mana < max_mana:
		current_mana += mana_regen_amount * mp_mult

# ------------------------------------------------------------
# Опыт и уровни
# ------------------------------------------------------------
func gain_xp(amount: int) -> void:
	current_xp += amount
	while current_xp >= xp_to_next_level:
		current_xp -= xp_to_next_level
		level_up()

func level_up() -> void:
	level += 1
	xp_to_next_level = int(xp_to_next_level * xp_gain_per_level)
	max_health += health_per_level
	max_mana += mana_per_level
	current_health = max_health
	current_mana = max_mana
	skill_points += skill_points_per_level
	leveled_up.emit(self)

# ------------------------------------------------------------
# Смерть и респавн
# ------------------------------------------------------------
func die(killer: Node = null) -> void:
	if is_dead:
		return
	is_dead = true
	died.emit(self, killer)
	set_physics_process(false)
	hide()
	collision_layer = 0
	collision_mask = 0
	if attack_area:
		attack_area.monitoring = false
		attack_area.monitorable = false
	if attack_timer:
		attack_timer.stop()
	if regen_timer:
		regen_timer.stop()
	targets_in_range.clear()
	if respawn_timer:
		respawn_timer.start(respawn_time)

func _do_respawn() -> void:
	is_dead = false
	current_health = max_health
	current_mana = max_mana
	global_position = spawn_position
	show()
	collision_layer = _base_collision_layer
	collision_mask = _base_collision_mask
	if attack_area:
		attack_area.monitoring = true
		attack_area.monitorable = true
	set_physics_process(true)
	if regen_timer:
		regen_timer.start()
	_refresh_targets()

# Хук для потомков: обновить UI после изменения HP/маны
func _on_health_changed() -> void:
	pass

func _on_mana_changed() -> void:
	pass

# ------------------------------------------------------------
# Всплывающий текст (общая реализация вместо трёх копий)
# ------------------------------------------------------------
func show_floating_text(text: String, color: Color, font_size: int = 40) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var default_font := ThemeDB.fallback_font
	if default_font:
		label.add_theme_font_override("font", default_font)
	var ui_layer = get_tree().current_scene.get_node_or_null("UI")
	if ui_layer == null:
		ui_layer = CanvasLayer.new()
		ui_layer.name = "UI"
		ui_layer.layer = 10
		get_tree().current_scene.add_child(ui_layer)
	ui_layer.add_child(label)
	var camera := get_viewport().get_camera_2d()
	if camera:
		label.position = camera.get_canvas_transform() * (global_position + Vector2(0, -10))
	else:
		label.position = get_viewport().get_visible_rect().size / 2
	var tween := get_tree().create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 100, 1.0)
	tween.tween_property(label, "modulate:a", 0.0, 0.7).set_delay(0.3)
	tween.tween_callback(label.queue_free).set_delay(1.0)
