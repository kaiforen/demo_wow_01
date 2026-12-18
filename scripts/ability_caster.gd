@tool
class_name AbilityCaster
extends Node

# ------------------------------------------------------------
# AbilityCaster — компонент способностей (Этап 2 roadmap).
# Вешается как дочерний узел на Combatant (игрок/бот).
# Хранит выученные способности, кулдауны и применяет эффекты:
#   INSTANT / AOE / PROJECTILE + DAMAGE / HEAL / STUN / DOT / SHIELD.
# Данные берутся из AbilityRegistry (.tres), код не содержит баланса.
# ------------------------------------------------------------

signal ability_cast(ability: Ability)
signal cooldown_started(ability_id: StringName, duration: float)

var owner_combatant: Combatant = null
var learned: Dictionary = {}        # StringName -> true
var _cooldowns: Dictionary = {}     # StringName -> float (сек осталось)
var _effects: Array = []            # активные DoT/щиты/станы

const TARGET_GROUP := "enemy"
const ALLY_GROUP := "player"

func _ready() -> void:
	owner_combatant = get_parent() as Combatant
	assert(owner_combatant != null, "AbilityCaster должен быть ребёнком Combatant")

func _process(delta: float) -> void:
	for key in _cooldowns.keys():
		_cooldowns[key] = maxf(0.0, _cooldowns[key] - delta)
	_tick_effects(delta)

# -------------------- изучение --------------------
func learn(ability_id: StringName) -> bool:
	var ab := AbilityRegistry.get_ability(ability_id) if has_node("/root/AbilityRegistry") else _registry_fallback(ability_id)
	if ab == null:
		push_warning("AbilityCaster: неизвестная способность %s" % ability_id)
		return false
	# требование предков из дерева
	for req in ab.requires:
		if not learned.has(req):
			return false
	if owner_combatant.skill_points < ab.skill_point_cost:
		return false
	owner_combatant.skill_points -= ab.skill_point_cost
	learned[ab.id] = true
	return true

func knows(ability_id: StringName) -> bool:
	return learned.has(ability_id)

func remaining_cooldown(ability_id: StringName) -> float:
	return _cooldowns.get(ability_id, 0.0)

func is_ready(ability_id: StringName) -> bool:
	return learned.has(ability_id) and remaining_cooldown(ability_id) <= 0.0

# Registry — autoload; при запуске из редактора (@tool) его может не быть
func _registry_fallback(ability_id: StringName) -> Ability:
	var dir := DirAccess.open("res://data/abilities")
	if dir == null:
		return null
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		if f.ends_with(".tres"):
			var res := load("res://data/abilities/" + f) as Ability
			if res and res.id == ability_id:
				return res
		f = dir.get_next()
	return null

# -------------------- применение --------------------
func cast(ability_id: StringName) -> bool:
	if not is_ready(ability_id):
		return false
	var ab := _resolve(ability_id)
	if ab == null:
		return false
	if not owner_combatant.use_mana(ab.mana_cost):
		owner_combatant.show_floating_text("Нет маны!", Color.CORNFLOWER_BLUE, 26)
		return false
	_cooldowns[ab.id] = ab.cooldown
	cooldown_started.emit(ab.id, ab.cooldown)
	match ab.ability_type:
		Ability.AbilityType.INSTANT:
			_cast_instant(ab)
		Ability.AbilityType.AOE:
			_cast_aoe(ab)
		Ability.AbilityType.PROJECTILE:
			_cast_projectile(ab)
	ability_cast.emit(ab)
	return true

func _resolve(ability_id: StringName) -> Ability:
	if has_node("/root/AbilityRegistry"):
		return AbilityRegistry.get_ability(ability_id)
	return _registry_fallback(ability_id)

