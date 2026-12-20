extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Sources = preload("res://Scripts/Core/IngredientSourceDefs.gd")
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
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	paused = false
	stop(main)
	var flow: Node = main.get_node("LevelFlowController")
	flow.run_context.state = Context.LevelState.PREPARE_PHASE
	var actor: Node2D = main.get_node("Player")
	var assembly: Node2D = main.get_node("AssemblyStation")
	for id: StringName in Items.get_all_dish_ids():
		var tier := Items.get_dish_difficulty(id)
		if not Items.is_boss_dish(id) and tier <= 2:
			check(Sources.is_menu_recipe_available(id, 0 if tier == 1 else 2), "Recipe can be offered by its intended region checkpoint: " + String(id))
		if Items.is_barrel_drink(id): continue
		for off_maturity: bool in [false, true]:
			assembly.reset_state()
			actor.clear_held_item()
			var recipe: Array = Items.get_recipe_for_dish(id)
			for entry: Dictionary in recipe:
				var state: StringName = entry.process_state
				if off_maturity:
					if Items.get_process_family(state) == &"roast": state = Items.PROCESS_STATE_ROAST_RARE if state != Items.PROCESS_STATE_ROAST_RARE else Items.PROCESS_STATE_ROAST_WELL
					elif Items.get_process_family(state) == &"grind": state = Items.PROCESS_STATE_GRIND_FINE if state != Items.PROCESS_STATE_GRIND_FINE else Items.PROCESS_STATE_GRIND_COARSE
				for portion in range(int(entry.get("count", 1))):
					check(actor.pick_up_item(entry.item_id, Items.get_item_texture(entry.item_id), state), "Player receives component: " + String(id))
					actor.interaction_controller._set_current_interaction_target(assembly)
					actor._handle_pickup_drop()
					check(not actor.is_holding_item(), "J deposits component: " + String(id))
			actor.interaction_controller._set_current_interaction_target(assembly)
			actor._handle_interact()
			check(assembly.stored_items.size() == 1 and assembly.stored_items[0].item_id == id, "K produces intended dish with either canonical or alternate maturity: " + String(id))
			var output: Sprite2D = assembly.item_sprites.get_child(0)
			actor.global_position = output.global_position - actor.interaction_origin_offset
			check(assembly.take_item_to_player(actor) and actor.get_held_item_id() == id, "Finished dish is retrievable: " + String(id))
			check(not actor.get_held_item_recipe_signature().is_empty(), "Finished dish retains actual component signature: " + String(id))
			if not Items.is_drink(id): check(bool(actor.get_held_item_payload().get("uses_plate", false)), "Food takes a stored clean plate: " + String(id))
	main.queue_free()
	await process_frame
	print("RECIPE REGION ASSEMBLY: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
