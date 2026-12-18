extends Node

# События скиллбара (Этап 2 roadmap)
signal ability_requested(ability_id: StringName)

# Ссылка на CanvasLayer с HUD
var hud: CanvasLayer

# Ссылки на полоски и их внутренние метки
var health_bar: ProgressBar
var health_label: Label
var mana_bar: ProgressBar
var mana_label: Label
var xp_bar: ProgressBar
var xp_label: Label

# Метки для имени и уровня (поверх иконки)
var player_name_label: Label
var player_level_label: Label

# Панель статов персонажа
var stats_panel: Control

# Аватарка (TextureRect)
var avatar: TextureRect

# Путь к текстуре фона панели
var panel_texture_path = "res://image18910200 — копия.png"

# Кнопки увеличения характеристик
var str_plus_button: Button
var agi_plus_button: Button
var int_plus_button: Button

# Ссылка на метку очков навыков
var skill_points_label: Label

# ------------------------------------------------------------
# _ready() – создаёт интерфейс
# ------------------------------------------------------------
func _ready():
	hud = CanvasLayer.new()
	hud.name = "HUD"
	hud.layer = 20
	add_child(hud)

	# --- Аватарка (TextureRect с обработкой клика) ---
	avatar = TextureRect.new()
	avatar.position = Vector2(10, 10)
	avatar.size = Vector2(100, 100)
	avatar.mouse_filter = Control.MOUSE_FILTER_STOP
	avatar.gui_input.connect(_on_avatar_gui_input)
	hud.add_child(avatar)
	# Загружаем дефолтную текстуру (будет заменена из сохранения)
	var default_tex = load("res://face.png")
	if default_tex:
		avatar.texture = default_tex
		avatar.expand = true
		avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT

	# --- Имя игрока (поверх аватарки) ---
	player_name_label = Label.new()
	player_name_label.text = "Игрок"
	player_name_label.add_theme_font_size_override("font_size", 16)
	player_name_label.add_theme_color_override("font_color", Color.YELLOW)
	player_name_label.add_theme_color_override("font_outline_color", Color.BLACK)
	player_name_label.add_theme_constant_override("outline_size", 2)
	player_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	player_name_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	player_name_label.position = Vector2(19, 87)
	player_name_label.size = Vector2(100, 30)
	player_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(player_name_label)

	# --- Уровень игрока (поверх аватарки) ---
	player_level_label = Label.new()
	player_level_label.text = "1"
	player_level_label.add_theme_font_size_override("font_size", 18)
	player_level_label.add_theme_color_override("font_color", Color.YELLOW)
	player_level_label.add_theme_color_override("font_outline_color", Color.BLACK)
	player_level_label.add_theme_constant_override("outline_size", 2)
	player_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	player_level_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	player_level_label.position = Vector2(-24, 72)
	player_level_label.size = Vector2(100, 30)
	player_level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(player_level_label)

	# --- Полоски ---
	var health_data = _create_progress_bar(105, 25, 120, 15, Color.RED, "HP")
	health_bar = health_data[0]
	health_label = health_data[1]

	var mana_data = _create_progress_bar(105, 50, 120, 15, Color.CORNFLOWER_BLUE, "Mana")
	mana_bar = mana_data[0]
	mana_label = mana_data[1]

	var xp_data = _create_progress_bar(105, 75, 120, 15, Color.PURPLE, "XP")
	xp_bar = xp_data[0]
	xp_label = xp_data[1]

	# --- Панель персонажа (создаём и прячем) ---
	stats_panel = _create_stats_panel()
	if stats_panel:
		stats_panel.visible = false

	# --- Начальные значения ---
	update_health(100, 100)
	update_mana(50, 50)
	update_xp(0, 100)
	update_gold(0)

