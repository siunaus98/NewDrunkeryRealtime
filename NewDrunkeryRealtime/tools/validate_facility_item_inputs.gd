extends "res://tools/validate_conveyor_auto_feed.gd"

const Catalog = preload("res://Scripts/Facilities/FacilityCatalog.gd")

# A future facility gets conveyor support through FacilityBase, without any
# addition to ConveyorTransport or a list of known concrete scripts.
class FutureReceiver extends "res://Scripts/Facilities/FacilityBase.gd":
	func can_receive_item(carrier: Node) -> bool:
		return active() and stored.is_empty() and carrier.get_held_item_id() == Cargo.Items.VEG_LEAF_ID
	func receive_item_from_player(carrier: Node) -> bool:
		if not can_receive_item(carrier): return false
		stored = Cargo.held(carrier)
		carrier.clear_held_item()
		return true

class IndependentReceiver extends Node2D:
	var received := false
	func _ready() -> void:
		preload("res://Scripts/Facilities/FacilityItemInput.gd").attach(self)
	func get_interaction_rect_global() -> Rect2:
		return Rect2(global_position - Vector2(64, 64), Vector2(128, 128))
	func can_receive_item(carrier: Node) -> bool:
		return not received and carrier.get_held_item_id() == &"crisp_sprout"
	func receive_item_from_player(carrier: Node) -> bool:
		if not can_receive_item(carrier): return false
		received = true
		carrier.clear_held_item()
		return true

