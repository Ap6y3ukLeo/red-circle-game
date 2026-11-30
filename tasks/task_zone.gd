# task_zone.gd
extends Area3D

enum ZoneType {
	MUD_PUDDLE,
	CLOVER_PATCH,
	MILKING_MACHINE,
	CHICKEN_NEST,
	VENT_PASSAGE,
	RUBBING_BUSH
}

@export var zone_type: ZoneType = ZoneType.MUD_PUDDLE
@onready var visuals: Node3D = $Visuals if has_node("Visuals") else null

var anim_player: AnimationPlayer = null
var is_broken: bool = false
var _cooldown: float = 0.0
var _pulse_time: float = 0.0
var _base_vis_scale: Vector3 = Vector3.ONE

const ITEM_SCENE_PATH = "res://items/interactable_item.tscn"
const MILK_SPILL_PATH = "res://tasks/milk_spill.tscn"
const WOOL_DECOY_PATH = "res://tasks/wool_decoy.tscn"


func _ready() -> void:
	add_to_group("animal_task")
	if visuals:
		_base_vis_scale = visuals.scale
	_build_zone_animations()


func _build_zone_animations() -> void:
	if not visuals:
		return
	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimationPlayer"
	add_child(anim_player)

	var lib := AnimationLibrary.new()
	var idle_anim := Animation.new()
	idle_anim.length = 2.4
	idle_anim.loop_mode = Animation.LOOP_LINEAR

	if zone_type in [ZoneType.CLOVER_PATCH, ZoneType.RUBBING_BUSH]:
		var tr := idle_anim.add_track(Animation.TYPE_VALUE)
		idle_anim.track_set_path(tr, NodePath("Visuals:rotation"))
		idle_anim.track_insert_key(tr, 0.0, Vector3(0.0, 0.0, 0.0))
		idle_anim.track_insert_key(tr, 0.6, Vector3(0.025, 0.0, 0.03))
		idle_anim.track_insert_key(tr, 1.8, Vector3(-0.025, 0.0, -0.03))
		idle_anim.track_insert_key(tr, 2.4, Vector3(0.0, 0.0, 0.0))
	elif zone_type == ZoneType.MUD_PUDDLE:
		var tr := idle_anim.add_track(Animation.TYPE_VALUE)
		idle_anim.track_set_path(tr, NodePath("Visuals:scale"))
		idle_anim.track_insert_key(tr, 0.0, _base_vis_scale)
		idle_anim.track_insert_key(tr, 1.2, _base_vis_scale * Vector3(1.015, 1.08, 1.015))
		idle_anim.track_insert_key(tr, 2.4, _base_vis_scale)
	elif zone_type == ZoneType.MILKING_MACHINE:
		var tr := idle_anim.add_track(Animation.TYPE_VALUE)
		idle_anim.track_set_path(tr, NodePath("Visuals:scale"))
		idle_anim.track_insert_key(tr, 0.0, _base_vis_scale)
		idle_anim.track_insert_key(tr, 0.3, _base_vis_scale * Vector3(1.01, 0.99, 1.01))
		idle_anim.track_insert_key(tr, 0.6, _base_vis_scale)
		idle_anim.length = 0.6

	lib.add_animation("Idle", idle_anim)
	anim_player.add_animation_library("", lib)
	anim_player.play("Idle")


func can_species_use(species: String) -> bool:
	match zone_type:
		ZoneType.MUD_PUDDLE:
			return species == "pig"
		ZoneType.CLOVER_PATCH:
			return species == "cow" or species == "sheep"
		ZoneType.MILKING_MACHINE:
			return species == "cow"
		ZoneType.CHICKEN_NEST:
			return species == "chicken"
		ZoneType.VENT_PASSAGE:
			return species == "chicken"
		ZoneType.RUBBING_BUSH:
			return species == "sheep"
	return false


func is_available() -> bool:
	if zone_type == ZoneType.MILKING_MACHINE and is_broken:
		return false
	return _cooldown <= 0.0


func play_active_feedback(delta: float) -> void:
	if not visuals or is_broken:
		return
	_pulse_time += delta * 14.0
	match zone_type:
		ZoneType.MUD_PUDDLE:
			visuals.scale = _base_vis_scale * Vector3(1.0 + 0.04 * sin(_pulse_time), 1.0 + 0.18 * abs(cos(_pulse_time)), 1.0 - 0.04 * sin(_pulse_time))
		ZoneType.RUBBING_BUSH:
			visuals.rotation = Vector3(sin(_pulse_time * 1.4) * 0.10, 0.0, cos(_pulse_time * 1.7) * 0.12)
		ZoneType.CHICKEN_NEST:
			visuals.scale = _base_vis_scale * Vector3(1.0 + 0.05 * sin(_pulse_time), 1.0 - 0.06 * abs(sin(_pulse_time)), 1.0 + 0.05 * sin(_pulse_time))
		ZoneType.CLOVER_PATCH:
			visuals.rotation = Vector3(sin(_pulse_time * 1.5) * 0.08, 0.0, cos(_pulse_time) * 0.08)
		ZoneType.MILKING_MACHINE:
			visuals.rotation = Vector3(sin(_pulse_time * 2.0) * 0.06, 0.0, cos(_pulse_time * 2.0) * 0.06)


