extends "res://tools/validate_scarab_target_lifecycle.gd"

func _run() -> void:
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	_stop_ticks(main)
	paused = false
	controller = main.get_node("ScarabMechanismController")
	controller.configure_for_level({"map_mechanism_ids": [&"scarab"]})
	controller.start_business()
	controller.max_active_scarabs = 0
	controller.storage_manager.fill_test_stock(0)
	center = main.get_node("PrototypeMap").get_kitchen_zone_bounds().get_center()
	var victim := _scarab(center)
	victim.add_stolen_item(&"crisp_sprout")
	victim.add_stolen_item(&"sunny_berry")
	victim.receive_charged_hit(1)
	var return_effects := get_nodes_in_group("ingredient_return_flyouts").size()
	for frame in range(90): await _step()
	_check(controller.storage_manager.get_stock(&"crisp_sprout") == 1 and controller.storage_manager.get_stock(&"sunny_berry") == 1, "Defeat returns every stolen ingredient directly to inventory.")
	_check(get_nodes_in_group("loose_items").is_empty(), "Defeat does not create pushable ingredient piles.")
	_check(return_effects == 2, "Each returned ingredient type gets a flying return effect.")
	main.queue_free()
	await process_frame
	if failures.is_empty(): print("PASS: scarab defeat restores stolen ingredients to inventory with return effects.")
	quit(0 if failures.is_empty() else 1)
