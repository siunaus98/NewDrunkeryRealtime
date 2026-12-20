extends SceneTree

const State = preload("res://Scripts/Core/RunProgressionState.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Rules = preload("res://Scripts/Core/MenuPlanRules.gd")
const Planner = preload("res://Scripts/UI/DailyMenuPlanner.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var state := State.new()
	state.reset(50)
	var expected := Rules.normalize(Items.get_all_dish_ids())
	var planner := Planner.new()
	root.add_child(planner)
	planner.open(state)
	var ok := Rules.all_recipes_playtest_enabled() and planner.available == expected
	var menu := state.get_menu_dish_ids()
	for id in expected:
		if Items.get_item_category(id) == &"small_plate" and id not in menu:
			menu.erase(Items.DISH_CRISP_PLATE_ID)
			menu.append(id)
			break
	ok = ok and state.commit_menu_plan(menu) and not Rules.is_first_day_fixed(0)
	# Debug access must not permanently grant recipes to snapshots.
	ok = ok and state.get_snapshot().unlocked_dish_ids.size() == Rules.INITIAL.size()
	ProjectSettings.set_setting("playtest/unlock_all_menu_recipes", false)
	ok = ok and state.get_unlocked_dish_ids() == Rules.INITIAL and Rules.is_first_day_fixed(0)
	planner.free()
	print("ALL RECIPES PLAYTEST: %s (%d selectable dishes)" % ["PASS" if ok else "FAIL", expected.size()])
	quit(0 if ok else 1)
