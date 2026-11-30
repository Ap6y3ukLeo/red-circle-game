# player.gd
extends CharacterBody3D

const SPEED = 5.0
const JUMP_VELOCITY = 6.0
const SENSITIVITY = 0.002

@onready var head: Node3D = $Head
@onready var first_person_cam: Camera3D = $Head/FirstPersonCamera
@onready var camera_pos: Marker3D = $Visuals/Idle/Skeleton3D/BoneAttachment3D/CameraPos if has_node("Visuals/Idle/Skeleton3D/BoneAttachment3D/CameraPos") else null
@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var third_person_cam: Camera3D = $SpringArm3D/Camera3D
@onready var visuals: Node3D = $Visuals
@onready var anim_player: AnimationPlayer = $Visuals/Idle/AnimationPlayer
@onready var push_area: Area3D = $PushArea
@onready var skeleton: Skeleton3D = $Visuals/Idle/Skeleton3D
@onready var grab_point: Marker3D = $GrabPoint
@onready var hand_point: Marker3D = $HandPoint if has_node("HandPoint") else null

var is_player_controlled: bool = true
var grabbed_animal: Node3D = null
var held_item: Node3D = null

var mouse_v_rotation: float = 0.0
var is_dancing: bool = false
var is_first_person: bool = false
var crosshair_canvas: CanvasLayer = null

# Новые состояния взаимодействий с бонусами животных:
var slip_timer: float = 0.0
var slip_immunity_timer: float = 0.0
var egg_blind_timer: float = 0.0
var egg_splat_canvas: CanvasLayer = null
var egg_splat_root: Control = null


func _ready() -> void:
	if hand_point == null:
		hand_point = Marker3D.new()
		hand_point.name = "HandPoint"
		hand_point.position = Vector3(0.28, 0.45, -0.55)
		add_child(hand_point)

	var lib = AnimationLibrary.new()
	lib.add_animation("idle", load("res://idle.res"))
	lib.add_animation("run", load("res://run.res"))
	lib.add_animation("jump", load("res://jump.res"))
	lib.add_animation("fall", load("res://fall.res"))
	lib.add_animation("push", load("res://push.res"))
	lib.add_animation("dance", load("res://dance.res"))

	lib.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
	lib.get_animation("run").loop_mode = Animation.LOOP_LINEAR
	lib.get_animation("fall").loop_mode = Animation.LOOP_LINEAR
	lib.get_animation("dance").loop_mode = Animation.LOOP_LINEAR

	if anim_player.has_animation_library("base"):
		anim_player.remove_animation_library("base")
	anim_player.add_animation_library("base", lib)

	create_crosshair()
	_create_egg_splat_overlay()
	update_camera_mode()
	_update_hand_point_transform()


func create_crosshair() -> void:
	crosshair_canvas = CanvasLayer.new()
	add_child(crosshair_canvas)
	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair_canvas.add_child(center)
	var dot = ColorRect.new()
	dot.custom_minimum_size = Vector2(8, 8)
	dot.color = Color(1.0, 0.1, 0.1, 1.0)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(dot)


func _create_egg_splat_overlay() -> void:
	egg_splat_canvas = CanvasLayer.new()
	egg_splat_canvas.layer = 18
	egg_splat_canvas.visible = false
	add_child(egg_splat_canvas)

	egg_splat_root = Control.new()
	egg_splat_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	egg_splat_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	egg_splat_canvas.add_child(egg_splat_root)

	# Полупрозрачный густой яично-жёлтый слой на весь экран + крупные кляксы желтка в центре!
	var wash := ColorRect.new()
	wash.set_anchors_preset(Control.PRESET_FULL_RECT)
	wash.color = Color(0.98, 0.84, 0.18, 0.86)
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	egg_splat_root.add_child(wash)

	var yolk_center := Panel.new()
	yolk_center.set_anchors_preset(Control.PRESET_CENTER)
	yolk_center.offset_left = -320.0
	yolk_center.offset_top = -240.0
	yolk_center.offset_right = 320.0
	yolk_center.offset_bottom = 240.0
	yolk_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.99, 0.66, 0.04, 0.96)
	sb.corner_radius_top_left = 220
	sb.corner_radius_top_right = 190
	sb.corner_radius_bottom_left = 200
	sb.corner_radius_bottom_right = 230
	yolk_center.add_theme_stylebox_override("panel", sb)
	egg_splat_root.add_child(yolk_center)

	var lbl := Label.new()
	lbl.set_anchors_preset(Control.PRESET_CENTER)
	lbl.offset_left = -220.0
	lbl.offset_top = -20.0
	lbl.offset_right = 220.0
	lbl.offset_bottom = 20.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 28)
	lbl.add_theme_color_override("font_color", Color(0.38, 0.18, 0.02, 1.0))
	lbl.text = "ЭКРАН ЗАЛЕПЛЕН ЯЙЦОМ!"
	egg_splat_root.add_child(lbl)


