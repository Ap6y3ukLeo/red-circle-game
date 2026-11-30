# animal_task_tracker.gd
extends Node

const MAX_STRESS_SECONDS: float = 45.0
const PANIC_REVEAL_DURATION: float = 2.0

var species: String = "pig"
var owner_animal: CharacterBody3D = null

# Каждое задание: {"id": String, "title": String, "progress": float, "goal": float, "completed": bool, "unit": String}
var tasks: Array[Dictionary] = []

var stress_timer: float = 0.0
var panic_timer: float = 0.0
var speed_boost_timer: float = 0.0

var _nest_sit_timer: float = 0.0
var _bush_rub_timer: float = 0.0
var _clover_eat_timer: float = 0.0
var _milker_hit_timer: float = 0.0
var _vent_cd: float = 0.0

var _red_marker_root: Node3D = null
var _red_overlay_mat: StandardMaterial3D = null
var _audio_player: AudioStreamPlayer3D = null


func setup(animal: CharacterBody3D, animal_species: String) -> void:
	owner_animal = animal
	species = animal_species
	_assign_two_species_tasks()
	_create_red_reveal_marker()
	_create_panic_audio()


func _assign_two_species_tasks() -> void:
	tasks.clear()
	var pool: Array[Dictionary] = []
	match species:
		"pig":
			pool = [
				{"id": "mud_wallow", "title": "Поваляться в грязи", "progress": 0.0, "goal": 10.0, "completed": false, "unit": "сек"},
				{"id": "pig_forage", "title": "Порыться пятачком (ПКМ)", "progress": 0.0, "goal": 4.0, "completed": false, "unit": "сек"}
			]
		"cow":
			pool = [
				{"id": "eat_clover", "title": "Съесть 4 куста клевера", "progress": 0.0, "goal": 4.0, "completed": false, "unit": "шт"},
				{"id": "break_milker", "title": "Сломать доильный аппарат", "progress": 0.0, "goal": 1.0, "completed": false, "unit": "шт"}
			]
		"chicken":
			pool = [
				{"id": "lay_egg", "title": "Снести яйцо в гнезде", "progress": 0.0, "goal": 1.0, "completed": false, "unit": "шт"},
				{"id": "vent_passage", "title": "Пролезть через вентиляцию", "progress": 0.0, "goal": 1.0, "completed": false, "unit": "шт"}
			]
		"sheep":
			pool = [
				{"id": "rub_bush", "title": "Потереться о кусты", "progress": 0.0, "goal": 1.0, "completed": false, "unit": "шт"},
				{"id": "sheep_clover", "title": "Пощипать 2 куста клевера", "progress": 0.0, "goal": 2.0, "completed": false, "unit": "шт"}
			]

	pool.shuffle()
	for t in pool:
		tasks.append(t)


func _create_red_reveal_marker() -> void:
	if not owner_animal:
		return
	_red_marker_root = Node3D.new()
	_red_marker_root.name = "RedStressMarker"
	_red_marker_root.visible = false
	owner_animal.add_child(_red_marker_root)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.12, 0.12, 1.0)

	# Яркий красный восклицательный знак над головой животного!
	var bar_mesh := CylinderMesh.new()
	bar_mesh.top_radius = 0.11
	bar_mesh.bottom_radius = 0.07
	bar_mesh.height = 0.62
	bar_mesh.material = mat
	var bar := MeshInstance3D.new()
	bar.mesh = bar_mesh
	bar.position = Vector3(0.0, 2.05, 0.0)
	_red_marker_root.add_child(bar)

	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.10
	dot_mesh.height = 0.20
	dot_mesh.material = mat
	var dot := MeshInstance3D.new()
	dot.mesh = dot_mesh
	dot.position = Vector3(0.0, 1.55, 0.0)
	_red_marker_root.add_child(dot)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.1, 0.1, 1.0)
	light.light_energy = 4.0
	light.omni_range = 5.5
	light.position = Vector3(0.0, 1.6, 0.0)
	_red_marker_root.add_child(light)

	_red_overlay_mat = StandardMaterial3D.new()
	_red_overlay_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_red_overlay_mat.albedo_color = Color(1.0, 0.1, 0.1, 0.52)
	_red_overlay_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


