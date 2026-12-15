extends SceneTree

const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")
var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	paused = false
	stop_ticks(main)
	var station: Node2D = main.get_node("AssemblyStation")
	var actor: Node2D = main.get_node("Player")
	var geometry = preload("res://Scripts/Facilities/FacilityGeometry.gd")
	geometry.refresh_footprint(station)
	check(station.get_layout_footprint() == Vector2i(4, 3), "Assembly uses four by three grid footprint")
	check(station.get_node("WalkFootprint/Shape").shape.size == Vector2(508, 364), "Movement collision matches enlarged footprint with upper inset")
	check(station.get_node("CollisionShape2D").shape.size == Vector2(900, 520), "Authored collision remains unchanged")
	check(station.get_node("ItemBlocker/CollisionShape2D").shape.size == Vector2(860, 480), "Item blocker remains unchanged")
	check(station.interaction_area_center == Vector2(0, -100) and station.interaction_area_size == Vector2(900, 400) and station.pickup_distance == 210.0, "Interaction geometry and distance remain unchanged")
	# Use alpha bounds from the real SVG texture, not its transparent square.
	var assembly_image: Image = station.top_sprite.texture.get_image()
	var used_art: Rect2i = assembly_image.get_used_rect()
	var bottom_row: float = float(used_art.end.y) - 512.0
	check(is_equal_approx(station.visual_local_position(Vector2(0, bottom_row)).y, bottom_row * 0.91 - 80.0), "Further compression keeps the previous bottom edge fixed")
	var old_top: float = (float(used_art.position.y) - 512.0) * 0.91 - 80.0
	var retraction: float = (station.visual_local_position(Vector2(0, used_art.position.y - 512)).y - old_top) * 0.4
	check(retraction >= 29.0 and retraction <= 34.0, "Top edge retracts about a quarter cell from the oversized version")
	var sink: Node2D = main.get_node("PlateSink")
	var sink_art: Sprite2D = sink.body_sprite
	var sink_image: Image = sink_art.texture.get_image()
	var overlaps: int = 0
	for y: int in range(used_art.position.y, used_art.end.y, 2):
		for x: int in range(used_art.position.x, used_art.end.x, 2):
			if assembly_image.get_pixel(x, y).a < 0.5:
				continue
			var world_point: Vector2 = station.to_global(station.visual_local_position(Vector2(x, y) - Vector2(512, 512)))
			var pixel := Vector2i(sink_art.to_local(world_point) + Vector2(sink_image.get_size()) * 0.5)
			if pixel.x >= 0 and pixel.y >= 0 and pixel.x < sink_image.get_width() and pixel.y < sink_image.get_height() and sink_image.get_pixelv(pixel).a >= 0.5:
				overlaps += 1
	check(overlaps == 0, "Opaque assembly art cannot cover neighboring dishwashing art even when drawn in front: %d overlaps" % overlaps)
	var expected: Array[Vector2] = [Vector2(54, 74), Vector2(54, 168), Vector2(202, 74), Vector2(202, 168)]
	var art: String = FileAccess.get_file_as_string("res://ArtResource/Cooker/assembly_station.svg")
	check(art.count("<use href=\"#bay\"") == 4, "Artwork contains exactly four side bays")
	check(art.contains("id=\"finished-bay\""), "Artwork has a central finished-dish and BOSS ingredient bay")
	var finished_rect := Rect2(Vector2(-54.4, -57.6), Vector2(108.8, 115.2))
	finished_rect.position.y *= station.ART_VERTICAL_SCALE
	finished_rect.size.y *= station.ART_VERTICAL_SCALE
	for point: Vector2 in expected:
		var offset: Vector2 = station.visual_local_position((point - Vector2(128, 128)) * 4.0) * 0.4
		var prep_size := Vector2(76.8, 76.8 * station.ART_VERTICAL_SCALE)
		var prep_rect := Rect2(offset - prep_size * 0.5, prep_size)
		var finished_world := Rect2(station.visual_local_position(station.FINISHED_DISH_CENTER) * 0.4 + finished_rect.position, finished_rect.size)
		check(not prep_rect.intersects(finished_world), "Prep food interior does not overlap finished bay")
		for other: Vector2 in expected:
			if point == other:
				continue
			var delta := (point - other) * Vector2(1.6, 1.6 * station.ART_VERTICAL_SCALE)
			check(delta.length() >= 68.0, "Prep bay rows leave room for ingredient and maturity badge")
	check(station.max_items == 5, "Capacity is four side ingredients plus one BOSS ingredient")
	actor.clear_held_item()
	station.reset_state()
	for i: int in range(4):
		var id: StringName = Items.INGREDIENT_IDS[i]
		actor.pick_up_item(id, Items.get_item_texture(id), Items.PROCESS_STATE_CUT)
		check(station.receive_item_from_player(actor), "Ingredient transfers into bay %d" % i)
		check(station.item_sprites.get_child_count() == i + 1, "Rebuild has no deferred duplicate sprites")
		for j: int in range(i + 1):
			var point: Vector2 = (expected[j] - Vector2(128, 128)) * 4.0
			check(art.contains("<use href=\"#bay\" x=\"%d\" y=\"%d\"/>" % [expected[j].x, expected[j].y]), "Bay centre matches SVG source")
			var sprite: Sprite2D = station.item_sprites.get_child(j)
			check(sprite.global_position.is_equal_approx(station.to_global(station.visual_local_position(point))), "Food stays at its fixed SVG bay centre for count %d" % (i + 1))
			check(sprite.material == station.ingredient_material, "All food shares the contrast shader")
	for id: StringName in Items.INGREDIENT_IDS + Items.DISH_IDS + [Items.SEASONING_BOX_ID, Items.TRASH_ID]:
		for plated: bool in [false, true]:
			var texture: Texture2D = Items.get_world_item_texture(id, {"uses_plate": plated})
			if texture == null:
				continue
			var used: Rect2 = Rect2(texture.get_image().get_used_rect())
			var half_texture := Vector2(texture.get_size()) * 0.5
			var food_scale: float = 0.56 * station.FOOD_VISUAL_SCALE
			var visible_rect := Rect2((used.position - half_texture) * food_scale, used.size * food_scale).grow(3.0 * food_scale)
			# SVG interior: +/-24 viewBox units, at 1.6 world px/unit.
			var interior := Rect2(-38.4, -38.4 * station.ART_VERTICAL_SCALE, 76.8, 76.8 * station.ART_VERTICAL_SCALE)
			check(interior.encloses(visible_rect), "Visible food and outline fit inside the tray: %s plated=%s (%s)" % [id, plated, visible_rect])
			if Items.is_dish(id):
				var finished_scale: float = 0.7 * station.FOOD_VISUAL_SCALE
				var finished_food := Rect2((used.position - half_texture) * finished_scale, used.size * finished_scale).grow(10.0 * finished_scale)
				check(finished_rect.encloses(finished_food), "Enlarged finished food and stronger halo fit central bay: %s" % id)
	var marks: Array[StringName] = [Items.PROCESS_STATE_ROAST_WELL, Items.PROCESS_STATE_BURNT, Items.PROCESS_STATE_GRIND_FINE]
	for state: StringName in marks:
		station.stored_items.assign([{"item_id": Items.MEAT_RED_ID, "process_state": state}])
		station._update_item_visual()
		var base: Color = station.item_sprites.get_child(0).self_modulate
		station.set_pickup_drop_highlight(true)
		check(station.item_sprites.get_child(0).self_modulate == base, "Focus preserves maturation color")
		station.set_pickup_drop_highlight(false)
	station.stored_items.assign([{"item_id": Items.INGREDIENT_IDS[0]}, {"item_id": Items.INGREDIENT_IDS[1]}, {"item_id": Items.INGREDIENT_IDS[2]}])
	station._update_item_visual()
	station.stored_items.remove_at(1)
	station._update_item_visual()
	check(station.item_sprites.get_child(1).global_position.is_equal_approx(station.to_global(station.visual_local_position(Vector2(-296, 160)))), "Removal compacts contents into physical bays")
	station._apply_back_sorting()
	check(station.item_layer.z_index > station.top_sprite.z_index, "Food renders above the worktop when player is behind")
	station.reset_state()
	check(station.item_sprites.get_child_count() == 0, "Reset empties all bay visuals")
	main.queue_free()
	await process_frame
	print("ASSEMBLY BAYS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
