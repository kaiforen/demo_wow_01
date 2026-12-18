extends Node

# ------------------------------------------------------------
# Константы формата сохранений
# ------------------------------------------------------------
const SAVE_DIR := "user://saves/"
const SAVE_FILE := "players.save"
const SAVE_VERSION := 4

# Флаг: предыдущая загрузка сейва завершилась ошибкой
var _last_load_failed := false

# ------------------------------------------------------------
# Загрузка всех персонажей
# ------------------------------------------------------------
func load_all_players() -> Array[PlayerData]:
	var result: Array[PlayerData] = []
	_last_load_failed = false

	var path = SAVE_DIR + SAVE_FILE
	if not FileAccess.file_exists(path):
		return result

	var file = FileAccess.open(path, FileAccess.READ)
	if not file:
		push_warning("SaveManager: не удалось открыть файл сохранения (ошибка " + str(FileAccess.get_open_error()) + ")")
		return result

	# allow_objects = true — иначе Resource-сейвы приходят как EncodedObjectAsID
	var data = file.get_var(true)
	var file_length = file.get_length()
	file.close()

	# Файл непустой, но прочитать не удалось – копия в .bak и фиксируем сбой
	if data == null:
		if file_length > 0:
			_backup_save(path)
			_last_load_failed = true
			push_warning("SaveManager: файл сохранения повреждён, копия скопирована в players.save.bak")
		return result

	# Новый формат: Dictionary {version: int, players: Array[Dictionary]}
	if data is Dictionary:
		var version = int(data.get("version", 1))
		if version > SAVE_VERSION:
			push_warning("SaveManager: версия сейва (" + str(version) + ") новее текущей (" + str(SAVE_VERSION) + "), пробуем прочитать")
		var players_data = data.get("players")
		if players_data is Array:
			if players_data.is_empty():
				return result
			for entry in players_data:
				if entry is Dictionary:
					result.append(_deserialize(entry))
				else:
					push_warning("SaveManager: пропущена повреждённая запись персонажа")
			if result.is_empty():
				_backup_save(path)
				_last_load_failed = true
				push_warning("SaveManager: персонажи не удалось прочитать, копия скопирована в players.save.bak")
		else:
			_backup_save(path)
			_last_load_failed = true
			push_warning("SaveManager: повреждённый формат сейва, копия скопирована в players.save.bak")
		return result

	# Старый формат v1: массив PlayerData (или EncodedObjectAsID из совсем старых сейвов)
	if data is Array:
		if data.is_empty():
			return result
		for entry in data:
			if entry is PlayerData:
				result.append(entry)
			elif entry is Dictionary:
				result.append(_deserialize(entry))
			else:
				push_warning("SaveManager: пропущен битый элемент старого сейва")
		if result.is_empty():
			_backup_save(path)
			_last_load_failed = true
			push_warning("SaveManager: старый сейв не удалось прочитать, копия скопирована в players.save.bak")
		return result

	# Неизвестный тип данных
	_backup_save(path)
	_last_load_failed = true
	push_warning("SaveManager: неизвестный формат сейва, копия скопирована в players.save.bak")
	return result

# ------------------------------------------------------------
# Сохранение списка персонажей (атомарная запись через .tmp + .bak)
# ------------------------------------------------------------
func save_all_players(players: Array[PlayerData]) -> bool:
	# Если предыдущее чтение сейва упало, а список пуст – не затираем данные
	if _last_load_failed and players.is_empty():
		push_error("SaveManager: отказано в записи – предыдущее чтение сейва завершилось с ошибкой, а список пуст")
		return false

	# make_dir_recursive_absolute / rename_absolute работают с абсолютными путями,
	# поэтому user:// раскрываем через OS.get_user_data_dir()
	var saves_dir = OS.get_user_data_dir().path_join("saves")
	var mk_err = DirAccess.make_dir_recursive_absolute(saves_dir)
	if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
		push_error("SaveManager: ошибка создания папки saves (код " + str(mk_err) + ")")
		return false

	# 1) Пишем во временный файл БЕЗ full_objects – данные плоские (словари)
	var tmp_path = SAVE_DIR + SAVE_FILE + ".tmp"
	var file = FileAccess.open(tmp_path, FileAccess.WRITE)
	if not file:
		push_error("SaveManager: не удалось создать временный файл (ошибка " + str(FileAccess.get_open_error()) + ")")
		return false

	var serialized: Array[Dictionary] = []
	for player in players:
		serialized.append(_serialize(player))
	var ok := file.store_var({"version": SAVE_VERSION, "players": serialized})
	file.flush()
	file.close()
	if not ok:
		push_error("SaveManager: не удалось записать временный файл сейва: " + tmp_path)
		return false

	# 2) Копируем текущий сейв в .bak
	var save_path = SAVE_DIR + SAVE_FILE
	if FileAccess.file_exists(save_path):
		_backup_save(save_path)

	# 3) Удаляем текущий сейв и переименовываем временный файл
	var save_abs = saves_dir.path_join(SAVE_FILE)
	var tmp_abs = saves_dir.path_join(SAVE_FILE + ".tmp")
	if FileAccess.file_exists(save_abs):
		DirAccess.remove_absolute(save_abs)
	var rename_err = DirAccess.rename_absolute(tmp_abs, save_abs)
	if rename_err != OK:
		push_error("SaveManager: ошибка переименования временного файла (код " + str(rename_err) + ")")
		return false
	return true