func _create_panic_audio() -> void:
	if not owner_animal:
		return
	_audio_player = AudioStreamPlayer3D.new()
	_audio_player.name = "PanicCryAudio"
	_audio_player.max_distance = 35.0
	_audio_player.unit_size = 8.0

	# Генерируем процедурный голосовой сигнал животного (16-bit PCM WAV в памяти, без внешних файлов!)
	var sample_rate := 22050
	var dur_sec := 0.55
	var count := int(sample_rate * dur_sec)
	var data := PackedByteArray()
	data.resize(count * 2)

	var base_freq := 220.0
	match species:
		"cow": base_freq = 145.0
		"sheep": base_freq = 310.0
		"pig": base_freq = 260.0
		"chicken": base_freq = 540.0

	for i in range(count):
		var t := float(i) / float(sample_rate)
		var env := sin(PI * (t / dur_sec))
		var vibrato := sin(TAU * 11.0 * t) * 18.0
		var sig := (sin(TAU * (base_freq + vibrato) * t) * 0.65 + sin(TAU * (base_freq * 2.0) * t) * 0.35) * env
		var pcm := int(clampf(sig, -1.0, 1.0) * 24000.0)
		data.encode_s16(i * 2, pcm)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = data
	_audio_player.stream = wav
	owner_animal.add_child(_audio_player)


func get_stress_percent() -> float:
	return clampf((stress_timer / MAX_STRESS_SECONDS) * 100.0, 0.0, 100.0)


func is_panic_revealed() -> bool:
	return panic_timer > 0.0


func get_speed_multiplier() -> float:
	return 1.28 if speed_boost_timer > 0.0 else 1.0


func _add_task_progress(task_id: String, amount: float) -> bool:
	stress_timer = maxf(0.0, stress_timer - amount * 8.0)
	for t in tasks:
		if t["id"] == task_id and not t["completed"]:
			t["progress"] = minf(t["goal"], float(t["progress"]) + amount)
			if float(t["progress"]) >= float(t["goal"]) - 0.001:
				t["progress"] = t["goal"]
				t["completed"] = true
				stress_timer = 0.0
				return true
	return false


func _notify_world(msg: String) -> void:
	print(">>> [ЗАДАНИЕ ЖИВОТНОГО] ", msg)
	var world = get_tree().get_first_node_in_group("world")
	if world and world.has_method("show_banner"):
		world.show_banner(msg, 3.0)


func trigger_stress_panic() -> void:
	stress_timer = 0.0
	panic_timer = PANIC_REVEAL_DURATION
	if _red_marker_root:
		_red_marker_root.visible = true
	_set_mesh_red_highlight(true)

	if _audio_player:
		_audio_player.play()

	if owner_animal:
		if owner_animal.is_on_floor() and "jump_velocity" in owner_animal:
			owner_animal.velocity.y = float(owner_animal.get("jump_velocity")) * 0.78
		if owner_animal.has_method("_play_anim"):
			owner_animal.call("_play_anim", "Grabbed_Struggle", 0.1)

	_notify_world("СТРЕСС 100%! " + owner_animal.name + " выдал себя звуком и красным маркером!")


func _set_mesh_red_highlight(active: bool) -> void:
	if not owner_animal or not owner_animal.has_node("Visuals"):
		return
	var stack: Array[Node] = [owner_animal.get_node("Visuals")]
	while not stack.is_empty():
		var cur = stack.pop_back()
		if cur is MeshInstance3D:
			if active:
				cur.material_overlay = _red_overlay_mat
			elif cur.material_overlay == _red_overlay_mat:
				cur.material_overlay = null
		for ch in cur.get_children():
			stack.append(ch)


