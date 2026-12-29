extends SceneTree
func _init() -> void:
	var ps := load("res://assets/maps/ilha_verde_1600m.glb") as PackedScene
	var root := ps.instantiate()
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if String(m.name).begins_with("Galpao") or String(m.name).begins_with("Torre"):
			for s in m.mesh.get_surface_count():
				var mat := m.get_active_material(s)
				var info := ""
				if mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					info = "albedo=%s tex=%s vcol=%s metal=%.2f rough=%.2f" % [bm.albedo_color, bm.albedo_texture != null, bm.vertex_color_use_as_albedo, bm.metallic, bm.roughness]
				print(m.name, " | ", mat.resource_name if mat else "null", " | ", info)
	quit()
