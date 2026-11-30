# cage.gd
extends StaticBody3D

@onready var prison_point: Marker3D = $PrisonPoint if has_node("PrisonPoint") else null
@onready var release_point: Marker3D = $ReleasePoint if has_node("ReleasePoint") else null
var prisoners: Array[Node3D] = []

func _ready():
	add_to_group("cage")

func lock_animal(animal: Node3D) -> bool:
	if not animal or animal in prisoners:
		return false

	prisoners.append(animal)
	
	if animal.has_method("set_imprisoned"):
		animal.set_imprisoned(true)
	elif animal.has_method("set_grabbed"):
		animal.set_grabbed(false)
		
	# Телепортируем внутрь клетки
	if prison_point:
		var jitter = Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2))
		animal.global_position = prison_point.global_position + jitter
	
	print(">>> [ЗАМОК ЩЕЛКНУЛ!] ", animal.name, " заперт внутри клетки!")
	
	# Проверяем победу пастуха — все ли игроки-животные заперты
	var world = get_tree().get_first_node_in_group("world")
	if world and world.has_method("check_shepherd_victory"):
		world.check_shepherd_victory()
	
	return true

func release_all():
	if prisoners.is_empty():
		print("Клетка уже пуста!")
		return
		
	print(">>> [СВОБОДА!] Ворота клетки распахнуты!")
	for animal in prisoners:
		if is_instance_valid(animal):
			if animal.has_method("set_imprisoned"):
				animal.set_imprisoned(false)
				
			# Телепортируем наружу в точку ReleasePoint перед дверью:
			if release_point:
				var jitter = Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))
				animal.global_position = release_point.global_position + jitter
			else:
				animal.global_position += -global_transform.basis.z * 3.0
				
			if "velocity" in animal:
				animal.velocity = Vector3.ZERO
				
	prisoners.clear()