func slip_and_fall(duration: float = 2.5) -> bool:
	if slip_timer > 0.0 or slip_immunity_timer > 0.0:
		return false

	slip_timer = duration
	slip_immunity_timer = duration + 1.5
	is_dancing = false

	# Если в руках был зверь — он вырывается!
	if grabbed_animal != null and is_instance_valid(grabbed_animal):
		if grabbed_animal.has_method("set_grabbed"):
			grabbed_animal.set_grabbed(false)
		if "velocity" in grabbed_animal:
			grabbed_animal.velocity = Vector3(randf_range(-2.5, 2.5), 4.2, randf_range(-2.5, 2.5))
		grabbed_animal = null

	# Если в руках был предмет — выскальзывает
	if held_item != null and is_instance_valid(held_item):
		held_item.drop(Vector3(randf_range(-1.8, 1.8), 3.0, randf_range(-1.8, 1.8)))
		held_item = null

	velocity.y = 3.2
	if anim_player and anim_player.has_animation("base/fall"):
		anim_player.play("base/fall", 0.1)
	visuals.rotation.x = deg_to_rad(-76.0)

	print(">>> [СКОЛЬЗКО!] Пастух поскользнулся на луже молока и упал на ", duration, " сек!")
	var world = get_tree().get_first_node_in_group("world")
	if world and world.has_method("show_banner"):
		world.show_banner("Пастух поскользнулся на молоке! (2.5 сек)", 2.5)
	return true


func splat_egg_blind(duration: float = 3.0) -> void:
	egg_blind_timer = maxf(egg_blind_timer, duration)
	if egg_splat_canvas and egg_splat_root:
		egg_splat_root.modulate.a = 1.0
		egg_splat_canvas.visible = is_player_controlled
	var world = get_tree().get_first_node_in_group("world")
	if world and world.has_method("show_banner"):
		world.show_banner("Яйцо попало в Пастуха! Ослепление на 3 сек!", 2.6)


func is_carrying_heavy_item() -> bool:
	return held_item != null and is_instance_valid(held_item) and (held_item.get("is_heavy") == true)


func set_player_control(active: bool) -> void:
	is_player_controlled = active
	if crosshair_canvas:
		crosshair_canvas.visible = active
	if egg_splat_canvas:
		egg_splat_canvas.visible = active and (egg_blind_timer > 0.0)
	if active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		update_camera_mode()
	else:
		velocity = Vector3.ZERO
		set_head_visible(true)
		if anim_player and anim_player.has_animation("base/idle") and slip_timer <= 0.0:
			anim_player.play("base/idle", 0.2)


func update_camera_mode() -> void:
	if not is_player_controlled:
		return
	if is_first_person:
		first_person_cam.make_current()
		set_head_visible(false)
		if camera_pos:
			head.global_position = camera_pos.global_position
	else:
		third_person_cam.make_current()
		set_head_visible(true)
		head.position = Vector3(0.0, 1.5, 0.0)
	_update_hand_point_transform()


func set_head_visible(vis: bool) -> void:
	if not skeleton:
		return
	for i in skeleton.get_bone_count():
		var b_name = skeleton.get_bone_name(i).to_lower()
		if "head" in b_name:
			skeleton.set_bone_pose_scale(i, Vector3.ONE if vis else Vector3(0.001, 0.001, 0.001))


