# breakable_fence.gd
extends StaticBody3D

var is_smashed: bool = false


func _ready() -> void:
	add_to_group("breakable_fence")


func smash_fence(impact_from: Vector3) -> bool:
	if is_smashed:
		return false
	is_smashed = true

	if has_node("CollisionShape3D"):
		$CollisionShape3D.set_deferred("disabled", true)

	var push_dir := (global_position - impact_from)
	push_dir.y = 0.0
	if push_dir.length_squared() < 0.01:
		push_dir = Vector3(0.0, 0.0, 1.0)
	push_dir = push_dir.normalized()

	for ch in get_children():
		if ch is MeshInstance3D:
			var tw := create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			tw.tween_property(ch, "position", ch.position + push_dir * 1.4 + Vector3(0.0, -0.35, 0.0), 0.45)
			tw.parallel().tween_property(ch, "rotation:x", deg_to_rad(78.0), 0.38)

	print(">>> [ТАРАН КОРОВЫ!] Секция забора ", name, " проломлена! Путь для побега открыт!")
	var world = get_tree().get_first_node_in_group("world")
	if world and world.has_method("show_banner"):
		world.show_banner("Корова протаранила забор! Путь к побегу открыт!", 3.2)
	return true
