# button_post.gd
extends StaticBody3D

@onready var button_area: Area3D = $ButtonArea if has_node("ButtonArea") else null
@onready var visuals: Node3D = $Visuals if has_node("Visuals") else null

var is_pressed: bool = false
var cooldown_timer: float = 0.0

func _ready():
	add_to_group("rescue_button")
	if button_area:
		button_area.add_to_group("rescue_button")

func _physics_process(delta):
	if cooldown_timer > 0.0:
		cooldown_timer -= delta
		if cooldown_timer <= 0.0:
			is_pressed = false

# Вызывается прицелом животного или пастуха
func press_button():
	if is_pressed:
		return
		
	is_pressed = true
	cooldown_timer = 3.0
	
	print(">>> [КЛИК!] Кнопка спасения нажата прицелом!")
	
	# Анимация вдавливания
	var target_mesh = button_area if button_area else self
	var tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(target_mesh, "position:z", target_mesh.position.z - 0.05, 0.1)
	tween.tween_property(target_mesh, "position:z", target_mesh.position.z, 0.2)
	
	# Открываем клетку
	var cage = get_tree().get_first_node_in_group("cage")
	if cage and cage.has_method("release_all"):
		cage.release_all()
