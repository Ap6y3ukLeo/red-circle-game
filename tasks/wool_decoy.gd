# wool_decoy.gd
extends Node3D

@export var smoke_duration: float = 8.0
@export var decoy_lifetime: float = 24.0

var _puffs: Array[MeshInstance3D] = []
var _puff_dirs: Array[Vector3] = []
var _elapsed: float = 0.0


func _ready() -> void:
	add_to_group("wool_decoy")

	# Загружаем объёмную 3D-модель сброшенного клока шерсти (приманки)
	if ResourceLoader.exists("res://assets/props/wool_clump.glb"):
		var ps: PackedScene = load("res://assets/props/wool_clump.glb")
		if ps:
			var clump = ps.instantiate()
			clump.name = "WoolClumpMesh"
			add_child(clump)
			clump.scale = Vector3(0.2, 0.2, 0.2)
			var tw := create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(clump, "scale", Vector3(1.25, 1.25, 1.25), 0.55)

	# Объёмная пуховая дымовая завеса в стиле Firewatch/PEAK (матовые белые облачка шерсти!)
	var puff_mat := StandardMaterial3D.new()
	puff_mat.albedo_color = Color(0.96, 0.93, 0.87, 0.92)
	puff_mat.roughness = 0.92
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var puff_mesh := SphereMesh.new()
	puff_mesh.radius = 0.52
	puff_mesh.height = 0.92
	puff_mesh.radial_segments = 14
	puff_mesh.rings = 8
	puff_mesh.material = puff_mat

	var cloud_root := Node3D.new()
	cloud_root.name = "WoolSmokeCloud"
	add_child(cloud_root)

	for i in range(18):
		var mi := MeshInstance3D.new()
		mi.mesh = puff_mesh
		var ang := TAU * float(i) / 18.0 + randf_range(-0.15, 0.15)
		var rad := randf_range(0.25, 1.65)
		mi.position = Vector3(cos(ang) * rad, randf_range(0.35, 1.35), sin(ang) * rad)
		var sc := randf_range(0.75, 1.55)
		mi.scale = Vector3.ONE * 0.1
		cloud_root.add_child(mi)
		_puffs.append(mi)
		_puff_dirs.append(Vector3(cos(ang) * 0.35, randf_range(0.12, 0.38), sin(ang) * 0.35) * sc)

		var ptw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ptw.tween_property(mi, "scale", Vector3.ONE * sc, randf_range(0.28, 0.55))


func _process(delta: float) -> void:
	_elapsed += delta
	for i in range(_puffs.size()):
		var mi := _puffs[i]
		if is_instance_valid(mi):
			if _elapsed < smoke_duration:
				mi.position += _puff_dirs[i] * delta * 0.45
				if _elapsed > smoke_duration - 1.8:
					var fade := maxf(0.01, (smoke_duration - _elapsed) / 1.8)
					mi.scale = mi.scale.lerp(Vector3.ONE * 0.05, (1.0 - fade) * delta * 3.0)
			else:
				mi.visible = false

	if _elapsed >= decoy_lifetime:
		queue_free()
