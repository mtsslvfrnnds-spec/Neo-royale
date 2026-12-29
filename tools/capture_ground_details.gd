extends Node

# Captura temporária de look-dev do chão da Ilha Verde (não altera cenas do jogo).
const OUT := "/workspace/neo-royale-godot/previews/ilha_verde_ground_details_preview.png"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/workspace/neo-royale-godot/previews")
	var ps := load("res://scenes/arena/ilha_verde.tscn") as PackedScene
	var arena := ps.instantiate()
	add_child(arena)
	for _i in range(8):
		await get_tree().process_frame
	if arena.has_method("configure_visual_upgrade_preview"):
		arena.call("configure_visual_upgrade_preview")
	for _i in range(10):
		await get_tree().process_frame

	# Esconde HUD / UI para mostrar só o mapa
	for c in arena.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	for c in arena.find_children("*", "CanvasItem", true, false):
		if c is Control:
			(c as Control).visible = false

	var tx := float(OS.get_environment("GROUND_TX")) if OS.get_environment("GROUND_TX") != "" else -400.0
	var tz := float(OS.get_environment("GROUND_TZ")) if OS.get_environment("GROUND_TZ") != "" else -276.0
	var dist := float(OS.get_environment("GROUND_DIST")) if OS.get_environment("GROUND_DIST") != "" else 9.0
	var yaw := deg_to_rad(float(OS.get_environment("GROUND_YAW")) if OS.get_environment("GROUND_YAW") != "" else 35.0)
	var pitch := deg_to_rad(float(OS.get_environment("GROUND_PITCH")) if OS.get_environment("GROUND_PITCH") != "" else 32.0)

	var gy := 6.0
	var loot := arena.get_node_or_null("LootSystem")
	if loot != null and loot.has_method("get_terrain_height"):
		gy = float(loot.call("get_terrain_height", tx, tz))
	var target := Vector3(tx, gy + 0.2, tz)
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 3000.0
	add_child(cam)
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.global_position = target + offset
	cam.look_at(target, Vector3.UP)
	cam.make_current()
	print("CAM target=", target, " cam=", cam.global_position)
	for _i in range(12):
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var out := OS.get_environment("GROUND_OUT") if OS.get_environment("GROUND_OUT") != "" else OUT
	img.save_png(out)
	print("SAVED: ", out, " ", img.get_width(), "x", img.get_height())
	get_tree().quit(0)
