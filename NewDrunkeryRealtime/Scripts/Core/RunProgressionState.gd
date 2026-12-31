class_name RunProgressionState
extends RefCounted

const ItemDefinitions = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const IngredientSourceDefs = preload("res://Scripts/Core/IngredientSourceDefs.gd")
const AttributeForgeDefs = preload("res://Scripts/Progression/AttributeForgeDefs.gd")
const MapMechanismDefs = preload("res://Scripts/Core/MapMechanismDefs.gd")
const SmallSkillDefs = preload("res://Scripts/Player/SmallSkillDefs.gd")
const BigSkillDefs = preload("res://Scripts/Player/BigSkillDefs.gd")
const RunModifierState = preload("res://Scripts/Progression/RunModifierState.gd")
const NightEventState = preload("res://Scripts/Progression/NightEventState.gd")
const MenuPlanRules = preload("res://Scripts/Core/MenuPlanRules.gd")
const DailyRecipeRewards = preload("res://Scripts/Progression/DailyRecipeRewards.gd")
const OrderGroupDefs = preload("res://Scripts/Orders/OrderGroupDefs.gd")

signal level_up_reached(new_level: int)
signal blessings_changed

const NON_DRINK_MENU_CAPS := {
	&"small_plate": 2,
	&"main_dish": 2,
	&"dessert": 1
}

const MEDIUM_DRINK_IDS: Array[StringName] = [
	ItemDefinitions.DRINK_QINGMEI_LIGHT_FERMENT_ID,
	ItemDefinitions.DRINK_DOUBLE_FERMENT_ID,
	ItemDefinitions.DRINK_STONEFLOWER_HONEY_ID,
	ItemDefinitions.DRINK_SUNWHEEL_INFUSION_ID
]

const HIGH_DRINK_IDS: Array[StringName] = [
	ItemDefinitions.DRINK_ROYAL_AGED_ID,
	ItemDefinitions.DRINK_MOON_DEW_ID,
	ItemDefinitions.DRINK_SCORCH_DOUBLE_FERMENT_ID
]

var gold: int = 0
var party_size: int = 1
var reputation_state := preload("res://Scripts/Progression/RunReputationState.gd").new()
var xp: int = 0
var level: int = 1
var xp_for_next_level: int = 20
var day_index: int = 0
const INITIAL_BLESSING_POINTS: int = 0
var blessing_points: int = INITIAL_BLESSING_POINTS
var blessing_refreshes: int = 3
var personal_blessing_refreshes: Dictionary = {}
var ultimate_blessing_claimed := false
var blessing_runtime_snapshot: Dictionary = {}
var skill_refreshes: int = 3
var character_states: Dictionary = {}
var divine_ingredient_tokens: Dictionary = {}
var last_divine_refresh_key: String = ""
var menu_refreshes: int = 3
var menu_offer_generation: int = 0
var event_menu_target: StringName = &""
var events := NightEventState.new()
var small_skill_variant: StringName = SmallSkillDefs.BASE
var big_skill_variant: StringName = BigSkillDefs.BASE
var pending_small_skill_upgrade: bool = false
var pending_big_skill_upgrade: bool = false
var seen_blessings: Dictionary = {}
var seen_mechanism_briefings: Dictionary = {}
var shop_stat_purchase_counts: Dictionary = {}
var owned_shop_blessings: Dictionary = {}
var forged_attributes: Dictionary = {}
var map_mechanism_order: Array[StringName] = []
var modifiers := RunModifierState.new()

var menu_drink_ids: Array[StringName] = []
var menu_non_drink_ids: Array[StringName] = []
# Kept as a compatibility mirror for older callers and snapshots.
var menu_dish_ids: Array[StringName] = []

var pending_menu_offer_ids: Array[StringName] = []
var pending_menu_offer_kind: StringName = &""
var pending_menu_replace_index: int = -1
var pending_menu_replacement_ids: Array[StringName] = []
var menu_max_size: int = 8
var unlocked_dish_ids: Array[StringName] = []
var daily_recipe_rewards: Dictionary = {}
var final_menu_challenge: Dictionary = {}
var boss_menu_selections: Dictionary = {}
var daily_popular_dishes: Dictionary = {}
var _popular_preview_key := ""
var _popular_preview: Array[StringName] = []

