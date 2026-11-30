@tool
# interactable_item.gd
extends RigidBody3D

enum ItemType {
	KEY,
	WIRE_CUTTERS,
	PLANK,
	SPRING,
	EGG,
	FUEL_CAN,
	FEED_BAG
}

const ITEM_PRESETS = {
	ItemType.KEY: {
		"model": "res://assets/items/key.glb",
		"default_name": "Ключ",
		"heavy": false,
		"suspicious": true,
		"mass": 0.6,
		"bounce": 0.15,
		"box_size": Vector3(0.22, 0.10, 0.38),
		"hold_offset": Vector3(0.0, -0.02, -0.10),
		"hold_rot": Vector3(0.0, 0.0, 0.0)
	},
	ItemType.WIRE_CUTTERS: {
		"model": "res://assets/items/wire_cutters.glb",
		"default_name": "Кусачки",
		"heavy": false,
		"suspicious": true,
		"mass": 0.9,
		"bounce": 0.12,
		"box_size": Vector3(0.22, 0.10, 0.37),
		"hold_offset": Vector3(0.0, -0.02, -0.08),
		"hold_rot": Vector3(0.0, 0.0, 0.0)
	},
	ItemType.PLANK: {
		"model": "res://assets/items/plank.glb",
		"default_name": "Доска",
		"heavy": false,
		"suspicious": false,
		"mass": 2.2,
		"bounce": 0.10,
		"box_size": Vector3(0.28, 0.09, 0.82),
		"hold_offset": Vector3(0.0, -0.03, -0.06),
		"hold_rot": Vector3(0.0, PI * 0.5, 0.0)
	},
	ItemType.SPRING: {
		"model": "res://assets/items/spring.glb",
		"default_name": "Пружина",
		"heavy": false,
		"suspicious": true,
		"mass": 1.4,
		"bounce": 0.55,
		"box_size": Vector3(0.24, 0.24, 0.44),
		"hold_offset": Vector3(0.0, -0.05, -0.08),
		"hold_rot": Vector3(0.0, PI * 0.5, 0.0)
	},
	ItemType.EGG: {
		"model": "res://assets/items/egg.glb",
		"default_name": "Яйцо",
		"heavy": false,
		"suspicious": false,
		"mass": 0.4,
		"bounce": 0.08,
		"box_size": Vector3(0.20, 0.26, 0.20),
		"hold_offset": Vector3(0.0, -0.04, -0.05),
		"hold_rot": Vector3(0.0, 0.0, 0.0)
	},
	ItemType.FUEL_CAN: {
		"model": "res://assets/items/fuel_can.glb",
		"default_name": "Канистра",
		"heavy": false,
		"suspicious": true,
		"mass": 3.0,
		"bounce": 0.10,
		"box_size": Vector3(0.20, 0.46, 0.33),
		"hold_offset": Vector3(0.0, -0.18, -0.10),
		"hold_rot": Vector3(0.0, 0.0, 0.0)
	},
	ItemType.FEED_BAG: {
		"model": "res://assets/items/feed_bag.glb",
		"default_name": "Мешок корма",
		"heavy": true,
		"suspicious": false,
		"mass": 8.5,
		"bounce": 0.04,
		"box_size": Vector3(0.52, 0.58, 0.44),
		"hold_offset": Vector3(0.0, -0.24, -0.14),
		"hold_rot": Vector3(0.0, 0.0, 0.0)
	}
}

@export var item_type: ItemType = ItemType.KEY:
	set(value):
		item_type = value
		if is_inside_tree():
			_rebuild_visual_and_shape()

@export var item_name: String = ""
@export var is_heavy: bool = false
@export var is_suspicious: bool = true

@onready var visuals: Node3D = $Visuals if has_node("Visuals") else null
@onready var collision_shape: CollisionShape3D = $CollisionShape3D if has_node("CollisionShape3D") else null

var is_held: bool = false
var holder: Node3D = null
var _original_parent: Node = null
var _saved_layer: int = 1
var _saved_mask: int = 1