func _cast_instant(ab: Ability) -> void:
	if ab.target_filter == Ability.TargetFilter.ALLY_SELF:
		_apply_effect_to_target(ab, owner_combatant, ab.compute_value(owner_combatant))
		_flash_circle(global_position(), ab.radius if ab.radius > 0 else 30.0, ab.color)
		return
	var t := _nearest_enemy(ab.radius if ab.radius > 0 else 90.0)
	if t == null:
		owner_combatant.show_floating_text("Нет цели", Color.GRAY, 24)
		_cooldowns[ab.id] = 0.5   # мягкий откат вместо полного
		return
	_apply_effect_to_target(ab, t, ab.compute_value(owner_combatant))
	_spawn_slash(t.global_position(), ab.color)

func _cast_aoe(ab: Ability) -> void:
	var value := ab.compute_value(owner_combatant)
	var hit_any := false
	for n in get_tree().get_nodes_in_group(TARGET_GROUP):
		if n is Node2D and n != owner_combatant and global_position().distance_to(n.global_position) <= ab.radius:
			_apply_effect_to_target(ab, n, value)
			hit_any = true
	_flash_circle(global_position(), ab.radius, ab.color)
	if not hit_any:
		owner_combatant.show_floating_text("Мимо", Color.GRAY, 24)

func _cast_projectile(ab: Ability) -> void:
	var target := _nearest_enemy(ab.radius)
	var dir := Vector2.RIGHT
	if target:
		dir = (target.global_position - global_position()).normalized()
	elif owner_combatant.sprite_node and owner_combatant.sprite_node.flip_h:
		dir = Vector2.LEFT
	_spawn_projectile(dir, ab)

func global_position() -> Vector2:
	return owner_combatant.global_position

# -------------------- эффекты --------------------
func _apply_effect_to_target(ab: Ability, target: Node, value: int) -> void:
	match ab.effect_kind:
		Ability.EffectKind.DAMAGE:
			if target.has_method("take_damage"):
				target.take_damage(value, owner_combatant)
		Ability.EffectKind.HEAL:
			if target.has_method("heal"):
				target.heal(value)
				target.show_floating_text("+%d" % value, Color.GREEN, 34)
		Ability.EffectKind.MANA:
			target.add_mana(value)
		Ability.EffectKind.STUN:
			_stun(target, ab.duration)
		Ability.EffectKind.DOT:
			_apply_dot(ab, target, value)
		Ability.EffectKind.SHIELD:
			_apply_shield(target, value, ab.duration)

func _stun(target: Node, duration: float) -> void:
	if target is CanvasItem:
		var orig_mod: Color = target.modulate
		target.modulate = Color(0.7, 0.7, 1.0)
		get_tree().create_tween().tween_property(target, "modulate", orig_mod, duration)
	# враги-сайдскроллеры: временно обнуляем скорость атаки
	if target.has_method("set_stunned"):
		target.set_stunned(duration)
	else:
		# универсально: глушим их attack_timer
		var at = target.get("attack_timer")
		if at is Timer and not at.is_stopped():
			at.stop()
			target.get_tree().create_tween().tween_interval(duration)
			# таймер перезапустится сам при входе цели в радиус

func _apply_dot(ab: Ability, target: Node, tick_damage: int) -> void:
	_effects.append({
		"type": "dot", "target": target, "damage": tick_damage,
		"left": ab.duration, "interval": ab.tick_interval, "acc": 0.0,
		"color": ab.color, "source": owner_combatant,
	})
	target.show_floating_text("Яд!", ab.color, 26)

func _apply_shield(target: Node, chance_block: int, duration: float) -> void:
	target.set_meta("shield_until", Time.get_ticks_msec() / 1000.0 + duration)
	target.set_meta("shield_chance", chance_block)
	target.show_floating_text("Щит!", ab_color_hint(), 28)

func ab_color_hint() -> Color:
	return Color(0.3, 0.9, 1.0)

func _tick_effects(delta: float) -> void:
	for i in range(_effects.size() - 1, -1, -1):
		var e: Dictionary = _effects[i]
		e["left"] -= delta
		e["acc"] += delta
		var tgt: Node = e["target"]
		if e["left"] <= 0 or not is_instance_valid(tgt):
			_effects.remove_at(i)
			continue
		if e["type"] == "dot" and e["acc"] >= e["interval"]:
			e["acc"] = 0.0
			if tgt.has_method("take_damage"):
				tgt.take_damage(e["damage"], e["source"])
				tgt.show_floating_text("-%d" % e["damage"], e["color"], 26)

