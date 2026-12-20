extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Catalog = preload("res://Scripts/UI/CodexCatalog.gd")
const Context = preload("res://Scripts/Core/LevelContext.gd")
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child in node.get_children(): stop(child)

func run() -> void:
	var seen := {}
	for category: Dictionary in Catalog.get_dish_subcategories():
		var last := 0
		var entries := Catalog.get_dish_entries(category.id)
		check(not entries.is_empty(), "Every dish tab contains entries")
		for entry: Dictionary in entries:
			check(not seen.has(entry.id), "Each dish belongs to exactly one codex tab")
			seen[entry.id] = true
			check(Items.is_boss_dish(entry.id) == (category.id == &"boss"), "BOSS dishes are isolated from ordinary mains")
			var tier := Items.get_dish_difficulty(entry.id)
			check(tier >= last, "Every category is sorted beginner, medium, advanced")
			last = tier
	check(seen.size() == Items.get_all_dish_ids().size(), "No codex dish is lost")
	check(Catalog.get_dish_entries(&"boss").size() == 4, "Four BOSS dishes have a separate tab")
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	paused = false
	stop(main)
	main.get_node("LevelFlowController").run_context.state = Context.LevelState.PREPARE_PHASE
	var station: Node2D = main.get_node("AssemblyStation")
	var actor: Node2D = main.get_node("Player")
	var codex: Node = load("res://Scripts/UI/CodexController.gd").new()
	main.add_child(codex)
	codex._show_category(&"dishes")
	codex._show_dish_category(&"boss")
	check(codex.item_buttons.size() == 4, "BOSS tab creates four real UI entries")
	for dish: Dictionary in Catalog.get_dish_entries(&"boss"):
		var recipe: Array = Items.get_recipe_for_dish(dish.id)
		var kinds := {}
		var boss_count := 0
		for entry: Dictionary in recipe:
			kinds[entry.item_id] = true
			boss_count += int(entry.count) if Items.is_boss_ingredient(entry.item_id) else 0
		check(recipe.size() == 5 and kinds.size() == 5 and boss_count == 1, "BOSS recipe needs five distinct ingredients with exactly one BOSS ingredient")
		# Exercise both insertion orders via the same J/K handlers used by players.
		for boss_first in [true, false]:
			station.reset_state()
			actor.clear_held_item()
			var ordered: Array = recipe.duplicate(true)
			if not boss_first: ordered.reverse()
			for entry: Dictionary in ordered:
				check(actor.pick_up_item(entry.item_id, Items.get_item_texture(entry.item_id), entry.process_state), "Player holds recipe component")
				actor.interaction_controller._set_current_interaction_target(station)
				actor._handle_pickup_drop()
				check(not actor.is_holding_item(), "J deposits component into station")
				var positions: Array[Vector2] = []
				for i in range(station.stored_items.size()):
					var sprite: Sprite2D = station.item_sprites.get_child(i)
					check(not positions.has(sprite.global_position), "No material sprites overlap")
					positions.append(sprite.global_position)
					if Items.is_boss_ingredient(station.stored_items[i].item_id):
						check(sprite.global_position.is_equal_approx(station.to_global(station.visual_local_position(station.FINISHED_DISH_CENTER))), "BOSS ingredient is displayed in the finished-dish bay")
			check(station.stored_items.size() == 5, "All five inputs fit")
			# Net sixth input rejection must preserve station and held object.
			actor.pick_up_item(Items.RICE_ID, Items.get_item_texture(Items.RICE_ID), Items.PROCESS_STATE_CUT)
			check(not station.receive_item_from_player(actor) and station.stored_items.size() == 5 and actor.is_holding_item(), "Full station rejects extras without losing items")
			actor.clear_held_item()
			actor.interaction_controller._set_current_interaction_target(station)
			actor._handle_interact()
			check(station.stored_items.size() == 1 and station.stored_items[0].item_id == dish.id, "K assembles the real five-input BOSS dish")
			var output: Sprite2D = station.item_sprites.get_child(0)
			check(output.global_position.is_equal_approx(station.to_global(station.visual_local_position(station.FINISHED_DISH_CENTER))), "Finished dish replaces BOSS ingredient in the central bay")
			actor.global_position = output.global_position - actor.interaction_origin_offset
			check(station.take_item_to_player(actor) and actor.get_held_item_id() == dish.id and station.clean_plates == 2, "BOSS dish can be collected with a stored plate")
	station.reset_state()
	actor.clear_held_item()
	for i in range(4):
		actor.pick_up_item(Items.RICE_ID, Items.get_item_texture(Items.RICE_ID), Items.PROCESS_STATE_CUT)
		check(station.receive_item_from_player(actor), "Four ordinary materials fit side wells")
	actor.pick_up_item(Items.EGG_ID, Items.get_item_texture(Items.EGG_ID), Items.PROCESS_STATE_CUT)
	check(not station.receive_item_from_player(actor) and station.stored_items.size() == 4 and actor.is_holding_item(), "Fifth ordinary material cannot stack invisibly onto a side well")
	actor.clear_held_item()
	actor.pick_up_item(Items.PLATE_ID, Items.get_item_texture(Items.PLATE_ID))
	check(station.receive_item_from_player(actor) and station.clean_plates == 4, "Plate shelf is independent from full material bays")
	# Picking the central BOSS ingredient leaves all four side slots usable.
	actor.pick_up_item(Items.SANDWORM_CORE_ID, Items.get_item_texture(Items.SANDWORM_CORE_ID), Items.PROCESS_STATE_ROAST_MEDIUM)
	check(station.receive_item_from_player(actor), "BOSS ingredient fills central bay after side wells")
	var center: Vector2 = station.to_global(station.visual_local_position(station.FINISHED_DISH_CENTER))
	actor.global_position = center - actor.interaction_origin_offset
	check(station.take_item_to_player(actor) and actor.get_held_item_id() == Items.SANDWORM_CORE_ID, "Central BOSS ingredient is individually retrievable")
	check(station.stored_items.size() == 4, "Retrieving BOSS ingredient preserves the four side materials")
	station.reset_state()
	actor.clear_held_item()
	actor.pick_up_item(Items.DRINK_GOLD_ALE_ID, Items.get_item_texture(Items.DRINK_GOLD_ALE_ID))
	check(station.receive_item_from_player(actor), "Basic wine can be inserted as a recipe component")
	check(station.item_sprites.get_child(0).global_position.is_equal_approx(station.to_global(station.visual_local_position(station.SLOT_CENTERS[0]))), "A single basic wine occupies a side bay rather than the BOSS or finished-dish bay")
	station.reset_state()
	actor.pick_up_item(Items.PLATE_ID, Items.get_item_texture(Items.PLATE_ID))
	var plate_inputs: Array[Dictionary] = []
	for entry: Dictionary in Items.get_recipe_for_dish(Items.DISH_SANDWORM_ROYAL_HEAT_PLATE_ID):
		plate_inputs.append({"item_id": entry.item_id, "process_state": entry.process_state})
	actor.set_held_item_payload({"items": plate_inputs})
	check(station.interact_with_player(actor) and station.stored_items.size() == 5 and actor.get_held_item_payload().items.is_empty(), "A transport plate atomically unloads four ordinary inputs and one BOSS ingredient")
	actor.clear_held_item()
	actor.pick_up_item(Items.SCORPION_CLAW_ID, Items.get_item_texture(Items.SCORPION_CLAW_ID))
	check(not station.receive_item_from_player(actor) and actor.get_held_item_id() == Items.SCORPION_CLAW_ID, "A second BOSS ingredient cannot overlap the occupied central bay")
	main.queue_free()
	await process_frame
	print("BOSS ASSEMBLY REVISION: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