func tick_tasks_and_stress(delta: float) -> void:
	if not owner_animal or not is_instance_valid(owner_animal):
		return

	if speed_boost_timer > 0.0:
		speed_boost_timer -= delta
	if _vent_cd > 0.0:
		_vent_cd -= delta

	if panic_timer > 0.0:
		panic_timer -= delta
		if _red_marker_root:
			_red_marker_root.rotation.y += delta * 5.0
		if panic_timer <= 0.0:
			if _red_marker_root:
				_red_marker_root.visible = false
			_set_mesh_red_highlight(false)
			if owner_animal.has_method("_restore_species_overlay"):
				owner_animal.call("_restore_species_overlay")

	var is_plr: bool = (owner_animal.get("is_player") == true)
	if not is_plr:
		return

	if owner_animal.get("is_grabbed") == true or owner_animal.get("is_imprisoned") == true:
		return

	var doing_task := false

	# Проверяем все зоны animal_task вокруг животного
	for node in get_tree().get_nodes_in_group("animal_task"):
		if not (node is Area3D) or not node.has_method("can_species_use"):
			continue
		if not node.can_species_use(species):
			continue
		var overlaps: bool = node.overlaps_body(owner_animal)
		if not overlaps:
			continue

		var ztype: int = int(node.get("zone_type"))
		# 0 = MUD_PUDDLE (Pig: 10s wallow -> random item + is_muddy)
		if ztype == 0 and species == "pig":
			doing_task = true
			node.play_active_feedback(delta)
			var just_done := _add_task_progress("mud_wallow", delta)
			if just_done:
				var loot = node.spawn_mud_loot()
				if owner_animal.has_method("set_muddy_state"):
					owner_animal.call("set_muddy_state", true)
				var loot_name := str(loot.get("item_name")) if (loot != null and loot.get("item_name") != null) else "предмет"
				_notify_world("Свинка вывалялась в грязи! Выкопан: " + loot_name + " + Скользкая броня от захвата!")
			elif owner_animal.get("is_muddy") != true:
				# Позволяем повторно намазаться грязью после траты щита (за 4 сек)
				_nest_sit_timer += delta
				if _nest_sit_timer >= 4.0:
					_nest_sit_timer = 0.0
					stress_timer = 0.0
					if owner_animal.has_method("set_muddy_state"):
						owner_animal.call("set_muddy_state", true)
					_notify_world("Свинка снова покрылась скользкой грязью!")

		# 1 = CLOVER_PATCH (Cow: eat 4 -> can_ram_fence | Sheep: eat 2 -> boost)
		elif ztype == 1 and (species == "cow" or species == "sheep") and node.is_available():
			doing_task = true
			node.play_active_feedback(delta)
			_clover_eat_timer += delta
			if _clover_eat_timer >= 0.85:
				_clover_eat_timer = 0.0
				if node.consume_clover():
					stress_timer = 0.0
					if species == "cow":
						if _add_task_progress("eat_clover", 1.0):
							owner_animal.set("can_ram_fence", true)
							_notify_world("Корова съела 4 клевера! Открыт ТАРАН ЗАБОРА на [Shift]!")
					elif species == "sheep":
						if _add_task_progress("sheep_clover", 1.0):
							speed_boost_timer = 5.0
							_notify_world("Овечка наелась клевера! Ускорение на 5 сек!")

		# 2 = MILKING_MACHINE (Cow: break milker -> MilkSpill 2.5s slip!)
		elif ztype == 2 and species == "cow" and node.is_available():
			doing_task = true
			node.play_active_feedback(delta)
			_milker_hit_timer += delta
			if _milker_hit_timer >= 0.85:
				_milker_hit_timer = 0.0
				node.break_milking_machine()
				stress_timer = 0.0
				_add_task_progress("break_milker", 1.0)
				_notify_world("Доильный аппарат опрокинут! Разлита скользкая лужа молока для Пастуха!")

		# 3 = CHICKEN_NEST (Chicken: lay EGG!)
		elif ztype == 3 and species == "chicken" and node.is_available():
			doing_task = true
			node.play_active_feedback(delta)
			_nest_sit_timer += delta
			if _nest_sit_timer >= 1.4:
				_nest_sit_timer = 0.0
				node.lay_egg_in_nest()
				stress_timer = 0.0
				_add_task_progress("lay_egg", 1.0)
				_notify_world("Курица снесла ЯЙЦО! Подберите на [E] и бросьте в Пастуха!")

		# 4 = VENT_PASSAGE (Chicken: crawl through small vent hole!)
		elif ztype == 4 and species == "chicken" and _vent_cd <= 0.0:
			doing_task = true
			_vent_cd = 3.0
			node.trigger_vent_rattle()
			stress_timer = 0.0
			speed_boost_timer = 4.0
			_add_task_progress("vent_passage", 1.0)
			_notify_world("Курица проскочила сквозь вентиляцию! Ускорение бега!")

		# 5 = RUBBING_BUSH (Sheep: shed wool -> swap model + WoolDecoy smokescreen!)
		elif ztype == 5 and species == "sheep" and node.is_available():
			doing_task = true
			node.play_active_feedback(delta)
			_bush_rub_timer += delta
			if _bush_rub_timer >= 1.4:
				_bush_rub_timer = 0.0
				node.trigger_bush_wool_drop(owner_animal.global_position)
				stress_timer = 0.0
				if owner_animal.has_method("shed_wool_coat"):
					owner_animal.call("shed_wool_coat")
				_add_task_progress("rub_bush", 1.0)
				_notify_world("Овечка сбросила шубу! Оставлена шерстяная приманка и пуховая завеса!")

	# Второе природное задание Свинки: порыться пятачком на ПКМ
	if species == "pig" and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		doing_task = true
		if _add_task_progress("pig_forage", delta):
			speed_boost_timer = 5.0
			_notify_world("Свинка порылась пятачком! Стресс снят + бодрый рывок!")

	if not doing_task and panic_timer <= 0.0:
		stress_timer += delta
		if stress_timer >= MAX_STRESS_SECONDS:
			trigger_stress_panic()
