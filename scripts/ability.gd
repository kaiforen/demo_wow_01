@tool
class_name Ability
extends Resource

# ------------------------------------------------------------
# Ability — data-driven описание способности (Этап 0/2 roadmap).
# Баланс и набор скиллов живут в .tres-файлах, а не в коде:
# новый скилл = один ресурс + id в реестре.
# ------------------------------------------------------------

enum AbilityType { INSTANT, PROJECTILE, AOE }        # мгновенная / снаряд / по площади
enum TargetFilter { ENEMIES, ALLY_SELF }             # кого выбираем в радиусе
enum EffectKind { DAMAGE, HEAL, MANA, STUN, DOT, SHIELD }  # что делаем с целью

@export_group("Идентификация")
@export var id: StringName = &""                     # уникальный id для реестра и сохранений
@export var display_name: String = "Способность"
@export_multiline var description: String = ""
@export_enum("STR", "AGI", "INT") var branch: String = "STR"  # ветка древа прокачки
@export var tier: int = 1                            # глубина в ветке (1 = базовая)
@export var requires: Array[StringName] = []         # id предков в дереве
@export var icon_path: String = ""                   # res://... (пусто — заглушка)

@export_group("Стоимость")
@export var mana_cost: int = 10
@export var cooldown: float = 5.0                    # сек
@export var skill_point_cost: int = 1                # цена изучения в очках навыков

@export_group("Механика")
@export var ability_type: AbilityType = AbilityType.INSTANT
@export var target_filter: TargetFilter = TargetFilter.ENEMIES
@export var effect_kind: EffectKind = EffectKind.DAMAGE
@export var radius: float = 80.0                     # радиус действия / AoE
@export var base_value: int = 12                     # урон/лечение до модификаторов
@export var scaling_stat: String = "STR"             # от какой характеристики растёт
@export var scaling_factor: float = 0.6              # + factor * stat к базовому значению
@export var duration: float = 0.0                    # для STUN/DOT/SHIELD (сек)
@export var tick_interval: float = 1.0               # период тиков DOT
@export var projectile_speed: float = 400.0          # для PROJECTILE

@export_group("Визуал")
@export var color: Color = Color(1.0, 0.6, 0.2)      # цвет партиклов/маркера AoE
@export var sound_path: String = ""                  # опциональный SFX

func _init() -> void:
	if id == &"":
		push_warning("Ability без id: %s" % resource_path)

# Итоговое значение эффекта для конкретного юнита
func compute_value(user: Node) -> int:
	var stat_value: int = 0
	match scaling_stat:
		"STR": stat_value = int(user.get("strength")) if user.get("strength") != null else 0
		"AGI": stat_value = int(user.get("agility")) if user.get("agility") != null else 0
		"INT": stat_value = int(user.get("intelligence")) if user.get("intelligence") != null else 0
	return int(base_value + scaling_factor * stat_value)