func reset(starting_gold: int, starting_day_index: int = 0, map_mechanism_seed: int = -1) -> void:
	party_size = 1
	reputation_state.reset()
	gold = max(starting_gold, 0)
	xp = 0
	level = 1
	xp_for_next_level = 20
	day_index = max(starting_day_index, 0)
	blessing_points = INITIAL_BLESSING_POINTS
	blessing_refreshes = 3
	personal_blessing_refreshes.clear()
	ultimate_blessing_claimed = false
	blessing_runtime_snapshot.clear()
	skill_refreshes = 3
	character_states.clear()
	divine_ingredient_tokens.clear()
	last_divine_refresh_key = ""
	menu_refreshes = 3
	menu_offer_generation = 0
	daily_recipe_rewards.clear()
	final_menu_challenge.clear()
	boss_menu_selections.clear()
	daily_popular_dishes.clear()
	_popular_preview_key = ""
	event_menu_target = &""
	events.reset()
	small_skill_variant = SmallSkillDefs.BASE
	big_skill_variant = BigSkillDefs.BASE
	pending_small_skill_upgrade = false
	pending_big_skill_upgrade = false
	seen_blessings.clear()
	seen_mechanism_briefings.clear()
	shop_stat_purchase_counts.clear()
	owned_shop_blessings.clear()
	blessings_changed.emit()
	forged_attributes.clear()
	modifiers.reset(map_mechanism_seed)
	_initialize_map_mechanism_order(map_mechanism_seed)
	menu_drink_ids = [
		ItemDefinitions.DRINK_OASIS_WINE_ID,
		ItemDefinitions.DRINK_GOLD_ALE_ID,
		ItemDefinitions.DRINK_QINGMEI_WINE_ID
	]
	menu_non_drink_ids = [
		ItemDefinitions.DISH_CRISP_PLATE_ID,
		ItemDefinitions.DISH_SAND_POTATO_PLATE_ID,
		ItemDefinitions.DISH_WHITE_PLATE_ID,
		ItemDefinitions.DISH_RED_DOUBLE_ROAST_ID
	]
	unlocked_dish_ids = MenuPlanRules.INITIAL.duplicate()
	_clear_pending_menu_offer()
	_sync_legacy_menu_ids()

