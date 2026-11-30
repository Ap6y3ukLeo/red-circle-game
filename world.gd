# world.gd
extends Node3D

var entities: Array[CharacterBody3D] = []
var active_index: int = 0
var time_passed: float = 0.0
var total_animals: int = 0
var banner_timer: float = 0.0

@onready var timer_label: Label = find_child("TimerLabel", true, false) as Label
@onready var score_label: Label = find_child("ScoreLabel", true, false) as Label
@onready var role_label: Label = find_child("RoleLabel", true, false) as Label
@onready var hint_label: Label = find_child("HintLabel", true, false) as Label
@onready var banner_panel: Control = find_child("BannerPanel", true, false) as Control
@onready var banner_label: Label = find_child("BannerLabel", true, false) as Label
@onready var task_panel: Control = find_child("TaskPanel", true, false) as Control
@onready var task1_label: Label = find_child("Task1Label", true, false) as Label
@onready var task2_label: Label = find_child("Task2Label", true, false) as Label
@onready var bonus_label: Label = find_child("BonusLabel", true, false) as Label
@onready var stress_label: Label = find_child("StressLabel", true, false) as Label
@onready var stress_bar: ProgressBar = find_child("StressBar", true, false) as ProgressBar
@onready var safety_floor: Area3D = get_node_or_null("SafetyFloor") as Area3D


func _ready() -> void:
	add_to_group("world")

	if safety_floor:
		safety_floor.body_entered.connect(_on_safety_floor_entered)

	var player = get_node_or_null("Player")
	if player and player is CharacterBody3D:
		entities.append(player)

	var animal_nodes: Array[CharacterBody3D] = []
	for ch in get_children():
		if ch is CharacterBody3D and ch != player and ch.is_in_group("animal"):
			animal_nodes.append(ch)

	for anim_ent in animal_nodes:
		entities.append(anim_ent)

	total_animals = animal_nodes.size()
	update_score_ui()

	if entities.size() > 0:
		activate_entity(0)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB and entities.size() > 1:
			active_index = (active_index + 1) % entities.size()
			activate_entity(active_index)
		elif event.physical_keycode == KEY_R or event.keycode == KEY_R:
			get_tree().reload_current_scene()


func _friendly_role_name(ent: Node) -> String:
	var n = ent.name
	if n == "Player":
		return "Пастух"
	elif n.begins_with("Cow"):
		return "Корова (%s)" % n
	elif n.begins_with("Sheep"):
		return "Овечка (%s)" % n
	elif n.begins_with("Pig"):
		return "Свинка (%s)" % n
	elif n.begins_with("Chicken"):
		return "Петух (%s)" % n
	return n


func activate_entity(index: int) -> void:
	for i in range(entities.size()):
		var ent = entities[i]
		if is_instance_valid(ent) and ent.has_method("set_player_control"):
			ent.set_player_control(i == index)

	var active_ent = entities[index]
	var friendly = _friendly_role_name(active_ent)
	print(">>> ВЫ ВСЕЛИЛИСЬ В: ", friendly, " (Нажмите 1 для смены 1/3 лица, E для предметов)")
	_refresh_role_hud()


func _format_task_line(t: Dictionary) -> String:
	var done := bool(t.get("completed", false))
	var mark := "[✓] " if done else "[  ] "
	var unit := String(t.get("unit", ""))
	if unit == "сек":
		return "%s%s (%.1f / %.0f сек)" % [mark, String(t["title"]), float(t["progress"]), float(t["goal"])]
	return "%s%s (%d / %d %s)" % [mark, String(t["title"]), int(round(float(t["progress"]))), int(round(float(t["goal"]))), unit]


