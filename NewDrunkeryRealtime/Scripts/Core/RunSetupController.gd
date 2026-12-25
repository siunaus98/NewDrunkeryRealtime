extends Node

const ItemDefinitions = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const MapMechanismDefs = preload("res://Scripts/Core/MapMechanismDefs.gd")
const LOOSE_ITEM_SCENE := preload("res://Scenes/Restaurant/loose_item.tscn")

var scene_root: Node
var player: Node
var storage_manager: Node
var battle_manager: Node
var station_nodes: Array[Node] = []
var initial_loot_slots: Array[Dictionary] = []
var starting_stock_initialized: bool = false

func set_scene_refs(
	new_scene_root: Node,
	new_player: Node,
	new_storage_manager: Node,
	new_battle_manager: Node,
	new_station_nodes: Array[Node] = []
) -> void:
	scene_root = new_scene_root
	player = new_player
	storage_manager = new_storage_manager
	battle_manager = new_battle_manager
	station_nodes = new_station_nodes

func cache_initial_loot_slots() -> void:
	if scene_root == null or not initial_loot_slots.is_empty():
		return

	for node in get_tree().get_nodes_in_group("loose_items"):
		if not is_instance_valid(node):
			continue
		var item_id: StringName = _extract_loose_item_id(node)
		var category: String = _get_slot_category_for_item(item_id)
		if category == "":
			continue
		initial_loot_slots.append({
			"position": node.global_position,
			"category": category
		})

func reset_for_selected_group(run_context: LevelContext) -> void:
	if run_context == null:
		return
	_clear_transient_magic_nets()
	_reset_player_state()
	_reset_storage_state()
	_reset_all_station_states()
	_respawn_loot_for_selected_group(run_context)

func reset_for_night(current_day_index: int, night_starting_stock_per_item: int) -> void:
	_clear_transient_magic_nets()
	_reset_player_state()
	_reset_all_station_states()
	if not starting_stock_initialized:
		_fill_night_starting_stock(current_day_index, night_starting_stock_per_item)
		starting_stock_initialized = true

func _clear_transient_magic_nets() -> void:
	# Magic nets are deliberately single-phase tools. Clear every supported
	# owner so a net cannot bypass the day boundary by being dropped, stored in
	# a transport facility, or left in flight.
	if not is_inside_tree():
		return
	if player != null and player.has_method("get_held_item_id") and player.get_held_item_id() == &"magic_net" and player.has_method("clear_held_item"):
		player.clear_held_item()
	for effect: Node in get_tree().get_nodes_in_group("facility_tool_effects"):
		if is_instance_valid(effect) and StringName(effect.get("kind")) == &"magic_net":
			effect.queue_free()
	for item: Node in get_tree().get_nodes_in_group("loose_items"):
		if is_instance_valid(item) and StringName(item.get("item_id")) == &"magic_net":
			item.queue_free()
	var nodes: Array[Node] = []
	for group in ["pickup_drop_targets", "new_facilities", "item_portals", "table_facilities", "storage_facilities", "assembly_stations"]:
		for node: Node in get_tree().get_nodes_in_group(group):
			if is_instance_valid(node) and not nodes.has(node):
				nodes.append(node)
	for node: Node in nodes:
		_strip_magic_net_from_node(node)

func _strip_magic_net_from_node(node: Node) -> void:
	var stored_value: Variant = node.get("stored")
	if stored_value is Dictionary and _is_magic_net_item(stored_value):
		node.set("stored", {})
	if node.get("has_item") == true and StringName(node.get("item_id")) == &"magic_net":
		node.set("has_item", false)
		node.set("item_id", ItemDefinitions.TEST_ITEM_ID)
		node.set("item_texture", null)
		node.set("item_process_state", ItemDefinitions.PROCESS_STATE_NONE)
		node.set("item_recipe_signature", "")
		node.set("item_payload", {})
	var transit_value: Variant = node.get("transit")
	if transit_value is Dictionary and _is_magic_net_item(transit_value):
		node.set("transit", {})
	var cargo_value: Variant = node.get("cargo")
	if cargo_value is Array:
		var filtered_cargo: Array[Dictionary] = []
		for item: Variant in cargo_value:
			if not _is_magic_net_item(item):
				filtered_cargo.append(item)
		if filtered_cargo.size() != cargo_value.size():
			node.set("cargo", filtered_cargo)
	var stored_items_value: Variant = node.get("stored_items")
	if stored_items_value is Array:
		var filtered_items: Array[Dictionary] = []
		for item: Variant in stored_items_value:
			if not _is_magic_net_item(item):
				filtered_items.append(item)
		if filtered_items.size() != stored_items_value.size():
			node.set("stored_items", filtered_items)

