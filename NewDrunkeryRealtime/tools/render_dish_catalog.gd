extends SceneTree

const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
const OUT: String = "res://_artifact_work/dish_presentation/"

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var view := SubViewport.new()
	view.world_2d = World2D.new()
	view.size = Vector2i(1400, 1140)
	view.size.y = 1280
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var bg := ColorRect.new()
	bg.color = Color("34413f")
	bg.size = Vector2(view.size)
	view.add_child(bg)
	var ids: Array[StringName] = []
	for id: StringName in Items.DISH_IDS:
		if not Items.is_drink(id):
			ids.append(id)
	for i: int in range(ids.size()):
		var at := Vector2(100 + (i % 7) * 200, 90 + (i / 7) * 205)
		var sprite := Sprite2D.new()
		sprite.texture = Items.get_world_item_texture(ids[i])
		sprite.position = at
		view.add_child(sprite)
		if OS.get_cmdline_user_args().has("--highlight"):
			preload("res://Scripts/Kitchen/DishPresentation.gd").apply(sprite, ids[i])
		var label := Label.new()
		label.text = Items.get_item_display_name(ids[i])
		label.position = at + Vector2(-96, 70)
		label.size.x = 192
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 19)
		view.add_child(label)
	for frame: int in range(4):
		await process_frame
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
	var suffix := "before" if OS.get_cmdline_user_args().has("--before") else "after"
	print("DISH CATALOG: ", view.get_texture().get_image().save_png(OUT + "catalog_" + suffix + ".png"))
	quit()
