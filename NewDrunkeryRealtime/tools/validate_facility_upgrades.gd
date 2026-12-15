extends SceneTree

const Defs = preload("res://Scripts/Progression/FacilityUpgradeDefs.gd")
const Blessings = preload("res://Scripts/Progression/BlessingDefs.gd")
const Progression = preload("res://Scripts/Core/RunProgressionState.gd")
var failures: Array[String] = []
var checks := 0
var main: Node

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)

func run() -> void:
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	var flow: Node = main.get_node("LevelFlowController")
	var shop: Node = flow.night_shop_controller
	var state: Progression = Progression.new()
	state.reset(3000)
	shop.progression_state = state
	flow.progression_state = state
	shop.set_scene_refs(main.get_node("Player"), main.get_node("StorageManager"))
	shop._rebuild_merchant_shop_items()
	check(_find(_items(shop, &"upgrades"), &"facility_upgrade_forklift_speed").is_empty(), "Outdoor upgrades are hidden until buying the forklift")
	state.increment_stat_purchase_count(&"facility_conveyor")
	state.increment_stat_purchase_count(&"facility_lamp")
	state.increment_stat_purchase_count(&"facility_fire_furnace")
	shop._rebuild_merchant_shop_items()
	var upgrades: Array[Dictionary] = _items(shop, &"upgrades")
	check(upgrades.size() == 12, "Upgrade category shows the initial stations and owned facilities")
	check(_find(upgrades, &"facility_upgrade_conveyor_auto").cost == 180, "Conveyor automation uses table price")
	check(_find(upgrades, &"facility_upgrade_lamp_power").cost == 120, "Lamp upgrade uses table price")
	check(_items(shop, &"kitchen").is_empty(), "Legacy kitchen category is removed")
	shop.selected_shop_category_index = 1
	shop._refresh_shop_item_list()
	check(shop.shop_section_grids.size() == 6, "Upgrade page groups cards by owned facility")
	for id: StringName in [&"blessing_103", &"blessing_104", &"blessing_105", &"blessing_106", &"blessing_107", &"blessing_108"]:
		check(Blessings.get_definition(id).is_empty(), "Removed generic facility blessing %s" % id)
	check(not Blessings.get_definition(&"blessing_125").is_empty(), "Character-specific facility blessing is retained")
	var legacy: Progression = Progression.new()
	legacy.apply_snapshot({"owned_blessings": {&"blessing_103": true}, "shop_stat_purchase_counts": {&"kitchen_station_speed": 3}})
	check(legacy.owned_shop_blessings.is_empty(), "Removed generic blessings are cleaned from old snapshots")
	check(legacy.get_stat_purchase_count(&"kitchen_station_speed") == 0, "Legacy kitchen upgrade purchases are retired")
	shop.set_kitchen_upgrade_callback(Callable(flow, "purchase_kitchen_upgrade"))
	check(shop._purchase_kitchen_upgrade(_find(upgrades, &"facility_upgrade_conveyor_auto")), "Upgrade purchases through the progression callback")
	var restored: Progression = Progression.new()
	restored.apply_snapshot(state.get_snapshot())
	check(Defs.count(restored, &"conveyor_auto") == 1, "Facility upgrades survive progression snapshots")
	check(Defs.has(main.get_node("Player"), &"conveyor_auto"), "Purchased upgrade is available to runtime facility queries")
	check(not shop._purchase_kitchen_upgrade(_find(upgrades, &"facility_upgrade_conveyor_auto")), "One-time facility upgrades cannot be bought twice")
	check(shop._purchase_kitchen_upgrade(_find(upgrades, &"facility_upgrade_portal_speed")) == false, "Unowned portal upgrades cannot be purchased")
	state.increment_stat_purchase_count(&"facility_roast_station")
	shop._rebuild_merchant_shop_items()
	upgrades = _items(shop, &"upgrades")
	var capacity: Dictionary = _find(upgrades, &"facility_upgrade_magic_capacity")
	check(shop._purchase_kitchen_upgrade(capacity), "Repeatable statue capacity upgrade can be purchased")
	shop._rebuild_merchant_shop_items()
	check(_find(_items(shop, &"upgrades"), &"facility_upgrade_magic_capacity").cost == 200, "Statue repeat price increases by its table increment")
	for node: Node in shop.get_children():
		if node != null and node.is_queued_for_deletion(): continue
	main.queue_free()
	await process_frame
	print("FACILITY UPGRADES: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func _items(shop: Node, category: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: Dictionary in shop.merchant_shop_items:
		if item.get("category", &"") == category:
			result.append(item)
	return result

func _find(items: Array[Dictionary], id: StringName) -> Dictionary:
	for item: Dictionary in items:
		if item.get("id", &"") == id: return item
	return {}