# -------------------- поиск целей --------------------
func _nearest_enemy(max_dist: float) -> Node2D:
	var best: Node2D = null
	var best_d := max_dist
	for n in get_tree().get_nodes_in_group(TARGET_GROUP):
		if not (n is Node2D) or not is_instance_valid(n):
			continue
		var hp = n.get("current_health")
		if hp != null and hp <= 0:
			continue
		var d: float = global_position().distance_to(n.global_position)
		if d <= best_d:
			best_d = d
			best = n
	return best

# -------------------- визуал (без ассетов) --------------------
func _spawn_slash(pos: Vector2, color: Color) -> void:
	var marker := Node2D.new()
	marker.position = pos
	var poly := Polygon2D.new()
	poly.polygon = PackedVector2Array([Vector2(-14, 4), Vector2(14, -4), Vector2(12, 0), Vector2(-12, 8)])
	poly.color = color
	marker.add_child(poly)
	owner_combatant.get_parent().add_child(marker)
	var tw := get_tree().create_tween()
	tw.tween_property(marker, "scale", Vector2(1.6, 1.6), 0.12)
	tw.parallel().tween_property(poly, "modulate:a", 0.0, 0.25)
	tw.tween_callback(marker.queue_free)

func _flash_circle(pos: Vector2, radius: float, color: Color) -> void:
	var circle := Node2D.new()
	circle.position = pos
	var poly := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		pts.append(Vector2(cos(a), sin(a)) * radius)
	poly.polygon = pts
	poly.color = Color(color.r, color.g, color.b, 0.35)
	circle.add_child(poly)
	owner_combatant.get_parent().add_child(circle)
	var tw := get_tree().create_tween()
	tw.tween_property(poly, "modulate:a", 0.0, 0.45)
	tw.tween_callback(circle.queue_free)

func _spawn_projectile(dir: Vector2, ab: Ability) -> void:
	var proj := Node2D.new()
	proj.position = global_position()
	var ball := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 10:
		var a := TAU * i / 10.0
		pts.append(Vector2(cos(a), sin(a)) * 6.0)
	ball.polygon = pts
	ball.color = ab.color
	proj.add_child(ball)
	owner_combatant.get_parent().add_child(proj)
	var travel := ab.radius
	var dur: float = travel / maxf(ab.projectile_speed, 50.0)
	var target_pos: Vector2 = proj.position + dir * travel
	var tw := get_tree().create_tween()
	tw.tween_property(proj, "position", target_pos, dur)
	# Простая трассировка: каждые ~60 px проверяем столкновение со врагами.
	var steps := maxi(1, int(travel / 60.0))
	var step_dir := dir * minf(60.0, travel / float(steps))
	var cur_pos: Vector2 = proj.position
	for s in steps:
		cur_pos += step_dir
		var cp := cur_pos
		tw.tween_callback(_projectile_check.bind(cp, ab, proj))
	tw.tween_callback(_projectile_impact.bind(target_pos, ab, proj))

func _projectile_check(pos: Vector2, ab: Ability, proj: Node) -> void:
	if not is_instance_valid(proj):
		return
	for n in get_tree().get_nodes_in_group(TARGET_GROUP):
		if n is Node2D and is_instance_valid(n) and pos.distance_to(n.global_position) < 22.0:
			if n.has_method("take_damage"):
				n.take_damage(ab.compute_value(owner_combatant), owner_combatant)
			_spawn_slash(n.global_position(), ab.color)
			proj.queue_free()
			return

func _projectile_impact(pos: Vector2, ab: Ability, proj: Node) -> void:
	if is_instance_valid(proj):
		proj.queue_free()
	for n in get_tree().get_nodes_in_group(TARGET_GROUP):
		if n is Node2D and is_instance_valid(n) and pos.distance_to(n.global_position) < 40.0:
			if n.has_method("take_damage"):
				n.take_damage(ab.compute_value(owner_combatant), owner_combatant)
	_flash_circle(pos, 40.0, ab.color)