func _refresh_role_hud() -> void:
	if entities.is_empty() or active_index >= entities.size():
		return
	var active_ent = entities[active_index]
	if not is_instance_valid(active_ent):
		return

	var friendly = _friendly_role_name(active_ent)
	var item_suffix := ""
	var h_item = active_ent.get("held_item")
	if h_item != null and is_instance_valid(h_item):
		var iname := str(h_item.get("item_name"))
		var tags: Array[String] = []
		if h_item.get("is_heavy") == true:
			tags.append("ТЯЖЁЛЫЙ -40%" if active_ent.name == "Player" else "ТЯЖЁЛЫЙ")
		if h_item.get("is_suspicious") == true:
			tags.append("ПОДОЗРИТЕЛЬНЫЙ")
		var tag_str := (" [" + ", ".join(tags) + "]") if not tags.is_empty() else ""
		item_suffix = ("  |  В руках: " if active_ent.name == "Player" else "  |  В зубах: ") + iname + tag_str

	if role_label:
		role_label.text = "Персонаж: %s  [%d / %d]%s" % [friendly, active_index + 1, entities.size(), item_suffix]

	if hint_label:
		if active_ent.name == "Player":
			hint_label.text = "[Tab] Сменить  |  [1] Вид 1/3  |  [E] Взять/Бросить предмет  |  [ЛКМ] Схватить зверя  |  [ПКМ у клетки] Запереть"
		else:
			hint_label.text = "[Tab] Сменить  |  [1] Вид 1/3  |  [E] Взять/Бросить в зубы  |  [ПКМ] Маскировка  |  [ЛКМ] Кнопка спасения"

	var tracker = active_ent.get("task_tracker")
	if task_panel:
		if tracker != null and active_ent.name != "Player":
			task_panel.visible = true
			var t_list: Array = tracker.tasks
			if task1_label and t_list.size() > 0:
				task1_label.text = _format_task_line(t_list[0])
			if task2_label and t_list.size() > 1:
				task2_label.text = _format_task_line(t_list[1])

			var bonuses: Array[String] = []
			if active_ent.get("is_muddy") == true:
				bonuses.append("Скользкая грязь (анти-захват ×1)")
			if active_ent.get("can_ram_fence") == true:
				bonuses.append("Таран забора на [Shift]")
			if active_ent.get("is_shorn") == true:
				bonuses.append("Шерсть сброшена (приманка)")
			if bonus_label:
				bonus_label.text = ("Бонус: " + ", ".join(bonuses)) if not bonuses.is_empty() else "Выполняйте задания для бонусов и снятия стресса!"

			var pct: float = tracker.get_stress_percent()
			var rem: float = maxf(0.0, 45.0 - float(tracker.stress_timer))
			if stress_bar:
				stress_bar.value = pct
				stress_bar.modulate = Color(1.0, 0.25, 0.2, 1.0) if pct >= 70.0 else (Color(0.98, 0.80, 0.30, 1.0) if pct >= 40.0 else Color(0.45, 0.88, 0.48, 1.0))
			if stress_label:
				if tracker.is_panic_revealed():
					stress_label.text = "ПАНИКА! КРАСНЫЙ МАРКЕР ВЫДАЧИ СЕБЯ!"
				else:
					stress_label.text = "Стресс: %d%% (до срыва %.0f сек)" % [int(round(pct)), rem]
		else:
			task_panel.visible = false


func update_score_ui() -> int:
	var locked_count := 0
	var cage = get_tree().get_first_node_in_group("cage")
	if cage and "prisoners" in cage:
		locked_count = cage.prisoners.size()

	if score_label:
		score_label.text = "В клетке: %d / %d" % [locked_count, total_animals]
	return locked_count


func show_banner(msg: String, duration: float = 3.0) -> void:
	if banner_panel and banner_label:
		banner_label.text = msg
		banner_panel.visible = true
		banner_timer = duration


func check_shepherd_victory() -> void:
	var locked_count = update_score_ui()
	if total_animals > 0 and locked_count >= total_animals:
		show_banner("ПОБЕДА ПАСТУХА! Все %d животных в клетке! ([R] — Заново)" % total_animals, 999.0)
	else:
		show_banner("Животное заперто! В клетке: %d / %d" % [locked_count, total_animals], 2.5)


func _on_safety_floor_entered(body: Node3D) -> void:
	if body is CharacterBody3D:
		body.velocity = Vector3.ZERO
		body.global_position = Vector3(-8.0, 1.8, -4.0)
	elif body is RigidBody3D and body.is_in_group("interactable"):
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.global_position = Vector3(-11.0, 1.5, -2.0)


func _process(delta: float) -> void:
	time_passed += delta
	if timer_label:
		var mins = int(time_passed) / 60
		var secs = int(time_passed) % 60
		timer_label.text = "%02d:%02d" % [mins, secs]

	update_score_ui()
	_refresh_role_hud()

	if banner_timer > 0.0 and banner_timer < 900.0:
		banner_timer -= delta
		if banner_timer <= 0.0 and banner_panel:
			banner_panel.visible = false
