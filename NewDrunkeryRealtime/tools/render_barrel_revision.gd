extends SceneTree

const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const OUT := "res://_artifact_work/barrel_revision/"

func _initialize() -> void:
	call_deferred("run")

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	if node is CanvasLayer: node.hide()
	for child in node.get_children(): stop(child)

func save(view: SubViewport, filename: String) -> void:
	for frame in range(5): await process_frame
	RenderingServer.force_draw(false)
	await RenderingServer.frame_post_draw
	var result := view.get_texture().get_image().save_png(OUT + filename)
	print(filename, " render result=", result)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var view := SubViewport.new()
	view.size = Vector2i(1120, 360)
	view.world_2d = World2D.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var bg := ColorRect.new()
	bg.size = Vector2(view.size)
	bg.color = Color("403d38")
	view.add_child(bg)
	for i in range(4):
		var barrel: Node2D = load("res://Scenes/Restaurant/fixed_barrel_blocker.tscn").instantiate()
		barrel.position = Vector2(140 + i * 280, 158)
		barrel.scale = Vector2.ONE * 1.7
		view.add_child(barrel)
		barrel.set_process(false)
		if i > 0:
			barrel.current_drink_item_id = Items.DRINK_OASIS_WINE_ID
			barrel.queued_fill_count = 1 if i == 1 else 0
			barrel.fill_progress = barrel.fill_duration * 0.55 if i == 1 else 0.0
			barrel.serving_count = 2 if i > 1 else 0
			barrel._process(0)
		if i == 3: barrel.set_pickup_drop_highlight(true)
		var label := Label.new()
		label.text = ["EMPTY", "BREWING", "READY / 2 SERVINGS", "FOCUSED"][i]
		label.position = Vector2(i * 280 + 40, 290)
		label.add_theme_font_size_override("font_size", 22)
		view.add_child(label)
	await save(view, "barrel_states.png")
	view.queue_free()
	await process_frame
	view = SubViewport.new()
	view.size = Vector2i(1280, 800)
	view.world_2d = World2D.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	view.add_child(main)
	await process_frame
	paused = false
	stop(main)
	var camera: Camera2D = main.get_node("Camera2D")
	camera.position = Vector2(1952, 1184)
	camera.zoom = Vector2.ONE * 0.72
	camera.position_smoothing_enabled = false
	camera.reset_smoothing()
	camera.force_update_scroll()
	await save(view, "barrel_kitchen.png")
	view.queue_free()
	await process_frame
	quit()
