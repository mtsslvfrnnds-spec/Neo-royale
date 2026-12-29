extends Node

var _step := 0
var _frame := 0
var _scene: Node = null

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/workspace/neo-royale-godot/previews")
	if has_node("/root/GraphicsSettings"):
		var gs := get_node("/root/GraphicsSettings")
		gs.apply_preset("Baixo", false, false)
		gs.set_option("show_fps", true, false, false)
	_load_lobby()

func _load_lobby() -> void:
	_step = 1
	_frame = 0
	var ps: PackedScene = load("res://scenes/lobby/lobby.tscn")
	_scene = ps.instantiate()
	add_child(_scene)

func _load_arena() -> void:
	_step = 2
	_frame = 0
	if is_instance_valid(_scene):
		_scene.queue_free()
		_scene = null
	var ps: PackedScene = load("res://scenes/arena/ilha_verde.tscn")
	_scene = ps.instantiate()
	add_child(_scene)
	if has_node("/root/GraphicsSettings"):
		get_node("/root/GraphicsSettings").apply_to_scene(_scene)
	# Force grounded camera view on Ilha Verde so we inspect terrain + trees + HUD + FPS counter
	if _scene.has_method("force_ground_spawn_for_preview"):
		_scene.call("force_ground_spawn_for_preview")
	else:
		var ds := _scene.get_node_or_null("DropShipSystem")
		if ds != null and ds.has_method("skip_to_ground"):
			ds.call("skip_to_ground")

func _process(_delta: float) -> void:
	_frame += 1
	if _step == 1 and _frame == 18:
		var img := get_viewport().get_texture().get_image()
		img.save_png("/workspace/neo-royale-godot/previews/v3_lobby_preview.png")
		print("SAVED v3_lobby_preview.png")
		_load_arena()
	elif _step == 2 and _frame == 25:
		var img := get_viewport().get_texture().get_image()
		img.save_png("/workspace/neo-royale-godot/previews/v3_arena_optimized.png")
		print("SAVED v3_arena_optimized.png")
		if is_instance_valid(_scene):
			_scene.queue_free()
		if has_node("/root/SoundManager"):
			get_node("/root/SoundManager").shutdown_audio()
		get_tree().quit(0)
