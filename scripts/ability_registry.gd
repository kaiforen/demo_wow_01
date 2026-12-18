@tool
extends Node

# ------------------------------------------------------------
# AbilityRegistry — реестр способностей (data-driven, Этап 0).
# Сканирует res://data/abilities/*.tres и индексирует по id.
# Новый скилл = просто положить .tres в папку, код править не нужно.
# Autoload: scripts/ability_registry.gd
# ------------------------------------------------------------

const ABILITIES_DIR := "res://data/abilities"

var _by_id: Dictionary = {}          # StringName -> Ability
var _by_branch: Dictionary = {}      # String("STR"/"AGI"/"INT") -> Array[Ability]

func _ready() -> void:
	reload_all()

func reload_all() -> void:
	_by_id.clear()
	_by_branch.clear()
	var dir := DirAccess.open(ABILITIES_DIR)
	if dir == null:
		push_warning("AbilityRegistry: папка %s не найдена" % ABILITIES_DIR)
		return
	dir.list_dir_begin()
	var file := dir.get_next()
	while file != "":
		if not dir.current_is_dir() and file.ends_with(".tres"):
			var res := load(ABILITIES_DIR + "/" + file) as Ability
			if res and res.id != &"":
				register(res)
			elif res:
				push_error("AbilityRegistry: %s без id — пропущен" % file)
		file = dir.get_next()
	dir.list_dir_end()
	print("AbilityRegistry: загружено способностей: %d" % _by_id.size())

func register(ability: Ability) -> void:
	_by_id[ability.id] = ability
	var arr: Array = _by_branch.get(ability.branch, [])
	arr.append(ability)
	_by_branch[ability.branch] = arr

func get_ability(id: StringName) -> Ability:
	return _by_id.get(id, null)

func has_ability(id: StringName) -> bool:
	return _by_id.has(id)

func all_ids() -> Array:
	return _by_id.keys()

func branch_abilities(branch: String) -> Array:
	var arr: Array = _by_branch.get(branch, [])
	arr.sort_custom(func(a, b): return a.tier < b.tier)
	return arr