func _is_interact_pressed(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		return event.physical_keycode == KEY_E or event.keycode == KEY_E
	return false


func _find_interactable_from_camera(active_cam: Camera3D) -> Node3D:
	if not active_cam:
		return null

	var space_state = get_world_3d().direct_space_state
	var screen_center = get_viewport().get_visible_rect().size / 2.0
	var from = active_cam.project_ray_origin(screen_center)
	var ray_dir = active_cam.project_ray_normal(screen_center).normalized()
	var ray_len = 4.2 if is_first_person else 9.5

	var query = PhysicsRayQueryParameters3D.create(from, from + ray_dir * ray_len)
	query.exclude = [self.get_rid()]
	var result = space_state.intersect_ray(query)
	if result:
		var candidate: Node = result.collider
		while candidate != null:
			if candidate.is_in_group("interactable") and candidate.has_method("pick_up") and (candidate.get("is_held") != true):
				if global_position.distance_to((candidate as Node3D).global_position) <= 4.6:
					return candidate as Node3D
			candidate = candidate.get_parent()

	var best_item: Node3D = null
	var best_score: float = 999.0
	for node in get_tree().get_nodes_in_group("interactable"):
		if node is Node3D and node.has_method("pick_up") and (node.get("is_held") != true):
			var dist_char = global_position.distance_to(node.global_position)
			if dist_char > 4.2:
				continue
			var to_item = node.global_position - from
			var along = to_item.dot(ray_dir)
			if along < 0.1 or along > ray_len:
				continue
			var perp = (to_item - ray_dir * along).length()
			if perp < 0.50 and perp < best_score:
				best_score = perp
				best_item = node
	return best_item


func toggle_item_pickup() -> void:
	if slip_timer > 0.0:
		return
	var active_cam: Camera3D = first_person_cam if is_first_person else third_person_cam
	if held_item != null and is_instance_valid(held_item):
		var throw_dir: Vector3 = (-active_cam.global_transform.basis.z + Vector3(0.0, 0.22, 0.0)).normalized() if active_cam else visuals.global_transform.basis.z.normalized()
		var throw_speed := 5.2 if is_carrying_heavy_item() else 11.2
		var dropped_name := String(held_item.get("item_name"))
		held_item.drop(throw_dir * throw_speed + velocity * 0.35)
		print(">>> [ПАСТУХ] Брошен предмет: ", dropped_name)
		held_item = null
		anim_player.play("base/push", 0.1)
		return

	if grabbed_animal != null:
		print(">>> Сначала отпустите или заприте животное, чтобы взять предмет!")
		return

	_update_hand_point_transform()
	var target_item = _find_interactable_from_camera(active_cam)
	if target_item and hand_point:
		if target_item.pick_up(hand_point):
			held_item = target_item
			anim_player.play("base/push", 0.1)
			print(">>> [ПАСТУХ] Подобран предмет: ", held_item.get("item_name"), " | Тяжёлый: ", held_item.get("is_heavy"))


func _input(event: InputEvent) -> void:
	if not is_player_controlled:
		return

	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if event.is_action_pressed("switch_camera"):
		is_first_person = !is_first_person
		update_camera_mode()

	if slip_timer > 0.0:
		return

	if _is_interact_pressed(event):
		toggle_item_pickup()
		return

	var active_cam: Camera3D = first_person_cam if is_first_person else third_person_cam

	# ПКМ — Запереть зверя в клетку
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if grabbed_animal != null:
			var target_cage: Node3D = null
			for cage in get_tree().get_nodes_in_group("cage"):
				if global_position.distance_to(cage.global_position) < 5.5:
					target_cage = cage
					break
			if target_cage and target_cage.has_method("lock_animal"):
				anim_player.play("base/push", 0.1)
				target_cage.lock_animal(grabbed_animal)
				grabbed_animal = null
				return

	# ЛКМ — Хватание лучом из прицела / Бросок животного
	if event.is_action_pressed("push"):
		is_dancing = false

		if grabbed_animal == null:
			if is_carrying_heavy_item():
				print(">>> [ПАСТУХ] Руки заняты тяжёлым мешком! Бросьте его на [E], чтобы хватать животных.")
				var world = get_tree().get_first_node_in_group("world")
				if world and world.has_method("show_banner"):
					world.show_banner("Тяжёлый мешок в руках! Нажмите [E], чтобы бросить его и хватать животных", 2.2)
				return

			anim_player.play("base/push", 0.1)

			if active_cam:
				var space_state = get_world_3d().direct_space_state
				var screen_center = get_viewport().get_visible_rect().size / 2.0
				var from = active_cam.project_ray_origin(screen_center)
				var ray_len = 4.8 if is_first_person else 9.5
				var to = from + active_cam.project_ray_normal(screen_center) * ray_len
				var query = PhysicsRayQueryParameters3D.create(from, to)
				query.exclude = [self.get_rid()]

				var result = space_state.intersect_ray(query)
				if result:
					var col = result.collider
					var target_animal: Node3D = null
					if col != self:
						if col.has_method("set_grabbed") or col.is_in_group("animal"):
							target_animal = col
						elif col.get_parent() and (col.get_parent().has_method("set_grabbed") or col.get_parent().is_in_group("animal")):
							target_animal = col.get_parent()

					if target_animal and global_position.distance_to(target_animal.global_position) <= 5.2:
						# Если свинка извалялась в грязи (is_muddy == true), она 1 раз выскальзывает из рук!
						if target_animal.has_method("consume_muddy_escape") and target_animal.consume_muddy_escape(self):
							grabbed_animal = null
							return

						grabbed_animal = target_animal
						print(">>> СХВАЧЕН: ", grabbed_animal.name)
						if grabbed_animal.has_method("set_grabbed"):
							grabbed_animal.set_grabbed(true)
		else:
			anim_player.play("base/push", 0.1)
			var throw_dir: Vector3 = (-active_cam.global_transform.basis.z + Vector3(0.0, 0.45, 0.0)).normalized()

			grabbed_animal.global_position += throw_dir * 1.5
			if grabbed_animal.has_method("set_grabbed"):
				grabbed_animal.set_grabbed(false)
			if "velocity" in grabbed_animal:
				grabbed_animal.velocity = throw_dir * 14.0

			print(">>> БРОШЕН: ", grabbed_animal.name)
			grabbed_animal = null

	if event.is_action_pressed("dance"):
		is_dancing = !is_dancing

	if event is InputEventMouseMotion:
		if is_first_person:
			rotate_y(-event.relative.x * SENSITIVITY)
			mouse_v_rotation = clamp(mouse_v_rotation - event.relative.y * SENSITIVITY, deg_to_rad(-80), deg_to_rad(80))
			head.rotation.x = mouse_v_rotation
		else:
			spring_arm.rotate_y(-event.relative.x * SENSITIVITY)
			var changev = -event.relative.y * SENSITIVITY
			if mouse_v_rotation + changev > deg_to_rad(-60) and mouse_v_rotation + changev < deg_to_rad(60):
				mouse_v_rotation += changev
				spring_arm.rotation.x = mouse_v_rotation


func _update_hand_point_transform() -> void:
	if not hand_point:
		return
	var root_scale := global_transform.basis.get_scale()
	if is_player_controlled and is_first_person and first_person_cam:
		var cam_xf := first_person_cam.global_transform
		var hp_pos := cam_xf.origin + cam_xf.basis * Vector3(0.32, -0.24, -0.66)
		hand_point.global_transform = Transform3D(cam_xf.basis.orthonormalized().scaled(root_scale), hp_pos)
	else:
		var fwd := visuals.global_transform.basis.z.normalized()
		if fwd.length_squared() < 0.01:
			fwd = -global_transform.basis.z.normalized()
		var right_dir := fwd.cross(Vector3.UP).normalized()
		var hp_basis := Basis.looking_at(fwd, Vector3.UP).scaled(root_scale)
		var hp_pos := global_position + Vector3(0.0, 0.35, 0.0) + fwd * 0.72 + right_dir * 0.34
		hand_point.global_transform = Transform3D(hp_basis, hp_pos)


func get_current_move_speed() -> float:
	return SPEED * (0.6 if is_carrying_heavy_item() else 1.0)


func _physics_process(delta: float) -> void:
	if slip_immunity_timer > 0.0:
		slip_immunity_timer -= delta

	if egg_blind_timer > 0.0:
		egg_blind_timer -= delta
		if egg_splat_canvas and egg_splat_root:
			egg_splat_canvas.visible = is_player_controlled
			if egg_blind_timer < 0.55:
				egg_splat_root.modulate.a = clampf(egg_blind_timer / 0.55, 0.0, 1.0)
		if egg_blind_timer <= 0.0 and egg_splat_canvas:
			egg_splat_canvas.visible = false

	if not is_on_floor():
		velocity.y -= 15.0 * delta

	if is_first_person and camera_pos:
		head.global_position = camera_pos.global_position

	_update_hand_point_transform()

	# Если Пастух поскользнулся на луже молока — он лежит на спине 2.5 сек!
	if slip_timer > 0.0:
		slip_timer -= delta
		velocity.x = move_toward(velocity.x, 0.0, 6.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 6.0 * delta)
		visuals.rotation.x = deg_to_rad(-76.0)
		visuals.position.y = -0.55
		if anim_player and anim_player.current_animation != "base/fall":
			anim_player.play("base/fall", 0.1)
		if slip_timer <= 0.0:
			visuals.rotation.x = 0.0
			visuals.position.y = 0.0
		move_and_slide()
		return

	var current_speed := get_current_move_speed()

	if not is_player_controlled:
		velocity.x = move_toward(velocity.x, 0.0, current_speed)
		velocity.z = move_toward(velocity.z, 0.0, current_speed)
		move_and_slide()
		return

	var input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var direction = Vector3.ZERO
	if is_first_person:
		direction = (global_transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	else:
		direction = (spring_arm.global_transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	direction.y = 0.0
	direction = direction.normalized()

	if direction:
		is_dancing = false
		velocity.x = direction.x * current_speed
		velocity.z = direction.z * current_speed

		if not is_first_person:
			var target_angle = atan2(direction.x, direction.z)
			visuals.global_rotation.y = lerp_angle(visuals.global_rotation.y, target_angle, 0.2)
			visuals.rotation.x = 0.0
			visuals.rotation.z = 0.0
		else:
			visuals.rotation.y = PI
	else:
		velocity.x = move_toward(velocity.x, 0.0, current_speed)
		velocity.z = move_toward(velocity.z, 0.0, current_speed)

	if Input.is_action_just_pressed("jump") and is_on_floor():
		is_dancing = false
		velocity.y = JUMP_VELOCITY * (0.82 if is_carrying_heavy_item() else 1.0)
		anim_player.play("base/jump")
		anim_player.seek(0.15, true)

	var cur = anim_player.current_animation
	var blend = 0.3

	if is_first_person:
		visuals.position.y = 0.0
		if (cur == "base/jump" or cur == "base/push") and anim_player.is_playing():
			pass
		elif not is_on_floor():
			if velocity.y < -4.0:
				anim_player.play("base/fall", blend)
		else:
			if direction:
				anim_player.play("base/run", blend)
			elif is_dancing:
				anim_player.play("base/dance", blend)
			else:
				anim_player.play("base/idle", blend)
	else:
		if (cur == "base/jump" or cur == "base/push") and anim_player.is_playing():
			visuals.position.y = 0.0
		elif not is_on_floor():
			anim_player.play("base/fall", blend)
			visuals.position.y = -0.3
		else:
			visuals.position.y = 0.0
			if direction:
				anim_player.play("base/run", blend)
			elif is_dancing:
				anim_player.play("base/dance", blend)
			else:
				anim_player.play("base/idle", blend)

	if grabbed_animal != null and grab_point != null:
		grabbed_animal.global_position = grab_point.global_position
		grabbed_animal.global_rotation = visuals.global_rotation

	move_and_slide()
