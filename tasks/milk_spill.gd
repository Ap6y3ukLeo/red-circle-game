# milk_spill.gd
extends Area3D

@export var slip_duration: float = 2.5
@export var lifetime: float = 25.0


func _ready() -> void:
	add_to_group("milk_spill")
	body_entered.connect(_on_body_entered)

	# Плавная анимация растекания лужи молока по полу
	var start_s := scale
	scale = Vector3(0.05, 1.0, 0.05)
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", start_s, 0.45)


func _process(delta: float) -> void:
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
	else:
		# Проверяем, не наступил ли Пастух уже внутрь зоны
		for b in get_overlapping_bodies():
			_try_slip_body(b)


func _on_body_entered(body: Node3D) -> void:
	_try_slip_body(body)


func _try_slip_body(body: Node3D) -> void:
	if body and body.has_method("slip_and_fall"):
		body.slip_and_fall(slip_duration)