func _is_magic_net_item(item: Variant) -> bool:
	return item is Dictionary and StringName(item.get("item_id", &"")) == &"magic_net"

func build_progression_snapshot(run_context: LevelContext, current_day_index: int, progression_state: Object = null, advance_day: bool = true) -> Dictionary:
	if progression_state == null:
		return {
			"reputation": run_context.reputation_state.snapshot() if run_context != null else {},
			"gold": 0,
			"xp": 0,
			"level": 1,
			"xp_for_next_level": 20,
			"day_index": current_day_index,
			"blessing_points": 0,
			"blessing_refreshes": 3,
			"skill_refreshes": 3,
			"small_skill_variant": &"rush_order",
			"big_skill_variant": &"steady_pot",
			"pending_small_skill_upgrade": false,
			"pending_big_skill_upgrade": false,
			"seen_blessings": {},
			"owned_blessings": {},
			"forged_attributes": {},
			"map_mechanism_order": MapMechanismDefs.get_all_ids(),
			"menu_drink_ids": [
				ItemDefinitions.DRINK_OASIS_WINE_ID,
				ItemDefinitions.DRINK_GOLD_ALE_ID,
				ItemDefinitions.DRINK_QINGMEI_WINE_ID
			],
			"menu_non_drink_ids": [ItemDefinitions.DISH_CRISP_PLATE_ID, ItemDefinitions.DISH_WHITE_PLATE_ID],
			"menu_dish_ids": [
				ItemDefinitions.DRINK_OASIS_WINE_ID,
				ItemDefinitions.DRINK_GOLD_ALE_ID,
				ItemDefinitions.DRINK_QINGMEI_WINE_ID,
				ItemDefinitions.DISH_CRISP_PLATE_ID,
				ItemDefinitions.DISH_WHITE_PLATE_ID
			]
		}
	# Keep the authoritative snapshot schema in RunProgressionState. New state
	# must survive day transitions without duplicating every field here.
	var snapshot: Dictionary = progression_state.get_snapshot()
	if run_context != null: snapshot["reputation"] = run_context.reputation_state.snapshot()
	snapshot["day_index"] = current_day_index + 1 if run_context != null and advance_day else current_day_index
	return snapshot

func _reset_player_state() -> void:
	if player != null and player.has_meta("facility_vehicle"):
		var vehicle: Node = player.get_meta("facility_vehicle")
		if is_instance_valid(vehicle):
			vehicle._try_exit()
	if player != null and player.has_method("clear_held_item"):
		player.clear_held_item()
	if player != null and player.has_method("reset_temporary_state"):
		player.reset_temporary_state()

func _reset_station_state(station: Node) -> void:
	if station != null and station.has_method("reset_state"):
		station.reset_state()

func _reset_all_station_states() -> void:
	var all_stations: Array[Node] = station_nodes.duplicate()
	if not is_inside_tree():
		for station: Node in all_stations:
			_reset_station_state(station)
		return
	for group: String in ["kitchen_resettable", "cooking_stations", "new_facilities"]:
		for station: Node in get_tree().get_nodes_in_group(group):
			if not all_stations.has(station):
				all_stations.append(station)
	for station: Node in all_stations:
		_reset_station_state(station)
	# Resetting the rack also resets all circulating containers, once per phase.
	for item: Node in get_tree().get_nodes_in_group("loose_items"):
		if item.get("item_id") in [ItemDefinitions.PLATE_ID, ItemDefinitions.DIRTY_PLATE_ID, ItemDefinitions.SEASONING_BOX_ID]:
			item.queue_free()

