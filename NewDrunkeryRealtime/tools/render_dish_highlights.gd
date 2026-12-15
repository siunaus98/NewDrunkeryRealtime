extends SceneTree

const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const View = preload("res://Scripts/Kitchen/DishPresentation.gd")
const OUT: String = "res://_artifact_work/dish_presentation/"

func _initialize() -> void:
	call_deferred("run")

func label_at(parent: Node, text_value: String, point: Vector2, font_size: int = 20) -> void:
	var label := Label.new()
	label.text = text_value
	label.position = point
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var view := SubViewport.new()
	view.world_2d = World2D.new()
	view.size = Vector2i(1440, 840)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var bg := ColorRect.new()
	bg.color = Color("35423f")
	bg.size = Vector2(view.size)
	view.add_child(bg)
	label_at(view, "FINISHED DISHES / WHITE - BLUE - PURPLE - GOLD", Vector2(32, 20), 25)
	var ids: Array[StringName] = [Items.DISH_RED_ROLL_ID, Items.DISH_HARE_SKEWER_ID, Items.DISH_SPICED_LAMB_ID, Items.DISH_MONITOR_ROYAL_BANQUET_ID]
	var featured: Array[Sprite2D] = []
	for i: int in range(4):
		var station: Node2D = load("res://Scenes/Restaurant/assembly_station.tscn").instantiate()
		station.scale = Vector2.ONE * 0.32
		station.position = Vector2(180 + i * 360, 220)
		view.add_child(station)
		station.set_process(false)
		station.stored_items.assign([{"item_id": ids[i]}])
		station._update_item_visual()
		station._apply_front_sorting()
		featured.append(station.item_sprites.get_child(0))
		label_at(view, "TIER %d / %s" % [i + 1, Items.get_item_display_name(ids[i])], Vector2(30 + i * 360, 360))
		var dish := Sprite2D.new()
		dish.texture = Items.get_world_item_texture(ids[i], {"uses_plate": true})
		dish.scale = Vector2.ONE * 0.9
		dish.position = Vector2(180 + i * 360, 470)
		View.apply(dish, ids[i])
		view.add_child(dish)
		var actual := Sprite2D.new()
		actual.texture = dish.texture
		actual.scale = Vector2.ONE * 0.56 * 0.72
		actual.position = Vector2(180 + i * 360, 620)
		View.apply(actual, ids[i])
		view.add_child(actual)
		label_at(view, "GAME SCALE", Vector2(125 + i * 360, 682), 17)
	label_at(view, "Ingredients keep their maturity badges; only completed dishes receive tier halos.", Vector2(140, 770), 23)
	await capture(view, "dish_highlights.png")
	for i: int in range(4):
		View.celebrate(featured[i], ids[i])
	await create_timer(0.13).timeout
	await capture(view, "dish_completion.png")
	await create_timer(1.2).timeout
	var remaining: int = 0
	for sprite: Sprite2D in featured:
		if sprite.has_node("DishCompletionSparkles"):
			remaining += 1
	print("DISH RENDER: remaining emitters after completion=", remaining)
	view.queue_free()
	await process_frame
	quit(0 if remaining == 0 else 1)

func capture(view: SubViewport, file_name: String) -> void:
	for frame: int in range(4):
		await process_frame
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
	print("DISH RENDER ", file_name, ": ", view.get_texture().get_image().save_png(OUT + file_name))