func apply_snapshot(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	# Older snapshots have no reputation balance; start them at the new maximum.
	reputation_state.restore(Dictionary(snapshot.get("reputation", {})))
	party_size = maxi(int(snapshot.get("party_size", party_size)), 1)
	character_states = Dictionary(snapshot.get("character_states", character_states)).duplicate(true)
	divine_ingredient_tokens = Dictionary(snapshot.get("divine_ingredient_tokens", divine_ingredient_tokens)).duplicate(true)
	if snapshot.has("run_modifiers"):
		modifiers.restore(snapshot["run_modifiers"])
	if snapshot.has("night_events"):
		events.restore(snapshot["night_events"])
	menu_refreshes = maxi(int(snapshot.get("menu_refreshes", menu_refreshes)), 0)
	if snapshot.has("shop_stat_purchase_counts"):
		shop_stat_purchase_counts = Dictionary(snapshot.shop_stat_purchase_counts).duplicate(true)
	for removed_upgrade: StringName in [&"kitchen_magic_capacity", &"kitchen_magic_regen", &"kitchen_station_speed"]:
		shop_stat_purchase_counts.erase(removed_upgrade)
	if snapshot.has("unlocked_dish_ids"):
		unlocked_dish_ids.clear()
		unlock_dishes(snapshot.unlocked_dish_ids)
	menu_offer_generation = int(snapshot.get("menu_offer_generation", menu_offer_generation))
	daily_recipe_rewards = Dictionary(snapshot.get("daily_recipe_rewards", {})).duplicate(true)
	final_menu_challenge = Dictionary(snapshot.get("final_menu_challenge", {})).duplicate(true)
	boss_menu_selections = Dictionary(snapshot.get("boss_menu_selections", {})).duplicate(true)
	daily_popular_dishes = Dictionary(snapshot.get("daily_popular_dishes", {})).duplicate(true)
	event_menu_target = StringName(snapshot.get("event_menu_target", &""))
	if snapshot.has("pending_menu_offer_ids"):
		pending_menu_offer_ids.assign(snapshot.pending_menu_offer_ids)
		pending_menu_offer_kind = StringName(snapshot.get("pending_menu_offer_kind", &""))
	ultimate_blessing_claimed = bool(snapshot.get("ultimate_blessing_claimed", false))
	personal_blessing_refreshes = Dictionary(snapshot.get("personal_blessing_refreshes", {})).duplicate(true)
	blessing_runtime_snapshot = Dictionary(snapshot.get("blessing_runtime_snapshot", {})).duplicate(true)
	gold = max(int(snapshot.get("gold", gold)), 0)
	xp = max(int(snapshot.get("xp", xp)), 0)
	level = max(int(snapshot.get("level", level)), 1)
	xp_for_next_level = max(int(snapshot.get("xp_for_next_level", xp_for_next_level)), 1)
	day_index = max(int(snapshot.get("day_index", day_index)), 0)
	blessing_points = max(int(snapshot.get("blessing_points", blessing_points)), 0)
	blessing_refreshes = max(int(snapshot.get("blessing_refreshes", blessing_refreshes)), 0)
	skill_refreshes = max(int(snapshot.get("skill_refreshes", skill_refreshes)), 0)
	small_skill_variant = StringName(snapshot.get("small_skill_variant", small_skill_variant))
	big_skill_variant = StringName(snapshot.get("big_skill_variant", big_skill_variant))
	pending_small_skill_upgrade = bool(snapshot.get("pending_small_skill_upgrade", pending_small_skill_upgrade))
	pending_big_skill_upgrade = bool(snapshot.get("pending_big_skill_upgrade", pending_big_skill_upgrade))
	var snapshot_seen_blessings: Variant = snapshot.get("seen_blessings", null)
	if snapshot_seen_blessings is Dictionary:
		seen_blessings = snapshot_seen_blessings.duplicate(true)
	seen_mechanism_briefings = Dictionary(snapshot.get("seen_mechanism_briefings", {})).duplicate(true)
	var snapshot_owned_blessings: Variant = snapshot.get("owned_blessings", null)
	if snapshot_owned_blessings is Dictionary:
		owned_shop_blessings = snapshot_owned_blessings.duplicate(true)
		for id in owned_shop_blessings.keys():
			if not preload("res://Scripts/Progression/BlessingDefs.gd").is_valid_id(StringName(id)):
				owned_shop_blessings.erase(id)
				continue
			if bool(preload("res://Scripts/Progression/BlessingDefs.gd").get_definition(id).get("ultimate", false)): ultimate_blessing_claimed = true
		blessings_changed.emit()
	var snapshot_attributes: Variant = snapshot.get("forged_attributes", null)
	if snapshot_attributes is Dictionary:
		forged_attributes = snapshot_attributes.duplicate(true)
		forged_attributes.erase(&"cooldown_haste")
		forged_attributes.erase(&"skill_power")
		for id in forged_attributes: forged_attributes[id].erase("total_skill_power")
	var snapshot_mechanism_order: Variant = snapshot.get("map_mechanism_order", null)
	if snapshot_mechanism_order is Array:
		_set_map_mechanism_order(snapshot_mechanism_order)
	else:
		_initialize_map_mechanism_order()

	var snapshot_drinks: Variant = snapshot.get("menu_drink_ids", null)
	var snapshot_non_drinks: Variant = snapshot.get("menu_non_drink_ids", null)
	if snapshot_drinks is Array or snapshot_non_drinks is Array:
		if snapshot_drinks is Array:
			menu_drink_ids = _clean_menu_ids(snapshot_drinks, true)
		if snapshot_non_drinks is Array:
			menu_non_drink_ids = _clean_menu_ids(snapshot_non_drinks, false)
	else:
		var snapshot_menu: Variant = snapshot.get("menu_dish_ids", null)
		if snapshot_menu is Array:
			menu_drink_ids = []
			menu_non_drink_ids = []
			for dish_id in snapshot_menu:
				_add_to_menu(StringName(dish_id))

	_ensure_menu_defaults()
	_sync_legacy_menu_ids()
	unlock_dishes(MenuPlanRules.INITIAL)
	unlock_dishes(menu_dish_ids)

func get_snapshot() -> Dictionary:
	return {
		"party_size": party_size,
		"reputation": reputation_state.snapshot(),
		"character_states": character_states.duplicate(true),
		"divine_ingredient_tokens": divine_ingredient_tokens.duplicate(true),
		"run_modifiers": modifiers.snapshot(),
		"night_events": events.snapshot(),
		"menu_refreshes": menu_refreshes,
		"menu_offer_generation": menu_offer_generation,
		"daily_recipe_rewards": daily_recipe_rewards.duplicate(true),
		"final_menu_challenge": final_menu_challenge.duplicate(true),
		"boss_menu_selections": boss_menu_selections.duplicate(true),
		"daily_popular_dishes": daily_popular_dishes.duplicate(true),
		"event_menu_target": event_menu_target,
		"pending_menu_offer_ids": pending_menu_offer_ids.duplicate(),
		"pending_menu_offer_kind": pending_menu_offer_kind,
		"gold": gold,
		"xp": xp,
		"level": level,
		"xp_for_next_level": xp_for_next_level,
		"day_index": day_index,
		"blessing_points": blessing_points,
		"blessing_refreshes": blessing_refreshes,
		"personal_blessing_refreshes": personal_blessing_refreshes.duplicate(true),
		"ultimate_blessing_claimed": ultimate_blessing_claimed,
		"blessing_runtime_snapshot": blessing_runtime_snapshot.duplicate(true),
		"skill_refreshes": skill_refreshes,
		"small_skill_variant": small_skill_variant,
		"big_skill_variant": big_skill_variant,
		"pending_small_skill_upgrade": pending_small_skill_upgrade,
		"pending_big_skill_upgrade": pending_big_skill_upgrade,
		"seen_blessings": seen_blessings.duplicate(true),
		"seen_mechanism_briefings": seen_mechanism_briefings.duplicate(true),
		"owned_blessings": owned_shop_blessings.duplicate(true),
		"shop_stat_purchase_counts": shop_stat_purchase_counts.duplicate(true),
		"forged_attributes": forged_attributes.duplicate(true),
		"map_mechanism_order": map_mechanism_order.duplicate(),
		"menu_drink_ids": menu_drink_ids.duplicate(),
		"menu_non_drink_ids": menu_non_drink_ids.duplicate(),
		"menu_dish_ids": get_menu_dish_ids(),
		"unlocked_dish_ids": unlocked_dish_ids.duplicate()
	}

func can_afford(cost: int) -> bool:
	return gold >= cost

func get_base_plate_count() -> int:
	return 3 + maxi(party_size - 1, 0)

func get_plate_capacity() -> int:
	return maxi(get_base_plate_count() + get_stat_purchase_count(&"extra_plate") + events.extra_plates, 0)

func get_next_plate_price() -> int:
	return 150 + get_stat_purchase_count(&"extra_plate") * 100

func spend_gold(cost: int) -> bool:
	if cost <= 0:
		return true
	if gold < cost:
		return false
	gold -= cost
	return true

func add_gold(amount: int) -> void:
	gold = max(gold + amount, 0)

func apply_order_rewards(order_data: Dictionary) -> void:
	add_gold(int(order_data.get("gold_reward", 0)))
	add_xp(int(order_data.get("xp_reward", 0)))

func add_xp(amount: int) -> void:
	if amount > 0:
		for data: Dictionary in character_states.values():
			if int(data.get("stage", 0)) >= 1:
				amount = roundi(amount * 1.25)
				break
	xp = max(xp + amount, 0)
	_resolve_level_ups()

func get_stat_purchase_count(stat_id: StringName) -> int:
	return int(shop_stat_purchase_counts.get(stat_id, 0))

func increment_stat_purchase_count(stat_id: StringName) -> int:
	var next_count: int = get_stat_purchase_count(stat_id) + 1
	shop_stat_purchase_counts[stat_id] = next_count
	return next_count

func can_add_blessing(id: StringName) -> bool:
	var data := preload("res://Scripts/Progression/BlessingDefs.gd").get_definition(id)
	return not data.is_empty() and not owned_shop_blessings.has(id) and not (bool(data.get("ultimate", false)) and ultimate_blessing_claimed)

func add_blessing(blessing_id: StringName) -> bool:
	if not can_add_blessing(blessing_id): return false
	owned_shop_blessings[blessing_id] = true
	if bool(preload("res://Scripts/Progression/BlessingDefs.gd").get_definition(blessing_id).get("ultimate", false)): ultimate_blessing_claimed = true
	blessings_changed.emit()
	return true

func add_personal_blessing_refreshes(actor_key: String, amount: int) -> void:
	personal_blessing_refreshes[actor_key] = maxi(int(personal_blessing_refreshes.get(actor_key, 0)) + amount, 0)

func spend_personal_or_shared_refresh(actor_key: String) -> bool:
	if _spend_divine_refresh(actor_key): return true
	if int(personal_blessing_refreshes.get(actor_key, 0)) > 0:
		personal_blessing_refreshes[actor_key] -= 1
		return true
	if blessing_refreshes <= 0: return false
	blessing_refreshes -= 1
	return true

func remove_blessing(blessing_id: StringName) -> bool:
	if not owned_shop_blessings.has(blessing_id):
		return false
	owned_shop_blessings.erase(blessing_id)
	blessings_changed.emit()
	return true

func get_owned_blessing_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for blessing_id in owned_shop_blessings.keys():
		result.append(StringName(blessing_id))
	return result

func add_blessing_points(amount: int = 1) -> void:
	blessing_points = maxi(blessing_points + amount, 0)

func get_blessing_points() -> int:
	return blessing_points

func spend_blessing_point() -> bool:
	if blessing_points <= 0:
		return false
	blessing_points -= 1
	return true

func get_blessing_refreshes() -> int:
	return blessing_refreshes + get_divine_refreshes()

func add_blessing_refreshes(amount: int = 1) -> void:
	blessing_refreshes = maxi(blessing_refreshes + amount, 0)

func grant_completed_day_blessing_refresh(completed_day_index: int) -> bool:
	# Day indices are zero-based. Days 1-6 grant one refresh; day 7 does not.
	if completed_day_index < 0 or completed_day_index >= 6:
		return false
	add_blessing_refreshes(1)
	return true

func spend_blessing_refresh() -> bool:
	if _spend_divine_refresh(): return true
	if blessing_refreshes <= 0:
		return false
	blessing_refreshes -= 1
	return true

func get_skill_refreshes() -> int:
	return skill_refreshes + get_divine_refreshes()

func add_skill_refreshes(amount: int = 1) -> void:
	skill_refreshes = maxi(skill_refreshes + amount, 0)

func spend_skill_refresh() -> bool:
	if _spend_divine_refresh(): return true
	if skill_refreshes <= 0:
		return false
	skill_refreshes -= 1
	return true

func _refill_divine_refreshes() -> void:
	for data: Dictionary in character_states.values():
		if int(data.get("stage", 0)) >= 1 and int(data.get("refresh_day", -1)) != day_index:
			data.refresh_day = day_index
			data.refresh = 1

func get_divine_refreshes() -> int:
	_refill_divine_refreshes()
	var result := 0
	for data: Dictionary in character_states.values(): result += int(data.get("refresh", 0))
	return result

func _spend_divine_refresh(actor_key: String = "") -> bool:
	_refill_divine_refreshes()
	last_divine_refresh_key = ""
	for key: String in character_states:
		if not actor_key.is_empty() and key != actor_key and String(character_states[key].get("actor_key", "")) != actor_key: continue
		if int(character_states[key].get("refresh", 0)) > 0:
			character_states[key].refresh -= 1
			last_divine_refresh_key = key
			return true
	return false

func refund_skill_refresh() -> void:
	if not last_divine_refresh_key.is_empty() and character_states.has(last_divine_refresh_key):
		character_states[last_divine_refresh_key].refresh = 1
	else:
		skill_refreshes += 1
	last_divine_refresh_key = ""

func get_skill_variant(kind: StringName) -> StringName:
	return small_skill_variant if kind == &"small" else big_skill_variant

func has_pending_skill_upgrade() -> bool:
	return pending_small_skill_upgrade or pending_big_skill_upgrade

func get_pending_skill_upgrade_kind() -> StringName:
	if pending_small_skill_upgrade:
		return &"small"
	if pending_big_skill_upgrade:
		return &"big"
	return &""

func queue_skill_upgrade_for_completed_day(completed_day_index: int) -> void:
	# Day 2 and day 4 use zero-based completion indices 1 and 3.
	if completed_day_index == 1:
		pending_small_skill_upgrade = true
	elif completed_day_index == 3:
		pending_big_skill_upgrade = true

func apply_skill_upgrade(kind: StringName, variant_id: StringName) -> bool:
	if kind == &"small":
		if not pending_small_skill_upgrade:
			return false
		small_skill_variant = variant_id
		pending_small_skill_upgrade = false
		return true
	if kind == &"big":
		if not pending_big_skill_upgrade:
			return false
		big_skill_variant = variant_id
		pending_big_skill_upgrade = false
		return true
	return false

func has_seen_blessing(blessing_id: StringName) -> bool:
	return seen_blessings.has(blessing_id)

func mark_blessing_seen(blessing_id: StringName) -> void:
	if blessing_id != &"":
		seen_blessings[blessing_id] = true

func get_seen_blessings() -> Dictionary:
	return seen_blessings.duplicate(true)

func add_forged_attribute(option: Dictionary) -> void:
	var attribute_id := StringName(option.get("attribute_id", &""))
	if attribute_id in [&"", &"cooldown_haste", &"skill_power"]:
		return
	var entry: Dictionary = forged_attributes.get(attribute_id, {}).duplicate(true)
	entry["fixed"] = float(entry.get("fixed", 0.0)) + float(option.get("fixed", 0.0))
	for key in ["total_attack", "total_health", "total_move_speed", "total_work", "final_damage_reduction", "percent_health_regen", "omnivamp"]:
		if option.has(key):
			if key == "final_damage_reduction":
				entry[key] = preload("res://Scripts/Core/AttributeMath.gd").reduction(float(entry.get(key, 0.0)), float(option[key]))
			else:
				entry[key] = float(entry.get(key, 0.0)) + float(option.get(key, 0.0))
	entry["count"] = int(entry.get("count", 0)) + 1
	forged_attributes[attribute_id] = entry

func get_forged_attribute(attribute_id: StringName) -> Dictionary:
	return forged_attributes.get(attribute_id, {}).duplicate(true)

func get_forged_attributes() -> Dictionary:
	return forged_attributes.duplicate(true)

func get_map_mechanism_order() -> Array[StringName]:
	return map_mechanism_order.duplicate()

func get_active_map_mechanism_ids(for_day_index: int = -1) -> Array[StringName]:
	var target_day_index := day_index if for_day_index < 0 else for_day_index
	# Day indices are zero-based: day 1 has none; days 2/3/4 unlock one more.
	var unlocked_count := clampi(target_day_index, 0, MapMechanismDefs.MECHANISM_IDS.size())
	return map_mechanism_order.slice(0, unlocked_count)

func get_boss_enhanced_map_mechanism_id(for_day_index: int = -1) -> StringName:
	var target_day_index := day_index if for_day_index < 0 else for_day_index
	# Only the day-4 small Boss is enhanced. It always enhances the mechanism
	# introduced on day 2, i.e. the first entry in the persistent order.
	if target_day_index != 3 or map_mechanism_order.is_empty():
		return &""
	return map_mechanism_order[0]

func _initialize_map_mechanism_order(seed: int = -1) -> void:
	map_mechanism_order = MapMechanismDefs.get_all_ids()
	var rng := RandomNumberGenerator.new()
	if seed < 0:
		rng.randomize()
	else:
		rng.seed = seed
	for index in range(map_mechanism_order.size() - 1, 0, -1):
		var swap_index := rng.randi_range(0, index)
		var temporary := map_mechanism_order[index]
		map_mechanism_order[index] = map_mechanism_order[swap_index]
		map_mechanism_order[swap_index] = temporary

func _set_map_mechanism_order(values: Array) -> void:
	map_mechanism_order.clear()
	for value in values:
		var mechanism_id := StringName(value)
		if mechanism_id in MapMechanismDefs.MECHANISM_IDS and mechanism_id not in map_mechanism_order:
			map_mechanism_order.append(mechanism_id)
	for mechanism_id in MapMechanismDefs.MECHANISM_IDS:
		if mechanism_id not in map_mechanism_order:
			map_mechanism_order.append(mechanism_id)

func get_menu_dish_ids() -> Array[StringName]:
	_sync_legacy_menu_ids()
	return menu_dish_ids.duplicate()

func get_menu_drink_ids() -> Array[StringName]:
	return menu_drink_ids.duplicate()

func get_menu_non_drink_ids() -> Array[StringName]:
	return menu_non_drink_ids.duplicate()

func has_menu_dish(dish_id: StringName) -> bool:
	return dish_id in menu_drink_ids or dish_id in menu_non_drink_ids

func set_menu_max_size(new_size: int) -> void:
	menu_max_size = maxi(new_size, 1)

func get_non_drink_menu_capacity() -> int:
	var capacity: int = 0
	for value in NON_DRINK_MENU_CAPS.values():
		capacity += int(value)
	return capacity

func is_non_drink_menu_full() -> bool:
	return menu_non_drink_ids.size() >= get_non_drink_menu_capacity()

func get_menu_category_count(category: StringName) -> int:
	var count: int = 0
	for dish_id in get_menu_dish_ids():
		if ItemDefinitions.get_item_category(dish_id) == category:
			count += 1
	return count

func get_menu_category_capacity(category: StringName) -> int:
	return int(MenuPlanRules.CAPACITIES.get(category, 0))

func should_offer_drink_menu_update() -> bool:
	if day_index == 1:
		return not _contains_any(unlocked_dish_ids, [ItemDefinitions.DRINK_QINGMEI_LIGHT_FERMENT_ID, ItemDefinitions.DRINK_DOUBLE_FERMENT_ID])
	if day_index == 2:
		return not _contains_any(unlocked_dish_ids, [ItemDefinitions.DRINK_STONEFLOWER_HONEY_ID, ItemDefinitions.DRINK_SUNWHEEL_INFUSION_ID])
	if day_index == 4:
		return not _contains_any(unlocked_dish_ids, HIGH_DRINK_IDS)
	return false

func has_pending_menu_offer() -> bool:
	return not pending_menu_offer_ids.is_empty()

func has_pending_drink_offer() -> bool:
	return pending_menu_offer_kind == &"drink" and has_pending_menu_offer()

func has_pending_non_drink_offer() -> bool:
	return pending_menu_offer_kind == &"non_drink" and has_pending_menu_offer()

func restore_menu_offer(offer_ids: Array[StringName], offer_kind: StringName) -> void:
	_set_pending_offer(offer_ids, offer_kind)

func create_next_drink_offer(option_count: int = 3) -> Array[StringName]:
	_clear_pending_menu_offer()
	var source_ids: Array[StringName] = []
	if day_index == 1:
		source_ids = [ItemDefinitions.DRINK_QINGMEI_LIGHT_FERMENT_ID, ItemDefinitions.DRINK_DOUBLE_FERMENT_ID]
	elif day_index == 2:
		source_ids = [ItemDefinitions.DRINK_STONEFLOWER_HONEY_ID, ItemDefinitions.DRINK_SUNWHEEL_INFUSION_ID]
	elif day_index == 4:
		source_ids = HIGH_DRINK_IDS.duplicate()
	else:
		return []

	var candidates: Array[StringName] = []
	for drink_id in source_ids:
		if drink_id not in unlocked_dish_ids and IngredientSourceDefs.is_menu_recipe_available(drink_id, day_index):
			candidates.append(drink_id)
	_set_pending_offer(_take_offer_candidates(candidates, option_count), &"drink")
	return pending_menu_offer_ids.duplicate()

func create_next_non_drink_offer(option_count: int = 3) -> Array[StringName]:
	_clear_pending_menu_offer()
	var owned: Dictionary = {}
	for dish_id in menu_non_drink_ids:
		owned[dish_id] = true

	var candidates: Array[StringName] = []
	for dish_id in ItemDefinitions.get_all_dish_ids():
		if not ItemDefinitions.is_dish(dish_id) or ItemDefinitions.is_drink(dish_id):
			continue
		if _is_special_recipe(dish_id):
			continue
		if not IngredientSourceDefs.is_menu_recipe_available(dish_id, day_index):
			continue
		if owned.has(dish_id) or dish_id in unlocked_dish_ids:
			continue
		var category := ItemDefinitions.get_item_category(dish_id)
		candidates.append(dish_id)

	# At each new region's first night, make its introduction an actual choice.
	if day_index in [2, 4]:
		var introduced_stage := IngredientSourceDefs.get_menu_stage(day_index)
		var regional_candidates: Array[StringName] = []
		for candidate in candidates:
			if IngredientSourceDefs.get_dish_stage(candidate) == introduced_stage:
				regional_candidates.append(candidate)
		if not regional_candidates.is_empty():
			candidates = regional_candidates

	candidates.sort_custom(func(a: StringName, b: StringName) -> bool:
		var category_a := ItemDefinitions.get_item_category(a)
		var category_b := ItemDefinitions.get_item_category(b)
		var remaining_a := get_menu_category_capacity(category_a) - get_menu_category_count(category_a)
		var remaining_b := get_menu_category_capacity(category_b) - get_menu_category_count(category_b)
		if remaining_a != remaining_b:
			return remaining_a > remaining_b
		var diff_a := ItemDefinitions.get_dish_difficulty(a)
		var diff_b := ItemDefinitions.get_dish_difficulty(b)
		if diff_a != diff_b:
			return diff_a < diff_b
		return String(a) < String(b)
	)
	_set_pending_offer(_take_offer_candidates(candidates, option_count), &"non_drink")
	if is_non_drink_menu_full() and not pending_menu_offer_ids.is_empty():
		_set_replacement_ids_for_offer(pending_menu_offer_ids[0])
	return pending_menu_offer_ids.duplicate()

func choose_menu_offer(offer_index: int, replace_index: int = -1) -> bool:
	if offer_index < 0 or offer_index >= pending_menu_offer_ids.size():
		return false
	var dish_id: StringName = pending_menu_offer_ids[offer_index]
	if has_menu_dish(dish_id):
		return false
	if pending_menu_offer_kind == &"event":
		if event_menu_target in get_boss_menu_selection(): return false
		var menu: Array[StringName] = menu_drink_ids if ItemDefinitions.is_drink(event_menu_target) else menu_non_drink_ids
		var index := menu.find(event_menu_target)
		if index < 0:
			return false
		menu[index] = dish_id
		unlock_dishes([dish_id])
		event_menu_target = &""
		_sync_legacy_menu_ids()
		_clear_pending_menu_offer()
		return true

	return unlock_menu_offer(offer_index)

func unlock_menu_offer(offer_index: int) -> bool:
	if offer_index < 0 or offer_index >= pending_menu_offer_ids.size(): return false
	unlock_dishes([pending_menu_offer_ids[offer_index]])
	_clear_pending_menu_offer()
	return true

func _set_pending_offer(offer_ids: Array[StringName], offer_kind: StringName) -> void:
	pending_menu_offer_ids = offer_ids.duplicate()
	pending_menu_offer_kind = offer_kind
	pending_menu_replace_index = -1
	pending_menu_replacement_ids.clear()

func _set_replacement_ids_for_offer(dish_id: StringName) -> void:
	pending_menu_replacement_ids.clear()
	var category := ItemDefinitions.get_item_category(dish_id)
	for current_dish_id in menu_non_drink_ids:
		if ItemDefinitions.get_item_category(current_dish_id) == category:
			pending_menu_replacement_ids.append(current_dish_id)
	if not pending_menu_replacement_ids.is_empty():
		pending_menu_replace_index = menu_dish_ids.find(pending_menu_replacement_ids[0])

func _take_offer_candidates(candidates: Array[StringName], option_count: int) -> Array[StringName]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("menu:%d:%d:%d" % [modifiers.run_seed, day_index, menu_offer_generation])
	menu_offer_generation += 1
	var shuffled: Array = preload("res://Scripts/Progression/RunModifierDefs.gd").shuffled(candidates, rng)
	var result: Array[StringName] = []
	for candidate in shuffled:
		if result.size() >= maxi(option_count, 1):
			break
		result.append(candidate)
	return result

func get_unlocked_dish_ids() -> Array[StringName]:
	if MenuPlanRules.all_recipes_playtest_enabled():
		return MenuPlanRules.normalize(ItemDefinitions.get_all_dish_ids())
	return unlocked_dish_ids.duplicate()

func grant_daily_menu_rewards(completed_day: int) -> Array[StringName]:
	if completed_day < 1 or completed_day > day_index or not DailyRecipeRewards.SCHEDULE.has(completed_day): return []
	var key := str(completed_day)
	if not daily_recipe_rewards.has(key):
		var received := DailyRecipeRewards.select_recipes(completed_day, unlocked_dish_ids, modifiers.run_seed)
		unlock_dishes(received)
		daily_recipe_rewards[key] = received.duplicate()
	return get_daily_menu_rewards(completed_day)

func get_daily_menu_rewards(completed_day: int) -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(daily_recipe_rewards.get(str(completed_day), []))
	return result

func record_final_menu(ids: Array) -> void:
	final_menu_challenge = MenuPlanRules.final_challenge_record(ids)

func get_metaprogression_context(victory: bool) -> Dictionary:
	# No currency grant, multiplier, UI hint or profile writes.
	return {"eligible": victory and not final_menu_challenge.is_empty(), "final_menu_challenge": final_menu_challenge.duplicate(true)}

func get_menu_plan_report() -> Dictionary:
	return MenuPlanRules.inspect(get_menu_dish_ids(), get_unlocked_dish_ids(), day_index)

func get_menu_flavor_report() -> Dictionary:
	return MenuPlanRules.flavor(get_menu_dish_ids())

func get_or_create_boss_menu_selection(mechanism_id: StringName, menu_ids: Array = []) -> Array[StringName]:
	if mechanism_id == &"": return []
	var key := str(day_index)
	var existing: Dictionary = boss_menu_selections.get(key, {})
	if StringName(existing.get("mechanism_id", &"")) == mechanism_id:
		var saved: Array[StringName] = []
		saved.assign(existing.get("dish_ids", []))
		return saved
	var source_menu: Array = menu_ids if not menu_ids.is_empty() else get_menu_dish_ids()
	var selection := OrderGroupDefs.get_boss_menu_dish_ids(mechanism_id, source_menu, modifiers.run_seed, unlocked_dish_ids, day_index)
	unlock_dishes(selection)
	# BOSS requirements have priority over the previous menu: each selected
	# course occupies its category slot and is then locked for the day.
	for id: StringName in selection:
		var category := ItemDefinitions.get_item_category(id)
		var category_menu: Array[StringName] = menu_drink_ids if category == &"drink" else menu_non_drink_ids
		if id in category_menu: continue
		while MenuPlanRules.category_ids(category_menu, category).size() >= int(MenuPlanRules.CAPACITIES[category]):
			var removable: StringName = &""
			for existing_id: StringName in category_menu:
				if ItemDefinitions.get_item_category(existing_id) == category and existing_id not in get_boss_menu_selection(): removable = existing_id; break
			if removable == &"": break
			category_menu.erase(removable)
		category_menu.append(id)
	_sync_legacy_menu_ids()
	boss_menu_selections[key] = {"mechanism_id": mechanism_id, "dish_ids": selection.duplicate()}
	return selection

func get_boss_menu_selection() -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(boss_menu_selections.get(str(day_index), {}).get("dish_ids", []))
	return result

func commit_menu_plan(ids: Array, enforce_tiers: bool = false) -> bool:
	var report := MenuPlanRules.inspect(ids, get_unlocked_dish_ids(), day_index)
	# Editing may be below the day's tier target; starting business must pass it.
	if not bool(report.valid if enforce_tiers else report.composition_valid): return false
	for locked_id: StringName in get_boss_menu_selection():
		if locked_id not in ids: return false
	var normalized := MenuPlanRules.normalize(ids)
	menu_drink_ids = _clean_menu_ids(normalized, true)
	menu_non_drink_ids = _clean_menu_ids(normalized, false)
	_sync_legacy_menu_ids()
	return true

func get_popular_dishes(menu: Array = []) -> Array[StringName]:
	var saved: Dictionary = daily_popular_dishes.get(str(day_index), {})
	var result: Array[StringName] = []
	if not saved.is_empty():
		result.assign(saved.get("dish_ids", []))
		return result
	var source := menu if not menu.is_empty() else get_menu_dish_ids()
	var key := "%d:%d:%s" % [day_index, modifiers.run_seed, source]
	if key != _popular_preview_key:
		_popular_preview_key = key
		_popular_preview = preload("res://Scripts/Orders/DailyPopularDishes.gd").preview(source, day_index, modifiers.run_seed)
	return _popular_preview.duplicate()

func freeze_popular_dishes() -> Array[StringName]:
	var ids := get_popular_dishes()
	daily_popular_dishes[str(day_index)] = {"dish_ids": ids.duplicate()}
	return ids

func unlock_dishes(ids: Array) -> void:
	for value in ids:
		var id := StringName(value)
		if ItemDefinitions.is_dish(id) and not ItemDefinitions.is_boss_dish(id) and id not in unlocked_dish_ids:
			unlocked_dish_ids.append(id)

func event_menu_candidates(old_id: StringName, relation: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	if old_id in get_boss_menu_selection(): return result
	var difference: int = 1 if relation == &"higher" else (-1 if relation == &"lower" else 0)
	var difficulty := ItemDefinitions.get_dish_difficulty(old_id) + difference
	for id: StringName in ItemDefinitions.get_all_dish_ids():
		if has_menu_dish(id) or ItemDefinitions.get_item_category(id) != ItemDefinitions.get_item_category(old_id):
			continue
		if ItemDefinitions.get_dish_difficulty(id) == difficulty and not _is_special_recipe(id):
			if IngredientSourceDefs.is_menu_recipe_available(id, day_index):
				result.append(id)
	return result

func create_event_menu_offer(old_id: StringName, relation: StringName) -> bool:
	if not has_menu_dish(old_id) or _is_special_recipe(old_id) or has_pending_menu_offer():
		return false
	var candidates := event_menu_candidates(old_id, relation)
	if candidates.is_empty():
		return false
	event_menu_target = old_id
	_set_pending_offer(_take_offer_candidates(candidates, 3), &"event")
	return true

func refresh_menu_offer(_option_count: int = 3) -> bool:
	# Retained for old callers/snapshots. Refreshes are exclusive to goddess
	# blessings and skill upgrades; recipe/event offers are fixed.
	return false

func _is_special_recipe(id: StringName) -> bool:
	for entry: Dictionary in ItemDefinitions.get_display_recipe_for_dish(id):
		if ItemDefinitions.is_boss_ingredient(StringName(entry.get("item_id", &""))):
			return true
	return false

func _clear_pending_menu_offer() -> void:
	pending_menu_offer_ids.clear()
	pending_menu_offer_kind = &""
	pending_menu_replace_index = -1
	pending_menu_replacement_ids.clear()

func _clean_menu_ids(values: Array, drinks_only: bool) -> Array[StringName]:
	var result: Array[StringName] = []
	for value in values:
		var item_id := StringName(value)
		if not ItemDefinitions.is_dish(item_id):
			continue
		if ItemDefinitions.is_drink(item_id) != drinks_only:
			continue
		if item_id not in result:
			result.append(item_id)
	return result

func _add_to_menu(item_id: StringName) -> void:
	if not ItemDefinitions.is_dish(item_id) or has_menu_dish(item_id):
		return
	if ItemDefinitions.is_drink(item_id):
		menu_drink_ids.append(item_id)
	else:
		menu_non_drink_ids.append(item_id)

func _ensure_menu_defaults() -> void:
	if menu_drink_ids.is_empty():
		menu_drink_ids = [ItemDefinitions.DRINK_OASIS_WINE_ID, ItemDefinitions.DRINK_GOLD_ALE_ID, ItemDefinitions.DRINK_QINGMEI_WINE_ID]
	if menu_non_drink_ids.is_empty():
		menu_non_drink_ids = [
			ItemDefinitions.DISH_CRISP_PLATE_ID,
			ItemDefinitions.DISH_SAND_POTATO_PLATE_ID,
			ItemDefinitions.DISH_WHITE_PLATE_ID,
			ItemDefinitions.DISH_RED_DOUBLE_ROAST_ID
		]

func _sync_legacy_menu_ids() -> void:
	menu_dish_ids.clear()
	menu_dish_ids.append_array(menu_drink_ids)
	menu_dish_ids.append_array(menu_non_drink_ids)

func _contains_any(values: Array[StringName], candidates: Array[StringName]) -> bool:
	for candidate in candidates:
		if candidate in values:
			return true
	return false

func _resolve_level_ups() -> void:
	while xp >= xp_for_next_level:
		xp -= xp_for_next_level
		level += 1
		level_up_reached.emit(level)
		xp_for_next_level = _get_xp_requirement_for_level(level)

func _get_xp_requirement_for_level(target_level: int) -> int:
	if target_level <= 4:
		return 20 + maxi(target_level - 1, 0) * 10
	if target_level <= 8:
		return 50 + (target_level - 4) * 15
	return 110 + (target_level - 8) * 20