# Инерционное физическое покачивание предмета в зубах / руках
var _prev_holder_pos: Vector3 = Vector3.ZERO
var _prev_holder_vel: Vector3 = Vector3.ZERO
var _sway_angles: Vector3 = Vector3.ZERO
var _sway_vel: Vector3 = Vector3.ZERO
var _bob_time: float = 0.0
var _thrown_egg_timer: float = 0.0


func _ready() -> void:
	add_to_group("interactable")

	if not has_node("Visuals"):
		visuals = Node3D.new()
		visuals.name = "Visuals"
		add_child(visuals)
	else:
		visuals = $Visuals

	if not has_node("CollisionShape3D"):
		collision_shape = CollisionShape3D.new()
		collision_shape.name = "CollisionShape3D"
		add_child(collision_shape)
	else:
		collision_shape = $CollisionShape3D

	var preset = ITEM_PRESETS.get(item_type, ITEM_PRESETS[ItemType.KEY])
	if item_name.strip_edges() == "":
		item_name = preset["default_name"]

	_rebuild_visual_and_shape()

	if Engine.is_editor_hint():
		return

	_original_parent = get_parent()
	_saved_layer = collision_layer if collision_layer != 0 else 1
	_saved_mask = collision_mask if collision_mask != 0 else 1
	continuous_cd = true


func _rebuild_visual_and_shape() -> void:
	var preset = ITEM_PRESETS.get(item_type, ITEM_PRESETS[ItemType.KEY])
	mass = preset["mass"]

	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.85
	pmat.bounce = preset["bounce"]
	physics_material_override = pmat

	if collision_shape:
		var box := BoxShape3D.new()
		box.size = preset["box_size"]
		collision_shape.shape = box

	if visuals:
		for ch in visuals.get_children():
			ch.queue_free()
		var model_path: String = preset["model"]
		if ResourceLoader.exists(model_path):
			var packed: PackedScene = load(model_path)
			if packed:
				var inst = packed.instantiate()
				visuals.add_child(inst)


func pick_up(holder_marker: Node3D) -> bool:
	if not holder_marker or is_held:
		return false

	if _original_parent == null or not is_instance_valid(_original_parent):
		_original_parent = get_tree().current_scene if get_tree() else get_parent()

	is_held = true
	holder = holder_marker
	_thrown_egg_timer = 0.0

	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true

	if collision_shape:
		collision_shape.disabled = true
	if collision_layer != 0:
		_saved_layer = collision_layer
	if collision_mask != 0:
		_saved_mask = collision_mask
	collision_layer = 0
	collision_mask = 0

	var preset = ITEM_PRESETS.get(item_type, ITEM_PRESETS[ItemType.KEY])
	var hold_off: Vector3 = preset["hold_offset"]
	var hold_rot: Vector3 = preset["hold_rot"]

	var p_scale: Vector3 = holder_marker.global_transform.basis.get_scale()
	var inv_scale := Vector3(
		1.0 / max(abs(p_scale.x), 0.01),
		1.0 / max(abs(p_scale.y), 0.01),
		1.0 / max(abs(p_scale.z), 0.01)
	)

	reparent(holder_marker, false)
	transform = Transform3D(Basis.from_scale(inv_scale), hold_off * inv_scale)
	if visuals:
		visuals.rotation = hold_rot

	_prev_holder_pos = holder_marker.global_position
	_prev_holder_vel = Vector3.ZERO
	_sway_angles = Vector3.ZERO
	_sway_vel = Vector3.ZERO
	_bob_time = 0.0
	return true


