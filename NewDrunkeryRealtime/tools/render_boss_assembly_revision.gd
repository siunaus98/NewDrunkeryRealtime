extends SceneTree

const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const OUT := "res://_artifact_work/boss_assembly_20261207/"

func _initialize() -> void:
	call_deferred("run")

func label_at(parent: Node, value: String, point: Vector2) -> void:
	var label := Label.new()
	label.text = value
	label.position = point
	label.add_theme_font_size_override("font_size", 25)
	label.add_theme_color_override("font_color", Color("f5ead4"))
	parent.add_child(label)

func save(view: SubViewport, filename: String) -> void:
	for frame in range(4):
		await process_frame
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
	check(view.get_texture().get_image().save_png(OUT + filename))

func check(error: Error) -> void:
	if error != OK: push_error("Could not save preview: %s" % error)

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var view := SubViewport.new()
	view.world_2d = World2D.new()
	view.size = Vector2i(1200, 900)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var bg := ColorRect.new()
	bg.color = Color("333a39")
	bg.size = Vector2(view.size)
	view.add_child(bg)
	label_at(view, "组合台 · 四个材料格 / 中央菜品与盘子", Vector2(40, 20))
	var names := ["空组合台", "普通高级料理 · 四种材料", "BOSS料理 · 五种材料", "制作完成 · 中央取菜"]
	for index in range(4):
		var station: Node2D = load("res://Scenes/Restaurant/assembly_station.tscn").instantiate()
		station.position = Vector2(300 + (index % 2) * 600, 260 + (index / 2) * 410)
		station.scale = Vector2.ONE * 0.5
		view.add_child(station)
		station.set_process(false)
		var dish: StringName = Items.DISH_SPICED_LAMB_ID if index == 1 else Items.DISH_SANDWORM_ROYAL_HEAT_PLATE_ID
		if index in [1, 2]:
			for entry: Dictionary in Items.get_recipe_for_dish(dish):
				station.stored_items.append({"item_id": entry.item_id, "process_state": entry.process_state})
		elif index == 3:
			station.stored_items.append({"item_id": dish})
		station._update_item_visual()
		station._apply_front_sorting()
		label_at(view, names[index], Vector2(110 + (index % 2) * 600, 410 + (index / 2) * 410))
	await save(view, "assembly_four_bays.png")
	view.queue_free()
	await process_frame
	var codex_view := SubViewport.new()
	codex_view.size = Vector2i(1600, 900)
	codex_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(codex_view)
	var codex: Node = load("res://Scripts/UI/CodexController.gd").new()
	codex_view.add_child(codex)
	codex.visible = true
	codex._show_category(&"dishes")
	codex._show_dish_category(&"boss")
	await save(codex_view, "codex_boss.png")
	codex._show_dish_category(&"main_dish")
	await save(codex_view, "codex_main_sorted.png")
	codex_view.queue_free()
	await process_frame
	print("Assembly and codex previews saved")
	quit()
