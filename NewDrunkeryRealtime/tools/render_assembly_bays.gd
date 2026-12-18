extends SceneTree

const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const OUT: String = "res://_artifact_work/assembly_bays/"

func _initialize() -> void:
	call_deferred("run")

func label_at(parent: Node, text_value: String, point: Vector2) -> void:
	var label := Label.new()
	label.text = text_value
	label.position = point
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", Color("f5ead4"))
	parent.add_child(label)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var view := SubViewport.new()
	view.world_2d = World2D.new()
	view.size = Vector2i(1320, 720)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var bg := ColorRect.new()
	bg.color = Color("403d38")
	bg.size = Vector2(view.size)
	view.add_child(bg)
	var samples: Array[Dictionary] = [
		{"item_id": Items.MEAT_RED_ID, "process_state": Items.PROCESS_STATE_ROAST_WELL},
		{"item_id": Items.VEG_ROOT_ID, "process_state": Items.PROCESS_STATE_CUT},
		{"item_id": Items.EGG_ID, "process_state": &""},
		{"item_id": Items.VEG_LEAF_ID, "process_state": Items.PROCESS_STATE_CUT}
	]
	if OS.get_cmdline_user_args().has("--maturity"):
		var states: Array[StringName] = [Items.PROCESS_STATE_ROAST_RARE, Items.PROCESS_STATE_ROAST_MEDIUM, Items.PROCESS_STATE_ROAST_WELL, Items.PROCESS_STATE_GRIND_COARSE, Items.PROCESS_STATE_GRIND_FINE, Items.PROCESS_STATE_CUT]
		for i: int in range(4):
			samples[i] = {"item_id": Items.MEAT_RED_ID if i < 3 else Items.RICE_ID, "process_state": states[i]}
	label_at(view, "ASSEMBLY / FOUR PREP BAYS + CENTRAL DISH/BOSS BAY", Vector2(32, 18))
	var stations: Array[Node2D] = []
	for i: int in range(3):
		var station: Node2D = load("res://Scenes/Restaurant/assembly_station.tscn").instantiate()
		station.position = Vector2(220 + i * 440, 225)
		station.scale = Vector2.ONE * 0.52
		view.add_child(station)
		station.set_process(false)
		var count: int = [0, 3, 4][i]
		station.stored_items.assign(samples.slice(0, count))
		if i == 2 and OS.get_cmdline_user_args().has("--boss"):
			station.stored_items.append({"item_id": Items.SANDWORM_CORE_ID, "process_state": Items.PROCESS_STATE_ROAST_MEDIUM})
		if i == 0 and OS.get_cmdline_user_args().has("--plates"):
			station.stored_items.assign([{"item_id": Items.DISH_CRISP_PLATE_ID, "payload": {}}])
			station.clean_plates = 3
		station._update_item_visual()
		station._apply_front_sorting()
		stations.append(station)
		var caption: String = ["EMPTY", "THREE INGREDIENTS", "FOUR INGREDIENTS"][i]
		if i == 0 and OS.get_cmdline_user_args().has("--plates"): caption = "FINISHED DISH + STORED PLATES"
		if i == 2 and OS.get_cmdline_user_args().has("--boss"): caption = "FOUR INGREDIENTS + BOSS CORE"
		label_at(view, caption, Vector2(45 + i * 440, 390))
	# Second row shows the actual station at normal game camera scale.
	label_at(view, "GAME SCALE", Vector2(32, 455))
	var zoom_root := Node2D.new()
	zoom_root.position = Vector2(660, 548)
	view.add_child(zoom_root)
	var small: Node2D = load("res://Scenes/Restaurant/assembly_station.tscn").instantiate()
	small.scale = Vector2.ONE * 0.52
	zoom_root.add_child(small)
	small.set_process(false)
	small.stored_items.assign(samples)
	small._update_item_visual()
	small._apply_back_sorting()
	zoom_root.scale = Vector2.ONE * 0.72
	for frame: int in range(5):
		await process_frame
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
	var filename: String = "assembly_maturity.png" if OS.get_cmdline_user_args().has("--maturity") else "assembly_bays.png"
	var result: Error = view.get_texture().get_image().save_png(OUT + filename)
	print("Assembly render result=", result)
	view.queue_free()
	await process_frame
	await render_kitchen(samples)
	quit(result)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	if node is CanvasLayer:
		node.hide()
	for child: Node in node.get_children():
		stop_ticks(child)

func render_kitchen(samples: Array[Dictionary]) -> void:
	var view := SubViewport.new()
	view.world_2d = World2D.new()
	view.size = Vector2i(1280, 800)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	view.add_child(main)
	await process_frame
	paused = false
	stop_ticks(main)
	var station: Node2D = main.get_node("AssemblyStation")
	station.stored_items.assign(samples)
	station._update_item_visual()
	station._apply_back_sorting() if OS.get_cmdline_user_args().has("--behind") else station._apply_front_sorting()
	var actor: Node2D = main.get_node("Player")
	actor.position = station.position + Vector2(0, 145)
	if OS.get_cmdline_user_args().has("--behind"):
		actor.position = station.position + Vector2(0, -155)
	actor.clear_held_item()
	var camera: Camera2D = main.get_node("Camera2D")
	camera.position = station.position + Vector2(-150, -70)
	camera.zoom = Vector2.ONE * 0.72
	camera.position_smoothing_enabled = false
	camera.reset_smoothing()
	camera.force_update_scroll()
	for frame: int in range(5):
		await process_frame
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
	var file_name: String = "assembly_kitchen_behind.png" if OS.get_cmdline_user_args().has("--behind") else "assembly_kitchen.png"
	print("Assembly kitchen render result=", view.get_texture().get_image().save_png(OUT + file_name))
	view.queue_free()
	await process_frame