func drop(throw_velocity: Vector3) -> void:
	if not is_held:
		return

	var drop_origin: Vector3 = global_position
	var drop_rot_basis: Basis = global_transform.basis.orthonormalized()

	is_held = false
	holder = null

	if visuals:
		visuals.rotation = Vector3.ZERO

	var target_parent: Node = _original_parent if is_instance_valid(_original_parent) else (get_tree().current_scene if get_tree() else null)
	if target_parent and get_parent() != target_parent:
		reparent(target_parent, false)

	global_transform = Transform3D(drop_rot_basis, drop_origin + Vector3(0.0, 0.08, 0.0))

	collision_layer = _saved_layer
	collision_mask = _saved_mask
	if collision_shape:
		collision_shape.disabled = false

	freeze = false
	sleeping = false
	linear_velocity = throw_velocity
	if item_type == ItemType.EGG and throw_velocity.length() > 3.0:
		_thrown_egg_timer = 3.5
	var spin_scale := 0.35 if is_heavy else 1.1
	angular_velocity = Vector3(
		randf_range(-2.6, 2.6),
		randf_range(-2.6, 2.6),
		randf_range(-2.6, 2.6)
	) * spin_scale


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	if not is_held and _thrown_egg_timer > 0.0:
		_thrown_egg_timer -= delta
		if linear_velocity.length() > 1.8:
			var world = get_tree().get_first_node_in_group("world")
			if not world:
				world = get_tree().current_scene
			var shepherd = world.get_node_or_null("Player") if world else null
			if shepherd and shepherd.has_method("splat_egg_blind"):
				var target_center: Vector3 = shepherd.global_position + Vector3(0.0, 0.85, 0.0)
				if global_position.distance_to(target_center) <= 1.45:
					shepherd.splat_egg_blind(3.0)
					print(">>> [ЯЙЦО В ПАСТУХА!] Экран Пастуха залеплен жёлтым оверлеем на 3 сек!")
					queue_free()
					return
		return

	if not is_held or not is_instance_valid(holder):
		return

	# Реальная пружинно-маятниковая физика покачивания в зубах / руках от ускорения и шага!
	var dt := maxf(delta, 0.001)
	var cur_pos := holder.global_position
	var cur_vel := (cur_pos - _prev_holder_pos) / dt
	var world_acc := (cur_vel - _prev_holder_vel) / dt
	_prev_holder_pos = cur_pos
	_prev_holder_vel = cur_vel

	world_acc = world_acc.limit_length(35.0)
	var local_acc := holder.global_transform.basis.orthonormalized().inverse() * world_acc

	var speed_h := Vector2(cur_vel.x, cur_vel.z).length()
	if speed_h > 0.15:
		_bob_time += delta * (7.5 + speed_h * 1.6)

	var walk_jiggle_x := sin(_bob_time) * clampf(speed_h * 0.035, 0.0, 0.14)
	var walk_jiggle_z := cos(_bob_time * 0.5) * clampf(speed_h * 0.028, 0.0, 0.11)

	var stiffness := 30.0 if is_heavy else 52.0
	var damping := 5.4 if is_heavy else 6.4
	var inertia_gain := 0.032 if is_heavy else 0.048
	var max_sway := deg_to_rad(20.0 if is_heavy else 32.0)

	var target_x := clampf(local_acc.z * inertia_gain + walk_jiggle_x, -max_sway, max_sway)
	var target_z := clampf(-local_acc.x * inertia_gain + walk_jiggle_z, -max_sway, max_sway)

	_sway_vel.x += (target_x - _sway_angles.x) * stiffness * delta
	_sway_vel.z += (target_z - _sway_angles.z) * stiffness * delta
	_sway_vel *= exp(-damping * delta)
	_sway_angles += _sway_vel * delta
	_sway_angles.x = clampf(_sway_angles.x, -max_sway, max_sway)
	_sway_angles.z = clampf(_sway_angles.z, -max_sway, max_sway)

	if visuals:
		var preset = ITEM_PRESETS.get(item_type, ITEM_PRESETS[ItemType.KEY])
		var base_rot: Vector3 = preset["hold_rot"]
		visuals.rotation = base_rot + Vector3(_sway_angles.x, _sway_angles.z * 0.35, _sway_angles.z)
