extends "res://Scripts/Facilities/FacilityBase.gd"

const CAPACITY := 12
const GROW_SECONDS := 25.0
var seed: StringName = &""
var stock := 0
var growth := 0.0

func _ready() -> void:
	super._ready()
	add_to_group("production_facilities")

func _process(delta: float) -> void:
	super._process(delta)
	if active() and is_day() and seed != &"" and stock < CAPACITY:
		growth += delta * maxf(efficiency() / maxf(penalty_efficiency(), 0.01) + (0.5 if _seed_blessing("化肥知识") else 0.0) + (0.5 if Upgrades.has(self, &"culture_speed") else 0.0), 0.01) * penalty_efficiency()
		while growth >= GROW_SECONDS and stock < CAPACITY:
			growth -= GROW_SECONDS
			stock += 1
	if active() and not preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(self) and stock > 0 and Upgrades.has(self, &"culture_collect"):
		var reference: Node = refs()
		var storage: Node = reference.get_storage_manager() if reference != null else null
		if storage != null:
			storage.add_stock(seed, stock, &"fresh")
			stock = 0
			collection_amount = 0
			work_progress = 0.0
	status.text = "%d/%d" % [stock, CAPACITY]

func can_receive_item(player: Node) -> bool:
	if preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(self):
		return false
	var id: StringName = player.get_held_item_id()
	# Planting is preparation and is allowed at night; only _process grows it
	# during daytime. Mature stock can also be collected at night.
	return active() and seed == &"" and Cargo.Items.is_ingredient(id) and not Cargo.Items.is_boss_ingredient(id) and id not in [&"meat_red", &"meat_white", &"sand_hare", &"camel_meat"] and Cargo.Items.is_raw_state(player.get_held_item_process_state())

func receive_item_from_player(player: Node) -> bool:
	if not can_receive_item(player):
		return false
	seed = player.get_held_item_id()
	stored = Cargo.held(player)
	player.clear_held_item()
	return true

func can_take_item(player: Node) -> bool:
	return active() and seed != &"" and stock == 0 and not preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(self) and player.can_pick_up_item(seed, Cargo.Items.PROCESS_STATE_NONE, stored.get("payload", {}))

func take_item_to_player(player: Node) -> bool:
	if not can_take_item(player) or not Cargo.give(player, stored): return false
	seed = &""
	stored = {}
	growth = 0.0
	work_progress = 0.0
	collection_amount = 0
	queue_redraw()
	return true

func destroy_surface_food() -> void:
	# The planted seed stays inside the machine; only the harvest is spoiled.
	stock = 0
	work_progress = 0
	collection_amount = 0

func process_hold_interaction(player: Node, delta: float) -> bool:
	if work_requires_release:
		return false
	if collection_amount <= 0:
		collection_amount = stock
	if collection_amount <= 0 or not work(player, delta, 0.6 * collection_amount):
		return false
	var reference: Node = refs()
	if reference == null:
		return false
	reference.get_storage_manager().add_stock(seed, collection_amount, &"fresh")
	stock -= collection_amount
	collection_amount = 0
	reward_collection(player)
	return true

func can_work_now() -> bool:
	# Growth is daytime-only, but mature stock can be collected during the
	# night. This lets players prepare the culture dish without making it
	# produce while the kitchen is closed.
	if is_day(): return true
	var reference: Node = refs()
	var flow: Node = reference.get_level_flow_controller() if reference != null else null
	return stock > 0 and flow != null and flow.is_night_rest_active()

func get_interaction_button_prompt(player: Node) -> String:
	if preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(self):
		return ""
	if seed == &"":
		return "J 播种 / K 搬起"
	if stock > 0 and not player.is_holding_item():
		return "J 采收 / K 搬起"
	if can_take_item(player): return "J 取种 / K 搬起"
	return "K 搬起"

func get_growth_progress() -> float:
	return clampf(growth / GROW_SECONDS, 0.0, 1.0)

func _draw() -> void:
	super._draw()
	if not active() or seed == &"" or stock >= CAPACITY:
		return
	# Production is visible even when nobody is interacting; collection keeps
	# its own separate bar above the facility.
	preload("res://Scripts/UI/BarHudStyle.gd").draw_bar(self, Rect2(-48, 76, 96, 12), get_growth_progress(), Color("78d0c4"), Color("513420"))

func _seed_blessing(title: String) -> bool:
	var id := int(stored.get("payload", {}).get("serving_player_id", 0))
	var actor: Node = instance_from_id(id) if id > 0 and is_instance_id_valid(id) else null
	return actor != null and actor.has_method("has_blessing_title") and actor.has_blessing_title(title)
