# pig_2.gd
extends CharacterBody3D

@export var is_player: bool = false
@export var walk_speed: float = 1.85
@export var sprint_speed: float = 3.5
@export var jump_velocity: float = 5.5
const SENSITIVITY = 0.002

const TaskTrackerScript = preload("res://tasks/animal_task_tracker.gd")
const HEAD_BONES_TO_HIDE = ["Head", "Neck"]
const MUZZLE_OFFSET = Vector3(0.0, 0.44, -0.68)
const FP_MOUTH_OFFSET = Vector3(0.0, -0.16, -0.48)

@onready var visuals: Node3D = $Visuals
@onready var mouth_point: Marker3D = $MouthPoint if has_node("MouthPoint") else null
var anim_player: AnimationPlayer = null
var skeleton: Skeleton3D = null
var task_tracker: Node = null
var is_muddy: bool = false
var _mud_overlay_mat: StandardMaterial3D = null

var head: Node3D = null
var first_person_cam: Camera3D = null
var spring_arm: SpringArm3D = null
var third_person_cam: Camera3D = null
var crosshair_canvas: CanvasLayer = null

var move_direction: Vector3 = Vector3.ZERO
var state_timer: float = 0.0
var state: String = "idle"
var is_grabbed: bool = false
var is_imprisoned: bool = false
var held_item: Node3D = null

var mouse_v_rotation: float = 0.0
var is_first_person: bool = false
var base_scale: Vector3 = Vector3.ONE
var squash_tween: Tween = null
var _initial_walk_done: bool = false
var _wall_turn_cd: float = 0.0


func _ready() -> void:
	if visuals:
		base_scale = visuals.scale

	add_to_group("animal")

	if mouth_point == null:
		mouth_point = Marker3D.new()
		mouth_point.name = "MouthPoint"
		mouth_point.position = MUZZLE_OFFSET
		add_child(mouth_point)

	if visuals:
		anim_player = visuals.find_child("AnimationPlayer", true, false) as AnimationPlayer
		skeleton = visuals.find_child("Skeleton3D", true, false) as Skeleton3D

	var loop_anims = ["Walk", "Idle", "Eating", "Run", "Gallop", "Grabbed_Struggle"]
	for anim_name in loop_anims:
		if anim_player and anim_player.has_animation(anim_name):
			anim_player.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR

	setup_cameras()
	create_crosshair()
	_mud_overlay_mat = StandardMaterial3D.new()
	_mud_overlay_mat.albedo_color = Color(0.40, 0.24, 0.13, 0.50)
	_mud_overlay_mat.roughness = 0.65
	_mud_overlay_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	task_tracker = TaskTrackerScript.new()
	task_tracker.name = "TaskTracker"
	add_child(task_tracker)
	task_tracker.setup(self, "pig")
	_update_mouth_point_transform()
	set_player_control(is_player)


func set_muddy_state(val: bool) -> void:
	is_muddy = val
	_restore_species_overlay()


func _restore_species_overlay() -> void:
	if not visuals:
		return
	var stack: Array[Node] = [visuals]
	while not stack.is_empty():
		var cur = stack.pop_back()
		if cur is MeshInstance3D:
			cur.material_overlay = _mud_overlay_mat if is_muddy else null
		for ch in cur.get_children():
			stack.append(ch)


func consume_muddy_escape(captor: Node3D) -> bool:
	if not is_muddy:
		return false
	set_muddy_state(false)
	var away := (global_position - captor.global_position) if captor else (-visuals.global_transform.basis.z)
	away.y = 0.0
	away = away.normalized() if away.length_squared() > 0.01 else Vector3(0.0, 0.0, -1.0)
	velocity = away * 8.5 + Vector3(0.0, 4.4, 0.0)
	print(">>> [СКОЛЬЗКАЯ СВИНКА!] Выскользнула из рук Пастуха благодаря грязи!")
	var world = get_tree().get_first_node_in_group("world")
	if world and world.has_method("show_banner"):
		world.show_banner("Грязная свинка выскользнула из рук Пастуха!", 2.8)
	return true