# ------------------------------------------------------------
# Создание панели статов (с текстурой фона и кнопками)
# ------------------------------------------------------------
func _create_stats_panel() -> Control:
	var panel = Panel.new()
	panel.size = Vector2(300, 380)
	panel.position = Vector2(10, 120)
	var transparent_style = StyleBoxFlat.new()
	transparent_style.bg_color = Color.TRANSPARENT
	panel.add_theme_stylebox_override("panel", transparent_style)

	# --- Фон с текстурой ---
	var bg = TextureRect.new()
	bg.texture = load(panel_texture_path)
	if not bg.texture:
		print("Ошибка: не удалось загрузить текстуру фона панели: ", panel_texture_path)
	bg.size = panel.size
	bg.position = Vector2.ZERO
	bg.expand = true
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	panel.add_child(bg)
	panel.move_child(bg, 0)

	# Метки статов
	var name_label = Label.new()
	name_label.name = "StatsName"
	name_label.position = Vector2(10, 10)
	# Исправлено: берём имя из GameManager
	var player_name = GameManager.current_player_data.name if GameManager.current_player_data else "Игрок"
	name_label.text = "Имя: " + player_name
	panel.add_child(name_label)
	
	var level_label = Label.new()
	level_label.name = "StatsLevel"
	level_label.position = Vector2(10, 30)
	level_label.text = "Уровень: 1"
	panel.add_child(level_label)
	
	var hp_label = Label.new()
	hp_label.name = "StatsHP"
	hp_label.position = Vector2(10, 50)
	hp_label.text = "HP: 100/100"
	panel.add_child(hp_label)
	
	var stats_mana_label = Label.new()
	stats_mana_label.name = "StatsMana"
	stats_mana_label.position = Vector2(10, 70)
	stats_mana_label.text = "Mana: 50/50"
	panel.add_child(stats_mana_label)
	
	var stats_xp_label = Label.new()
	stats_xp_label.name = "StatsXP"
	stats_xp_label.position = Vector2(10, 90)
	stats_xp_label.text = "XP: 0/100"
	panel.add_child(stats_xp_label)
	
	var gold_label = Label.new()
	gold_label.name = "StatsGold"
	gold_label.position = Vector2(10, 110)
	gold_label.text = "Gold: 0"
	panel.add_child(gold_label)

	var sp_label = Label.new()
	sp_label.name = "StatsSkillPoints"
	sp_label.position = Vector2(10, 135)
	sp_label.text = "Очки навыков: 0"
	panel.add_child(sp_label)
	skill_points_label = sp_label

	var dmg_label = Label.new()
	dmg_label.name = "StatsDamage"
	dmg_label.position = Vector2(10, 160)
	dmg_label.text = "Урон: 0"
	panel.add_child(dmg_label)

	var weapon_label = Label.new()
	weapon_label.name = "StatsWeaponDamage"
	weapon_label.position = Vector2(10, 180)
	weapon_label.text = "Оружие: +0"
	panel.add_child(weapon_label)

	var armor_label = Label.new()
	armor_label.name = "StatsArmor"
	armor_label.position = Vector2(10, 200)
	armor_label.text = "Броня: 0"
	panel.add_child(armor_label)

	var dodge_label = Label.new()
	dodge_label.name = "StatsDodge"
	dodge_label.position = Vector2(10, 220)
	dodge_label.text = "Уклонение: 0%"
	panel.add_child(dodge_label)

	# --- Сила (с кнопкой +) ---
	var str_label = Label.new()
	str_label.name = "StatsStrength"
	str_label.position = Vector2(10, 245)
	str_label.text = "Сила: 0"
	panel.add_child(str_label)

	str_plus_button = Button.new()
	str_plus_button.text = "+"
	str_plus_button.position = Vector2(100, 240)
	str_plus_button.size = Vector2(30, 20)
	str_plus_button.pressed.connect(_on_str_plus_pressed)
	panel.add_child(str_plus_button)

	# --- Ловкость (с кнопкой +) ---
	var agi_label = Label.new()
	agi_label.name = "StatsAgility"
	agi_label.position = Vector2(10, 270)
	agi_label.text = "Ловкость: 0"
	panel.add_child(agi_label)

	agi_plus_button = Button.new()
	agi_plus_button.text = "+"
	agi_plus_button.position = Vector2(100, 265)
	agi_plus_button.size = Vector2(30, 20)
	agi_plus_button.pressed.connect(_on_agi_plus_pressed)
	panel.add_child(agi_plus_button)

	# --- Интеллект (с кнопкой +) ---
	var int_label = Label.new()
	int_label.name = "StatsIntelligence"
	int_label.position = Vector2(10, 295)
	int_label.text = "Интеллект: 0"
	panel.add_child(int_label)

	int_plus_button = Button.new()
	int_plus_button.text = "+"
	int_plus_button.position = Vector2(100, 290)
	int_plus_button.size = Vector2(30, 20)
	int_plus_button.pressed.connect(_on_int_plus_pressed)
	panel.add_child(int_plus_button)

	hud.add_child(panel)
	return panel

# ------------------------------------------------------------
# Установка текстуры аватарки (вызывается из player.gd)
# ------------------------------------------------------------
func set_avatar_texture(texture: Texture2D):
	if avatar:
		avatar.texture = texture
		avatar.expand = true
		avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT

# ------------------------------------------------------------
# Обработчики нажатия на кнопки "+"
# ------------------------------------------------------------
func _on_str_plus_pressed():
	var player = get_tree().get_first_node_in_group("player")
	if player and player.has_method("increase_strength"):
		player.increase_strength()
		_update_stats_panel()

func _on_agi_plus_pressed():
	var player = get_tree().get_first_node_in_group("player")
	if player and player.has_method("increase_agility"):
		player.increase_agility()
		_update_stats_panel()

func _on_int_plus_pressed():
	var player = get_tree().get_first_node_in_group("player")
	if player and player.has_method("increase_intelligence"):
		player.increase_intelligence()
		_update_stats_panel()

# ------------------------------------------------------------
# Переключение панели
# ------------------------------------------------------------
func _on_avatar_gui_input(event: InputEvent):
	if event is InputEventScreenTouch and event.pressed:
		_toggle_stats_panel()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_toggle_stats_panel()

func _toggle_stats_panel():
	if stats_panel:
		stats_panel.visible = not stats_panel.visible
		if stats_panel.visible:
			_update_stats_panel()