func spawn_mud_loot() -> Node3D:
	if not ResourceLoader.exists(ITEM_SCENE_PATH):
		return null
	var ps: PackedScene = load(ITEM_SCENE_PATH)
	var item = ps.instantiate()
	# Случайный полезный для побега предмет (Ключ, Кусачки, Доска, Пружина, Канистра)
	var pool = [0, 1, 2, 3, 5]
	var chosen_type: int = pool[randi() % pool.size()]
	var names_map = {0: "Ключ", 1: "Кусачки", 2: "Доска", 3: "Пружина", 5: "Канистра"}
	var susp_map = {0: true, 1: true, 2: false, 3: true, 5: true}

	item.set("item_type", chosen_type)
	item.set("item_name", names_map[chosen_type])
	item.set("is_heavy", false)
	item.set("is_suspicious", susp_map[chosen_type])

	var w_node = get_tree().get_first_node_in_group("world")
	var scene_root = w_node if w_node else (get_tree().current_scene if get_tree().current_scene else get_parent())
	scene_root.add_child(item)
	item.global_position = global_position + Vector3(randf_range(-0.4, 0.4), 0.55, randf_range(-0.4, 0.4))
	if item is RigidBody3D:
		item.linear_velocity = Vector3(randf_range(-1.6, 1.6), 4.6, randf_range(-1.6, 1.6))
	return item


func consume_clover() -> bool:
	if not is_available():
		return false
	_cooldown = 14.0
	if anim_player:
		anim_player.stop()
	if visuals:
		var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_property(visuals, "scale", _base_vis_scale * Vector3(0.25, 0.05, 0.25), 0.25)
		tw.tween_callback(func(): if visuals: visuals.visible = false)
	return true


func break_milking_machine() -> Node3D:
	if not is_available():
		return null
	is_broken = true
	_cooldown = 22.0
	if anim_player:
		anim_player.stop()
	if visuals:
		var tw := create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(visuals, "rotation:z", deg_to_rad(86.0), 0.48)
		tw.parallel().tween_property(visuals, "position:y", 0.22, 0.24)

	if ResourceLoader.exists(MILK_SPILL_PATH):
		var ps: PackedScene = load(MILK_SPILL_PATH)
		var spill = ps.instantiate()
		var w_node = get_tree().get_first_node_in_group("world")
		var scene_root = w_node if w_node else (get_tree().current_scene if get_tree().current_scene else get_parent())
		scene_root.add_child(spill)
		spill.global_position = global_position + global_transform.basis.x * (-0.85) + Vector3(0.0, 0.01, 0.0)
		return spill
	return null


func lay_egg_in_nest() -> Node3D:
	if not is_available() or not ResourceLoader.exists(ITEM_SCENE_PATH):
		return null
	_cooldown = 7.5
	if visuals:
		visuals.scale = _base_vis_scale * Vector3(1.18, 0.78, 1.18)
		var tw := create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(visuals, "scale", _base_vis_scale, 0.45)

	var ps: PackedScene = load(ITEM_SCENE_PATH)
	var egg = ps.instantiate()
	egg.set("item_type", 4) # ItemType.EGG
	egg.set("item_name", "Яйцо")
	egg.set("is_heavy", false)
	egg.set("is_suspicious", false)

	var w_node = get_tree().get_first_node_in_group("world")
	var scene_root = w_node if w_node else (get_tree().current_scene if get_tree().current_scene else get_parent())
	scene_root.add_child(egg)
	egg.global_position = global_position + Vector3(0.0, 0.34, 0.0)
	if egg is RigidBody3D:
		egg.linear_velocity = Vector3(0.0, 1.8, 0.0)
	return egg


func trigger_vent_rattle() -> void:
	if not visuals:
		return
	var tw := create_tween()
	tw.tween_property(visuals, "rotation:z", 0.04, 0.06)
	tw.tween_property(visuals, "rotation:z", -0.04, 0.06)
	tw.tween_property(visuals, "rotation:z", 0.0, 0.08)


func trigger_bush_wool_drop(spawn_pos: Vector3) -> Node3D:
	if not is_available():
		return null
	_cooldown = 9.0
	if visuals:
		visuals.scale = _base_vis_scale * Vector3(1.22, 0.82, 1.22)
		var tw := create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(visuals, "scale", _base_vis_scale, 0.55)

	if ResourceLoader.exists(WOOL_DECOY_PATH):
		var ps: PackedScene = load(WOOL_DECOY_PATH)
		var decoy = ps.instantiate()
		var w_node = get_tree().get_first_node_in_group("world")
		var scene_root = w_node if w_node else (get_tree().current_scene if get_tree().current_scene else get_parent())
		scene_root.add_child(decoy)
		decoy.global_position = Vector3(spawn_pos.x, global_position.y, spawn_pos.z)
		return decoy
	return null


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta
		if _cooldown <= 0.0:
			if zone_type == ZoneType.CLOVER_PATCH and visuals:
				visuals.visible = true
				visuals.scale = Vector3.ONE * 0.1
				var tw := create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
				tw.tween_property(visuals, "scale", _base_vis_scale, 0.5)
				if anim_player:
					anim_player.play("Idle")
			elif zone_type == ZoneType.MILKING_MACHINE:
				is_broken = false
				if visuals:
					visuals.rotation = Vector3.ZERO
					visuals.position = Vector3.ZERO
				if anim_player:
					anim_player.play("Idle")