func setup_cameras() -> void:
	if not has_node("Head"):
		head = Node3D.new()
		head.name = "Head"
		add_child(head)
	else:
		head = $Head
	head.position = Vector3(0.0, 0.52, -0.64)

	if not head.has_node("FirstPersonCamera"):
		first_person_cam = Camera3D.new()
		first_person_cam.name = "FirstPersonCamera"
		first_person_cam.near = 0.03
		head.add_child(first_person_cam)
	else:
		first_person_cam = head.get_node("FirstPersonCamera")
		first_person_cam.near = 0.03

	if not has_node("SpringArm3D"):
		spring_arm = SpringArm3D.new()
		spring_arm.name = "SpringArm3D"
		spring_arm.position = Vector3(0.0, 0.95, 0.0)
		spring_arm.spring_length = 3.0
		add_child(spring_arm)
		third_person_cam = Camera3D.new()
		third_person_cam.name = "Camera3D"
		spring_arm.add_child(third_person_cam)
	else:
		spring_arm = $SpringArm3D
		third_person_cam = $SpringArm3D/Camera3D if has_node("SpringArm3D/Camera3D") else null


func create_crosshair() -> void:
	crosshair_canvas = CanvasLayer.new()
	add_child(crosshair_canvas)
	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair_canvas.add_child(center)
	var dot = ColorRect.new()
	dot.custom_minimum_size = Vector2(8, 8)
	dot.color = Color(1.0, 0.2, 0.2, 1.0)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(dot)
	crosshair_canvas.visible = is_player


func set_player_control(active: bool) -> void:
	is_player = active
	if crosshair_canvas:
		crosshair_canvas.visible = active
	if active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		update_camera_mode()
	else:
		set_head_scale(1.0)
		pick_new_state()
	_update_mouth_point_transform()


func update_camera_mode() -> void:
	if not is_player:
		return
	if is_first_person and first_person_cam:
		first_person_cam.make_current()
		set_head_scale(0.001)
	elif third_person_cam:
		third_person_cam.make_current()
		set_head_scale(1.0)
	_update_mouth_point_transform()


func set_head_scale(s: float) -> void:
	if not skeleton:
		return
	for b_name in HEAD_BONES_TO_HIDE:
		var idx = skeleton.find_bone(b_name)
		if idx != -1:
			skeleton.set_bone_pose_scale(idx, Vector3(s, s, s))


func set_grabbed(state_val: bool) -> void:
	is_grabbed = state_val
	if is_grabbed and held_item != null and is_instance_valid(held_item):
		held_item.drop(Vector3(randf_range(-1.2, 1.2), 2.4, randf_range(-1.2, 1.2)))
		held_item = null

	if has_node("CollisionShape3D"):
		$CollisionShape3D.disabled = is_grabbed
	if squash_tween and squash_tween.is_running():
		squash_tween.kill()
	if is_grabbed:
		visuals.scale = base_scale * Vector3(0.92, 1.15, 0.92)
		_play_anim("Grabbed_Struggle", 0.15)
	else:
		visuals.scale = base_scale


func set_imprisoned(state_val: bool) -> void:
	is_imprisoned = state_val
	is_grabbed = false
	if has_node("CollisionShape3D"):
		$CollisionShape3D.disabled = false
	visuals.scale = base_scale


func _play_anim(anim_name: String, blend: float = 0.2) -> void:
	if not anim_player:
		return
	if anim_player.has_animation(anim_name) and anim_player.current_animation != anim_name:
		anim_player.play(anim_name, blend)