func _reset_storage_state() -> void:
	if storage_manager == null:
		return

func _respawn_loot_for_selected_group(run_context: LevelContext) -> void:
	if scene_root == null:
		return

	for node in get_tree().get_nodes_in_group("loose_items"):
		if is_instance_valid(node):
			if bool(node.get("item_payload").get("persistent_purchase", false)):
				continue
			node.queue_free()

	var selected_order_group: Dictionary = run_context.selected_order_group
	var allowed_meats: Array = selected_order_group.get("allowed_meats", [])
	var allowed_veggies: Array = selected_order_group.get("allowed_veggies", [])

	for slot_index in range(initial_loot_slots.size()):
		var slot_data: Dictionary = initial_loot_slots[slot_index]
		if String(slot_data.get("category", "")) == "meat":
			continue
		var item_id: StringName = _get_spawn_item_for_slot(
			String(slot_data.get("category", "")),
			allowed_meats,
			allowed_veggies,
			slot_index
		)
		if item_id == &"":
			continue

		var loose_item: Node2D = LOOSE_ITEM_SCENE.instantiate()
		scene_root.add_child(loose_item)
		if loose_item.has_method("setup_item"):
			loose_item.setup_item(item_id, ItemDefinitions.get_item_texture(item_id), ItemDefinitions.PROCESS_STATE_NONE)
		loose_item.global_position = slot_data.get("position", Vector2.ZERO)

	if battle_manager != null and battle_manager.has_method("configure_for_order_group"):
		battle_manager.configure_for_order_group(selected_order_group)

func _fill_night_starting_stock(current_day_index: int, night_starting_stock_per_item: int) -> void:
	if storage_manager == null: return
	storage_manager.clear_all()
	var refs := preload("res://Scripts/Core/LevelRefs.gd").find_from(player)
	var flow: Node = refs.get_level_flow_controller() if refs != null else null
	var menu: Array[StringName] = flow.progression_state.get_menu_dish_ids() if flow != null and flow.progression_state != null else []
	var required := preload("res://Scripts/Core/MenuRequirementsQuery.gd").collect_ingredient_ids(menu)
	for item_id: StringName in required:
		storage_manager.add_stock(item_id, night_starting_stock_per_item)

func _get_spawn_item_for_slot(category: String, allowed_meats: Array, allowed_veggies: Array, slot_index: int) -> StringName:
	match category:
		"meat":
			if allowed_meats.is_empty():
				return &""
			return StringName(allowed_meats[slot_index % allowed_meats.size()])
		"veg":
			if allowed_veggies.is_empty():
				return &""
			return StringName(allowed_veggies[slot_index % allowed_veggies.size()])
		_:
			return &""

func _extract_loose_item_id(node: Node) -> StringName:
	if node.has_method("get_item_id"):
		return node.get_item_id()
	var initial_item_id: Variant = node.get("initial_item_id")
	return StringName(initial_item_id) if initial_item_id != null else &""

func _get_slot_category_for_item(item_id: StringName) -> String:
	if item_id in [ItemDefinitions.MEAT_RED_ID, ItemDefinitions.MEAT_WHITE_ID, ItemDefinitions.SHRIMP_ID, ItemDefinitions.CAMEL_MEAT_ID]:
		return "meat"
	if item_id in [
		ItemDefinitions.VEG_LEAF_ID,
		ItemDefinitions.CABBAGE_ID,
		ItemDefinitions.EGG_ID,
		ItemDefinitions.VEG_ROOT_ID,
		ItemDefinitions.TOFU_ID,
		ItemDefinitions.MUSHROOM_ID,
		ItemDefinitions.RICE_ID,
		ItemDefinitions.SUN_SEED_ID
	]:
		return "veg"
	return ""