# ------------------------------------------------------------
# Обновление панели статов
# ------------------------------------------------------------
func _update_stats_panel():
	if not stats_panel:
		return
	var player = get_tree().get_first_node_in_group("player")
	if not player:
		return

	for child in stats_panel.get_children():
		if child is Label:
			match child.name:
				"StatsName":
					var pname = GameManager.current_player_data.name if GameManager.current_player_data else "Игрок"
					child.text = "Имя: " + pname
				"StatsLevel":
					child.text = "Уровень: " + str(player.level)
				"StatsHP":
					child.text = "HP: " + str(player.current_health) + "/" + str(player.max_health)
				"StatsMana":
					child.text = "Mana: " + str(player.current_mana) + "/" + str(player.max_mana)
				"StatsXP":
					child.text = "XP: " + str(player.current_xp) + "/" + str(player.xp_to_next_level)
				"StatsGold":
					child.text = "Gold: " + str(player.gold)
				"StatsDamage":
					child.text = "Урон: " + str(player.attack_damage)
				"StatsWeaponDamage":
					child.text = "Оружие: +" + str(player.weapon_damage)
				"StatsArmor":
					child.text = "Броня: " + str(player.armor)
				"StatsDodge":
					var dodge = player.get_dodge_chance() if player.has_method("get_dodge_chance") else player.agility
					child.text = "Уклонение: " + str(dodge) + "%"
				"StatsStrength":
					child.text = "Сила: " + str(player.strength)
				"StatsAgility":
					child.text = "Ловкость: " + str(player.agility)
				"StatsIntelligence":
					child.text = "Интеллект: " + str(player.intelligence)
				"StatsSkillPoints":
					child.text = "Очки навыков: " + str(player.skill_points)

	# Обновляем состояние кнопок
	var sp = player.skill_points if player else 0
	if str_plus_button:
		str_plus_button.disabled = (sp <= 0)
	if agi_plus_button:
		agi_plus_button.disabled = (sp <= 0)
	if int_plus_button:
		int_plus_button.disabled = (sp <= 0)

# ------------------------------------------------------------
# Создание полоски с меткой внутри
# ------------------------------------------------------------
func _create_progress_bar(x: float, y: float, width: float, height: float, color: Color, label_text: String) -> Array:
	var bar = ProgressBar.new()
	bar.position = Vector2(x, y)
	bar.size = Vector2(width, height)
	bar.show_percentage = false

	var style_bg = StyleBoxFlat.new()
	style_bg.bg_color = Color(0.15, 0.15, 0.15)
	style_bg.set_border_width_all(1)
	style_bg.border_color = Color.WHITE
	style_bg.border_color.a = 0.5

	var style_fill = StyleBoxFlat.new()
	style_fill.bg_color = color
	style_fill.border_color = color
	style_fill.border_width_top = 1
	style_fill.border_width_bottom = 1

	var theme = Theme.new()
	theme.set_stylebox("background", "ProgressBar", style_bg)
	theme.set_stylebox("fill", "ProgressBar", style_fill)
	bar.theme = theme

	var label = Label.new()
	label.text = label_text + ": 0 / 0"
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = Vector2.ZERO
	label.size = Vector2(width, height)
	label.anchor_left = 0
	label.anchor_right = 0
	label.anchor_top = 0
	label.anchor_bottom = 0
	bar.add_child(label)

	hud.add_child(bar)
	return [bar, label]

# ------------------------------------------------------------
# Обновление имени и уровня
# ------------------------------------------------------------
func update_player_info(player_name: String, level: int):
	if player_name_label:
		player_name_label.text = player_name
	if player_level_label:
		player_level_label.text = str(level)

func update_player_level(level: int):
	if player_level_label:
		player_level_label.text = str(level)

# ------------------------------------------------------------
# Обновление полосок
# ------------------------------------------------------------
func update_health(current: int, max_value: int):
	if health_label:
		health_label.text = "HP: " + str(current) + " / " + str(max_value)
	if health_bar:
		health_bar.max_value = max_value
		health_bar.value = current

func update_mana(current: int, max_value: int):
	if mana_label:
		mana_label.text = "Mana: " + str(current) + " / " + str(max_value)
	if mana_bar:
		mana_bar.max_value = max_value
		mana_bar.value = current

func update_xp(current: int, max_value: int):
	if xp_label:
		xp_label.text = "XP: " + str(current) + " / " + str(max_value)
	if xp_bar:
		xp_bar.max_value = max_value
		xp_bar.value = current

# ------------------------------------------------------------
# Обновление золота (передаём в инвентарь)
# ------------------------------------------------------------
func update_gold(amount: int):
	var inventory = get_tree().current_scene.find_child("InventoryUI", true, false)
	if inventory and inventory.has_method("update_gold_display"):
		inventory.update_gold_display(amount)

# ------------------------------------------------------------
# Управление видимостью HUD
# ------------------------------------------------------------
func show_hud():
	if hud:
		hud.visible = true

func hide_hud():
	if hud:
		hud.visible = false

func toggle_hud():
	if hud:
		hud.visible = not hud.visible