# ------------------------------------------------------------
# Добавление нового персонажа (отказ при совпадении имени)
# ------------------------------------------------------------
func add_player(player_data: PlayerData) -> bool:
	if player_data == null:
		push_error("SaveManager: попытка добавить пустые данные персонажа")
		return false
	var players = load_all_players()
	for p in players:
		if p.name == player_data.name:
			push_warning("SaveManager: такое имя уже занято: " + player_data.name)
			return false
	players.append(player_data)
	return save_all_players(players)

# ------------------------------------------------------------
# Удаление персонажа по индексу
# ------------------------------------------------------------
func delete_player(index: int) -> bool:
	var players = load_all_players()
	if index < 0 or index >= players.size():
		push_warning("SaveManager: неверный индекс персонажа: " + str(index))
		return false
	players.remove_at(index)
	return save_all_players(players)

# ------------------------------------------------------------
# Приведение PlayerData к словарю (все 16 полей)
# ------------------------------------------------------------
func _serialize(player: PlayerData) -> Dictionary:
	return {
		"name": player.name,
		"race": player.race,
		"character_class": player.character_class,
		"skin_path": player.skin_path,
		"level": player.level,
		"current_xp": player.current_xp,
		"xp_to_next_level": player.xp_to_next_level,
		"gold": player.gold,
		"strength": player.strength,
		"agility": player.agility,
		"intelligence": player.intelligence,
		"skill_points": player.skill_points,
		"max_health": player.max_health,
		"max_mana": player.max_mana,
		"weapon_damage": player.weapon_damage,
		"armor": player.armor,
		"inventory": player.inventory,   # v3: сериализуемые записи инвентаря {id, count}
		"abilities": player.abilities,    # v4: id выученных способностей
	}

# ------------------------------------------------------------
# Восстановление PlayerData из словаря (дефолты как в PlayerData.gd)
# ------------------------------------------------------------
func _deserialize(data: Dictionary) -> PlayerData:
	var player = PlayerData.new()
	player.name = str(data.get("name", "Игрок"))
	player.race = str(data.get("race", ""))
	player.character_class = str(data.get("character_class", ""))
	player.skin_path = str(data.get("skin_path", "res://face.png"))
	player.level = int(data.get("level", 1))
	player.current_xp = int(data.get("current_xp", 0))
	player.xp_to_next_level = int(data.get("xp_to_next_level", 100))
	player.gold = int(data.get("gold", 0))
	player.strength = int(data.get("strength", 5))
	player.agility = int(data.get("agility", 5))
	player.intelligence = int(data.get("intelligence", 5))
	player.skill_points = int(data.get("skill_points", 1))
	player.max_health = int(data.get("max_health", 100))
	player.max_mana = int(data.get("max_mana", 50))
	player.weapon_damage = int(data.get("weapon_damage", 1))
	player.armor = int(data.get("armor", 1))

	var inv: Array[Dictionary] = []
	if data.has("inventory"):
		var inv_raw = data.get("inventory")
		if inv_raw is Array:
			for e in inv_raw:
				if e is Dictionary:
					inv.append(e)
	else:
		# Миграция сейва v2: стартовые зелья
		inv.append({"id": "health_potion", "count": 2})
		inv.append({"id": "mana_potion", "count": 2})
	player.inventory = inv
	
	# v4: выученные способности (старые сейвы -> пустой список)
	var ab: Array[String] = []
	if data.has("abilities"):
		var ab_raw = data.get("abilities")
		if ab_raw is Array:
			for a in ab_raw:
				ab.append(str(a))
	player.abilities = ab
	return player

# ------------------------------------------------------------
# Копия файла сейва в players.save.bak
# ------------------------------------------------------------
func _backup_save(path: String) -> void:
	var src = FileAccess.open(path, FileAccess.READ)
	if not src:
		push_warning("SaveManager: не удалось открыть файл для бэкапа (ошибка " + str(FileAccess.get_open_error()) + ")")
		return
	var bytes = src.get_buffer(src.get_length())
	src.close()
	var bak = FileAccess.open(path + ".bak", FileAccess.WRITE)
	if not bak:
		push_warning("SaveManager: не удалось создать бэкап (ошибка " + str(FileAccess.get_open_error()) + ")")
		return
	bak.store_buffer(bytes)
	bak.close()