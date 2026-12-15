extends SceneTree

const Items = preload("res://Scripts/Kitchen/TestItemDefs.gd")

func _initialize() -> void:
	var rows: Array[Dictionary] = []
	for id: StringName in Items.get_all_dish_ids():
		rows.append({"id": id, "name": Items.get_item_display_name(id), "category": Items.get_item_category(id), "level": Items.get_dish_difficulty(id), "recipe": Items.get_display_recipe_for_dish(id), "gold": Items.get_dish_gold_reward(id), "xp": Items.get_dish_xp_reward(id), "patience": Items.get_dish_patience_duration(id), "profile": Items.get_dish_balance_profile(id)})
	var name := "after"
	if OS.get_cmdline_user_args().has("--before"): name = "before"
	var dir := "res://_artifact_work/recipe_economy_20261207"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--directory="): dir = arg.trim_prefix("--directory=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var file := FileAccess.open(dir + "/" + name + ".json", FileAccess.WRITE)
	if file == null:
		push_error("Unable to write recipe audit")
		quit(1)
		return
	file.store_string(JSON.stringify(rows, "\t"))
	file.close()
	if name == "after":
		var ingredients: Array[Dictionary] = []
		for id: StringName in Items.get_all_ingredient_ids():
			ingredients.append({"id": id, "name": Items.get_item_display_name(id), "cost": Items.get_ingredient_acquisition_cost(id), "acquisition": Items.INGREDIENT_ACQUISITION_PROFILE.get(id, {}), "tier": Items.get_ingredient_acquisition_tier(id)})
		var source_file := FileAccess.open(dir + "/ingredient_costs.json", FileAccess.WRITE)
		source_file.store_string(JSON.stringify(ingredients, "\t"))
		source_file.close()
	print("RECIPE AUDIT: ", rows.size(), " dishes exported to ", name, ".json")
	quit()