func make(id: StringName, at: Vector2 = CENTRE + Vector2(192, 0)) -> Node2D:
	var node := Catalog.create(id)
	node.position = at
	main.add_child(node)
	stop(node)
	Geometry.refresh_footprint(node)
	return node

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	paused = false
	stop(main)
	var flow: Node = main.get_node("LevelFlowController")
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	player = main.get_node("Player")
	clear_runtime()
	player.global_position = Vector2(3100, 1600)

	belt()
	var shuttle := make(&"shuttle")
	var partner := make(&"shuttle", CENTRE + Vector2(600, 0))
	shuttle.partner = partner
	partner.partner = shuttle
	partner.cart_here = false
	for i in range(3):
		var cargo := loose(CENTRE, Items.VEG_LEAF_ID, Items.PROCESS_STATE_CUT)
		await settle()
		simulate(cargo)
		check(shuttle.cargo.size() == i + 1 and cargo.is_queued_for_deletion(), "Shuttle accepts legal belt cargo %d" % i)
		cargo.free()
	var waiting := loose(CENTRE, Items.MEAT_RED_ID)
	await settle()
	simulate(waiting)
	check(shuttle.cargo.size() == 3 and waiting.is_transportable_item(), "Full shuttle waits without losing cargo")
	shuttle.cargo.pop_back()
	simulate(waiting)
	check(shuttle.cargo.size() == 3 and waiting.is_queued_for_deletion(), "Shuttle resumes after unloading")
	waiting.free()
	shuttle.cargo.clear()
	shuttle.cart_here = false
	waiting = loose(CENTRE, Items.VEG_LEAF_ID)
	await settle()
	simulate(waiting)
	check(shuttle.cargo.is_empty() and waiting.is_transportable_item(), "Shuttle without cart cannot receive cargo")
	shuttle.cart_here = true
	shuttle.destination = partner
	simulate(waiting)
	check(shuttle.cargo.is_empty() and waiting.is_transportable_item(), "Travelling shuttle cannot receive cargo")
	shuttle.destination = null
	flow.run_context.state = Context.LevelState.NIGHT_REST
	simulate(waiting)
	check(shuttle.cargo.is_empty() and waiting.is_transportable_item(), "Shuttle keeps existing daytime-only input rule")
	flow.run_context.state = Context.LevelState.WAVE_ACTIVE
	simulate(waiting)
	check(shuttle.cargo.size() == 1 and waiting.is_queued_for_deletion(), "Shuttle input resumes with cart present in daytime")
	clear_runtime()

	belt()
	var future := FutureReceiver.new()
	future.configure(&"stack_table", "Future receiver")
	future.position = CENTRE + Vector2(192, 0)
	main.add_child(future)
	stop(future)
	var cargo := loose(CENTRE, Items.VEG_LEAF_ID)
	await settle()
	simulate(cargo)
	check(not future.stored.is_empty() and cargo.is_queued_for_deletion(), "New FacilityBase subclass works without conveyor edits")
	clear_runtime()
	belt()
	var independent := IndependentReceiver.new()
	independent.position = CENTRE + Vector2(192, 0)
	main.add_child(independent)
	cargo = loose(CENTRE, Items.VEG_LEAF_ID)
	await settle()
	simulate(cargo)
	check(independent.received and cargo.is_queued_for_deletion(), "Independent opted-in facility works without script type checks")
	independent.free()
	clear_runtime()

	# Preparation tables accept arbitrary legal cargo but keep an existing
	# item's ownership; a plate on the table may receive compatible portions.
	belt()
	var table := facility("test_table", CENTRE + Vector2(192, 0), .21)
	cargo = loose(CENTRE, Items.PLATE_ID)
	await settle()
	simulate(cargo)
	check(table.has_item and table.item_id == Items.PLATE_ID and cargo.is_queued_for_deletion(), "Prep table accepts empty plate")
	cargo.free()
	cargo = loose(CENTRE, Items.VEG_LEAF_ID, Items.PROCESS_STATE_CUT)
	await settle()
	simulate(cargo)
	check(Array(table.item_payload.get("items", [])).size() == 1 and cargo.is_queued_for_deletion(), "Legal prepared food enters plate already on prep table")
	cargo.free()
	cargo = loose(CENTRE, Items.MEAT_RED_ID)
	await settle()
	simulate(cargo)
	check(cargo.is_transportable_item() and Array(table.item_payload.get("items", [])).size() == 1, "Illegal raw food cannot overwrite table plate")
	clear_runtime()

	belt()
	var culture := make(&"culture")
	cargo = loose(CENTRE, Items.VEG_LEAF_ID)
	await settle()
	simulate(cargo)
	check(culture.seed == Items.VEG_LEAF_ID and cargo.is_queued_for_deletion(), "Legal seed enters culture dish")
	clear_runtime()

	belt()
	var oven := facility("bake_cooker", CENTRE + Vector2(192, 0), .17)
	cargo = loose(CENTRE, Items.MEAT_RED_ID, Items.PROCESS_STATE_ROAST_RARE)
	await settle()
	simulate(cargo)
	check(oven.has_item and oven.item_process_state == Items.PROCESS_STATE_ROAST_RARE and cargo.is_queued_for_deletion(), "Legal half-processed roast can return to oven")
	clear_runtime()
	belt()
	var plate_cooker := facility("test_cooker", CENTRE + Vector2(192, 0), .17)
	cargo = loose(CENTRE, Items.PLATE_ID, &"", {"items": [{"item_id": Items.VEG_LEAF_ID, "process_state": Items.PROCESS_STATE_CUT}, {"item_id": Items.MEAT_RED_ID, "process_state": Items.PROCESS_STATE_CUT}]})
	await settle()
	simulate(cargo)
	check(plate_cooker.has_item and cargo.is_transportable_item() and Array(cargo.item_payload.items).size() == 1, "Cooker takes one legal plate portion and retains plate with remainder")
	plate_cooker._clear_item()
	simulate(cargo)
	check(plate_cooker.has_item and Array(cargo.item_payload.items).is_empty() and cargo.item_id == Items.PLATE_ID, "Last plate portion leaves reusable empty plate on belt")
	clear_runtime()

	belt()
	var assembly := facility("assembly_station", CENTRE + Vector2(384, 0), .52)
	cargo = loose(CENTRE, Items.VEG_LEAF_ID)
	await settle()
	simulate(cargo)
	check(assembly.stored_items.size() == 1 and cargo.is_queued_for_deletion(), "Assembly belt accepts every manually legal ingredient")
	clear_runtime()

	# Stack acceptance compares both the underlying ingredient and process.
	for seasoning: bool in [false, true]:
		belt()
		var stack := make(&"stack_table")
		var initial_payload := {"item_id": Items.VEG_LEAF_ID, "process_state": Items.PROCESS_STATE_GRIND_COARSE, "servings": 4, "process_energy_rewarded": true} if seasoning else {"process_energy_rewarded": true}
		cargo = loose(CENTRE, Items.SEASONING_BOX_ID if seasoning else Items.VEG_LEAF_ID, &"" if seasoning else Items.PROCESS_STATE_CUT, initial_payload)
		await settle()
		simulate(cargo)
		check(cargo.is_queued_for_deletion(), "Stack accepts initial cargo, seasoning=%s" % seasoning)
		cargo.free()
		var initial_count: int = stack.count
		for mismatch: Dictionary in [{"id": Items.MEAT_RED_ID, "state": Items.PROCESS_STATE_CUT}, {"id": Items.VEG_LEAF_ID, "state": Items.PROCESS_STATE_ROAST_RARE}]:
			var data := {"item_id": mismatch.id, "process_state": mismatch.state, "servings": 4} if seasoning else {}
			cargo = loose(CENTRE, Items.SEASONING_BOX_ID if seasoning else mismatch.id, &"" if seasoning else mismatch.state, data)
			await settle()
			simulate(cargo)
			check(stack.count == initial_count and cargo.is_transportable_item(), "Stack rejects different ingredient/process, seasoning=%s" % seasoning)
			cargo.free()
		cargo = loose(CENTRE, Items.SEASONING_BOX_ID if seasoning else Items.VEG_LEAF_ID, &"" if seasoning else Items.PROCESS_STATE_CUT, initial_payload)
		await settle()
		simulate(cargo)
		check(stack.count == initial_count * 2 and cargo.is_queued_for_deletion() and stack.stored.payload.get("process_energy_rewarded", false), "Matching stack merges preserving reward state, seasoning=%s" % seasoning)
		clear_runtime()

	for id: StringName in [&"fire_furnace", &"duplicator"]:
		belt()
		var machine := make(id)
		flow.magic_current = 10
		cargo = loose(CENTRE, Items.DRINK_GOLD_ALE_ID if id == &"fire_furnace" else Items.VEG_LEAF_ID)
		await settle()
		simulate(cargo)
		check(not machine.stored.is_empty(), "Legal cargo enters %s" % id)
		check(flow.magic_current == (8 if id == &"fire_furnace" else 7), "Automatic %s pays ordinary magic cost once" % id)
		check(cargo.is_queued_for_deletion() if id == &"fire_furnace" else cargo.is_transportable_item(), "Automatic %s preserves ordinary ownership" % id)
		if id == &"duplicator":
			machine.stored.clear()
			simulate(cargo, 240)
			check(machine.stored.is_empty() and flow.magic_current == 7 and cargo.is_transportable_item(), "Waiting original cannot repeatedly duplicate or drain magic")
		clear_runtime()

	belt()
	var furnace := make(&"fire_furnace")
	flow.magic_current = 1
	cargo = loose(CENTRE, Items.DRINK_GOLD_ALE_ID)
	await settle()
	simulate(cargo)
	check(furnace.stored.is_empty() and flow.magic_current == 1 and cargo.is_transportable_item(), "Insufficient magic keeps food and balance unchanged")
	flow.magic_current = 2
	simulate(cargo)
	check(not furnace.stored.is_empty() and cargo.is_queued_for_deletion() and flow.magic_current == 0, "Magic input resumes when cost becomes affordable")
	clear_runtime()

	# Portal input respects its facing and shared mana instead of invoking a
	# player's interaction or blessing hooks through a dead loose-item node.
	for wrong_side: bool in [false, true]:
		belt()
		var portal := make(&"portal")
		var exit := make(&"portal", CENTRE + Vector2(640, 128))
		portal.partner = exit
		exit.partner = portal
		portal.direction = Vector2.LEFT if wrong_side else Vector2.RIGHT
		flow.magic_current = 5
		cargo = loose(CENTRE, Items.VEG_LEAF_ID, Items.PROCESS_STATE_CUT)
		await settle()
		simulate(cargo)
		check(portal.transit.is_empty() if wrong_side else not portal.transit.is_empty(), "Portal honours entry side, wrong side=%s" % wrong_side)
		check(flow.magic_current == (5 if wrong_side else 4) and (cargo.is_transportable_item() if wrong_side else cargo.is_queued_for_deletion()), "Portal pays once only on accepted input")
		clear_runtime()

	# Brewing is a real input; loading a batch is not a player work reward.
	belt()
	var barrel := facility("fixed_barrel_blocker", CENTRE + Vector2(256, 0), 1)
	var energy_before: float = player.skill_controller.ultimate_energy
	for i in range(3):
		cargo = loose(CENTRE, Items.RICE_ID)
		await settle()
		simulate(cargo)
		check(barrel.queued_fill_count == i + 1 and cargo.is_queued_for_deletion(), "Barrel accepts legal input batch %d" % i)
		cargo.free()
	cargo = loose(CENTRE, Items.RICE_ID)
	await settle()
	simulate(cargo)
	check(barrel.queued_fill_count == 3 and cargo.is_transportable_item(), "Full barrel queue waits")
	check(player.skill_controller.ultimate_energy == energy_before, "Automatic brewing input awards no player work energy")
	clear_runtime()

	# Trash follows the manual rule, including retaining reusable plates.
	for plated: bool in [false, true]:
		belt()
		var bin := preload("res://Scripts/Kitchen/TrashBin.gd").new()
		bin.position = CENTRE + Vector2(192, 0)
		main.add_child(bin)
		stop(bin)
		cargo = loose(CENTRE, Items.DISH_CRISP_PLATE_ID if plated else Items.TRASH_ID, &"", {"uses_plate": true} if plated else {})
		await settle()
		simulate(cargo)
		check(cargo.item_id == Items.DIRTY_PLATE_ID and not cargo.is_queued_for_deletion() if plated else cargo.is_queued_for_deletion(), "Trash keeps correct plate ownership, plated=%s" % plated)
		clear_runtime()

	# Audit every purchasable facility through the same shared input component.
	# Those without a meaningful item input simply reject, without activating.
	for entry: Dictionary in Catalog.ENTRIES:
		var node := make(StringName(entry.id))
		check(node.has_node("FacilityItemInput"), "Catalog facility has common input contract: %s" % entry.id)
		node.free()
	for id: StringName in [&"flyer", &"water_dispenser", &"net_rack", &"healing_spring", &"forklift", &"trap_rack", &"ballista"]:
		belt()
		var node := make(id)
		cargo = loose(CENTRE, Items.VEG_LEAF_ID)
		flow.magic_current = 9
		await settle()
		simulate(cargo)
		check(cargo.is_transportable_item() and flow.magic_current == 9, "Facility without item input does not activate: %s" % id)
		clear_runtime()

	clear_runtime()
	main.free()
	print("FACILITY ITEM INPUTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