func _is_interact_pressed(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		return event.physical_keycode == KEY_E or event.keycode == KEY_E
	return false


func _update_mouth_point_transform() -> void:
	if not mouth_point:
		return
	var root_scale := global_transform.basis.get_scale()
	if is_player and is_first_person and first_person_cam:
		var cam_xf := first_person_cam.global_transform
		mouth_point.global_transform = Transform3D(cam_xf.basis.orthonormalized().scaled(root_scale), cam_xf.origin + cam_xf.basis * FP_MOUTH_OFFSET)
	elif visuals:
		var v_basis := visuals.global_transform.basis.orthonormalized()
		mouth_point.global_transform = Transform3D(v_basis.scaled(root_scale), global_position + v_basis * MUZZLE_OFFSET)


func _find_interactable_from_camera(active_cam: Camera3D) -> Node3D:
	if not active_cam:
		return null

	var space_state = get_world_3d().direct_space_state
	var screen_center = get_viewport().get_visible_rect().size / 2.0
	var from = active_cam.project_ray_origin(screen_center)
	var ray_dir = active_cam.project_ray_normal(screen_center).normalized()
	var ray_len = 3.8 if is_first_person else 7.8

	var query = PhysicsRayQueryParameters3D.create(from, from + ray_dir * ray_len)
	query.exclude = [self.get_rid()]
	var result = space_state.intersect_ray(query)
	if result:
		var candidate: Node = result.collider
		while candidate != null:
			if candidate.is_in_group("interactable") and candidate.has_method("pick_up") and (candidate.get("is_held") != true):
				if mouth_point.global_position.distance_to((candidate as Node3D).global_position) <= 4.0:
					return candidate as Node3D
			candidate = candidate.get_parent()

	var best_item: Node3D = null
	var best_score: float = 999.0
	for node in get_tree().get_nodes_in_group("interactable"):
		if node is Node3D and node.has_method("pick_up") and (node.get("is_held") != true):
			if mouth_point.global_position.distance_to(node.global_position) > 3.6:
				continue
			var to_item = node.global_position - from
			var along = to_item.dot(ray_dir)
			if along < 0.05 or along > ray_len:
				continue
			var perp = (to_item - ray_dir * along).length()
			if perp < 0.50 and perp < best_score:
				best_score = perp
				best_item = node
	return best_item


func toggle_item_pickup() -> void:
	var active_cam: Camera3D = first_person_cam if is_first_person else third_person_cam
	if held_item != null and is_instance_valid(held_item):
		var throw_dir: Vector3 = (-active_cam.global_transform.basis.z + Vector3(0.0, 0.20, 0.0)).normalized() if active_cam else (-visuals.global_transform.basis.z).normalized()
		var is_h: bool = (held_item.get("is_heavy") == true)
		var throw_speed := 4.5 if is_h else 9.0
		var dropped_name := String(held_item.get("item_name"))
		held_item.drop(throw_dir * throw_speed + velocity * 0.35)
		print(">>> [", name, "] Брошен предмет из зубов: ", dropped_name)
		held_item = null
		return

	_update_mouth_point_transform()
	var target_item = _find_interactable_from_camera(active_cam)
	if target_item and mouth_point:
		if target_item.pick_up(mouth_point):
			held_item = target_item
			print(">>> [", name, "] Взято в зубы: ", held_item.get("item_name"))
			return

	interact_raycast()


func _input(event: InputEvent) -> void:
	if not is_player:
		return

	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if event.is_action_pressed("switch_camera"):
		is_first_person = !is_first_person
		update_camera_mode()

	if _is_interact_pressed(event):
		toggle_item_pickup()
		return

	if event.is_action_pressed("push"):
		interact_raycast()

	if event is InputEventMouseMotion:
		if is_first_person and head:
			rotate_y(-event.relative.x * SENSITIVITY)
			mouse_v_rotation = clamp(mouse_v_rotation - event.relative.y * SENSITIVITY, deg_to_rad(-70), deg_to_rad(70))
			head.rotation.x = mouse_v_rotation
		elif spring_arm:
			spring_arm.rotate_y(-event.relative.x * SENSITIVITY)
			var changev = -event.relative.y * SENSITIVITY
			if mouse_v_rotation + changev > deg_to_rad(-50) and mouse_v_rotation + changev < deg_to_rad(50):
				mouse_v_rotation += changev
				spring_arm.rotation.x = mouse_v_rotation


func interact_raycast() -> void:
	var active_cam = first_person_cam if is_first_person else third_person_cam
	if not active_cam:
		return

	var space_state = get_world_3d().direct_space_state
	var screen_center = get_viewport().get_visible_rect().size / 2.0
	var from = active_cam.project_ray_origin(screen_center)
	var ray_len = 4.5 if is_first_person else 7.6
	var to = from + active_cam.project_ray_normal(screen_center) * ray_len
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	query.exclude = [self.get_rid()]

	var result = space_state.intersect_ray(query)
	if result:
		var target = result.collider
		if target.is_in_group("rescue_button") or (target.owner and target.owner.is_in_group("rescue_button")):
			var btn = target if target.has_method("press_button") else target.owner
			if btn and btn.has_method("press_button"):
				btn.press_button()


func trigger_squash(impact_speed: float) -> void:
	if squash_tween and squash_tween.is_running():
		squash_tween.kill()

	var intensity = clamp(impact_speed / 13.0, 0.16, 0.44)
	var squash_factor = Vector3(1.0 + intensity * 0.40, 1.0 - intensity * 0.48, 1.0 + intensity * 0.40)
	visuals.scale = base_scale * squash_factor

	squash_tween = create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	squash_tween.tween_property(visuals, "scale", base_scale, 0.52)


func _pick_pasture_walk_dir() -> Vector3:
	if not is_imprisoned and (global_position.x < -27.0 or global_position.x > 7.2 or global_position.z < -27.0 or global_position.z > 7.2):
		var to_center = (Vector3(-6.5, 0.0, -7.5) - Vector3(global_position.x, 0.0, global_position.z)).normalized()
		return to_center.rotated(Vector3.UP, randf_range(-0.6, 0.6))
	var angle = randf_range(0.0, TAU)
	return Vector3(cos(angle), 0.0, sin(angle))


func pick_new_state() -> void:
	var roll = 0.0 if not _initial_walk_done else randf()
	_initial_walk_done = true
	if roll < 0.72:
		state = "walk"
		move_direction = _pick_pasture_walk_dir()
		state_timer = randf_range(3.0, 6.2)
		_play_anim("Walk", 0.25)
		if anim_player and state_timer > 4.6:
			anim_player.advance(randf_range(0.0, 0.9))
	elif roll < 0.84:
		state = "idle"
		move_direction = Vector3.ZERO
		state_timer = randf_range(1.5, 2.8)
		_play_anim("Idle", 0.25)
	else:
		state = "eating"
		move_direction = Vector3.ZERO
		state_timer = randf_range(2.0, 3.6)
		_play_anim("Eating", 0.25)


func _physics_process(delta: float) -> void:
	_update_mouth_point_transform()
	if task_tracker:
		task_tracker.tick_tasks_and_stress(delta)

	if is_grabbed:
		return

	if is_player and is_first_person:
		set_head_scale(0.001)

	var was_in_air = not is_on_floor()
	var prev_vertical_speed = velocity.y
	var boost_mult: float = task_tracker.get_speed_multiplier() if task_tracker else 1.0
	var weight_mult := (0.68 if (held_item != null and is_instance_valid(held_item) and (held_item.get("is_heavy") == true)) else 1.0) * boost_mult

	if not is_on_floor():
		velocity.y -= 15.0 * delta
		velocity.x = move_toward(velocity.x, 0.0, 1.2 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 1.2 * delta)
	elif is_player:
		if Input.is_action_just_pressed("jump"):
			velocity.y = jump_velocity * weight_mult

		var is_disguising = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		var input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
		var is_sprinting = Input.is_key_pressed(KEY_SHIFT)
		var current_speed = (sprint_speed if is_sprinting else walk_speed) * weight_mult

		var ref_basis = global_transform.basis if is_first_person else spring_arm.global_transform.basis
		var direction = ref_basis * Vector3(input_dir.x, 0.0, input_dir.y)
		direction.y = 0.0
		direction = direction.normalized()

		if is_disguising and direction.length() < 0.1:
			velocity.x = move_toward(velocity.x, 0.0, current_speed)
			velocity.z = move_toward(velocity.z, 0.0, current_speed)
			_play_anim("Eating", 0.2)
		elif direction.length() > 0.05:
			velocity.x = direction.x * current_speed
			velocity.z = direction.z * current_speed
			if not is_first_person:
				var target_angle = atan2(-direction.x, -direction.z)
				visuals.global_rotation.y = lerp_angle(visuals.global_rotation.y, target_angle, 0.14)
				visuals.rotation.x = 0.0
				visuals.rotation.z = 0.0
			else:
				visuals.rotation.y = 0.0

			if is_sprinting:
				_play_anim("Run" if (anim_player and anim_player.has_animation("Run")) else "Gallop", 0.18)
			else:
				_play_anim("Walk", 0.2)
		else:
			velocity.x = move_toward(velocity.x, 0.0, current_speed)
			velocity.z = move_toward(velocity.z, 0.0, current_speed)
			if is_disguising:
				_play_anim("Eating", 0.2)
			else:
				_play_anim("Idle", 0.2)
	else:
		velocity.x = move_direction.x * walk_speed * weight_mult
		velocity.z = move_direction.z * walk_speed * weight_mult

		if state == "walk" and move_direction.length() > 0.1:
			var target_angle = atan2(-move_direction.x, -move_direction.z)
			visuals.global_rotation.y = lerp_angle(visuals.global_rotation.y, target_angle, 0.14)
			visuals.rotation.x = 0.0
			visuals.rotation.z = 0.0
			if _wall_turn_cd > 0.0:
				_wall_turn_cd -= delta
			elif is_on_wall():
				var n = get_wall_normal()
				n.y = 0.0
				if n.length_squared() > 0.01:
					move_direction = move_direction.bounce(n.normalized()).rotated(Vector3.UP, randf_range(-0.4, 0.4)).normalized()
				else:
					move_direction = -move_direction.rotated(Vector3.UP, randf_range(-0.7, 0.7))
				_wall_turn_cd = 0.45

		state_timer -= delta
		if state_timer <= 0.0:
			pick_new_state()

	move_and_slide()

	if was_in_air and is_on_floor() and prev_vertical_speed < -3.5:
		trigger_squash(abs(prev_vertical_speed))
