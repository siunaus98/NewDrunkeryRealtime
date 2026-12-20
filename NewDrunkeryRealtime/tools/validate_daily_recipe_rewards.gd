extends SceneTree

const State = preload("res://Scripts/Core/RunProgressionState.gd")
const MenuFlow = preload("res://Scripts/Progression/PostResultMenuFlow.gd")
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Sources = preload("res://Scripts/Core/IngredientSourceDefs.gd")
const Rules = preload("res://Scripts/Core/MenuPlanRules.gd")
var failures: Array[String] = []
var checks := 0

const EXPECTED := [
	{},
	{"small_plate:1": 1, "main_dish:1": 2},
	{"drink:2": 1, "small_plate:2": 1, "main_dish:2": 1},
	{"drink:2": 1, "small_plate:2": 1, "dessert:2": 1},
	{"main_dish:2": 1, "drink:3": 1, "main_dish:3": 1},
	{"main_dish:2": 1, "small_plate:3": 1, "dessert:3": 1},
	{"drink:3": 1, "small_plate:3": 1, "main_dish:3": 1}, {}
]

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func run() -> void:
	for seed in range(64):
		var state := State.new()
		state.reset(50, 0, seed)
		for completed in range(1, 8):
			state.day_index = completed
			var before := state.get_unlocked_dish_ids()
			var menu_before := state.get_menu_dish_ids()
			var sequence := MenuFlow.new()
			sequence.begin()
			check(sequence.advance(state, 3) != MenuFlow.Next.MENU, "Daily rewards never open recipe selection")
			var received: Array[StringName] = []
			for id in state.get_unlocked_dish_ids():
				if id not in before: received.append(id)
			var actual := {}
			for id in received:
				var key := "%s:%d" % [Items.get_item_category(id), Items.get_dish_difficulty(id)]
				actual[key] = int(actual.get(key, 0)) + 1
				check(not Items.is_boss_dish(id) and Sources.is_menu_recipe_available(id, completed), "Automatic reward respects region order and excludes BOSS recipes")
			check(actual == EXPECTED[completed], "Day %d reward matches agreed categories and tiers: %s" % [completed, actual])
			check(state.get_menu_dish_ids() == menu_before, "Receiving recipes preserves the player's active menu")
			check(not state.has_pending_menu_offer() and state.menu_refreshes == 3, "Rewards need neither selection nor reroll currency")
			var after := state.get_unlocked_dish_ids()
			sequence.begin()
			sequence.advance(state, 3)
			check(state.get_unlocked_dish_ids() == after, "Reopening settlement cannot claim extra recipes")
			var restored := State.new()
			restored.reset(50)
			restored.apply_snapshot(state.get_snapshot())
			sequence.begin()
			sequence.advance(restored, 3)
			check(restored.get_unlocked_dish_ids() == after, "Loading settlement preserves claimed rewards without granting again")
			state = restored
		check(state.get_unlocked_dish_ids().size() == 25, "A normal run unlocks initial seven plus eighteen awarded recipes")
	print("DAILY RECIPE REWARDS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
