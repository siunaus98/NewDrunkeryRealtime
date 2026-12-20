extends RefCounted

const ItemDefinitions = preload("res://Scripts/Kitchen/ItemDefinitions.gd")

# Pure menu-derived requirements. The flow owns when to apply these results.
static func collect_ingredient_ids(menu_dish_ids: Array[StringName]) -> Array[StringName]:
	var result: Array[StringName] = []
	var visited: Dictionary = {}
	for dish_id in menu_dish_ids:
		_collect_raw_ingredient(dish_id, result, visited)
	return result

static func _collect_raw_ingredient(item_id: StringName, result: Array[StringName], visited: Dictionary) -> void:
	if item_id == &"" or visited.has(item_id):
		return
	visited[item_id] = true
	if ItemDefinitions.is_ingredient(item_id):
		result.append(item_id)
	elif ItemDefinitions.is_barrel_drink(item_id):
		_collect_raw_ingredient(ItemDefinitions.get_barrel_input_item_id(item_id), result, visited)
	else:
		for entry: Dictionary in ItemDefinitions.get_recipe_for_dish(item_id):
			_collect_raw_ingredient(StringName(entry.get("item_id", &"")), result, visited)

static func collect_process_states(menu_dish_ids: Array[StringName]) -> Array[StringName]:
	var result: Array[StringName] = []
	for dish_id in menu_dish_ids:
		for entry in ItemDefinitions.get_display_recipe_for_dish(dish_id):
			if not (entry is Dictionary):
				continue
			for process_state in ItemDefinitions.get_recipe_entry_process_states(entry):
				var station_state := ItemDefinitions.get_station_output_state(StringName(process_state))
				if station_state != ItemDefinitions.PROCESS_STATE_NONE and station_state not in result:
					result.append(station_state)
	return result
