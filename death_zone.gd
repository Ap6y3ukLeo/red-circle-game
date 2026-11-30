extends Area3D

func _on_body_entered(body):
	# Если в зону попал игрок (CharacterBody3D)
	if body is CharacterBody3D:
		# Перезагружаем игру
		get_tree().reload_current_scene()
