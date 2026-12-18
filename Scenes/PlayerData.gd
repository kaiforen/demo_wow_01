class_name PlayerData
extends Resource

@export var name: String = "Игрок"
@export var race: String = ""
@export var character_class: String = ""
@export var skin_path: String = "res://face.png"

@export var level: int = 1
@export var current_xp: int = 0
@export var xp_to_next_level: int = 100
@export var gold: int = 0

@export var strength: int = 5
@export var agility: int = 5
@export var intelligence: int = 5
@export var skill_points: int = 1

@export var max_health: int = 100
@export var max_mana: int = 50
@export var weapon_damage: int = 1
@export var armor: int = 1

# ------------------------------------------------------------
# Инвентарь (сериализуемые записи {id, count})
# ------------------------------------------------------------
@export var inventory: Array[Dictionary] = []

# ------------------------------------------------------------
# Выученные способности (id из AbilityRegistry) — Этап 2 roadmap
# ------------------------------------------------------------
@export var abilities: Array[String] = []

# Класс персонажа в нижнем регистре ("warrior"/"rogue"/"mage")
func class_key() -> String:
	return character_class.to_lower()
