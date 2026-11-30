extends CSGCylinder3D

# Скорость сжатия (на сколько уменьшается радиус в секунду)
@export var shrink_speed: float = 0.05
# Минимальный размер, до которого сожмется круг
@export var min_size: float = 0.5

func _process(delta):
	# Проверяем, не стал ли круг слишком маленьким
	if scale.x > min_size:
		# Уменьшаем масштаб по осям X и Z (горизонталь)
		scale.x -= shrink_speed * delta
		scale.z -= shrink_speed * delta
