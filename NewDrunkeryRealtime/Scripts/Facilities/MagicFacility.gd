extends "res://Scripts/Facilities/FacilityBase.gd"

var blessing_time := 0.0
var healing_cooldowns: Dictionary = {}
var last_day := false
var extra_copies := 0
var regeneration_tick := 0.0

func destroy_surface_food() -> void:
	super.destroy_surface_food()
	blessing_time = 0

func _ready() -> void:
	super._ready()
	allows_battle_placement = facility_type in [&"net_rack", &"healing_spring"]
	last_day = is_day()

func _process(delta: float) -> void:
	super._process(delta)
	var day := is_day()
	if day != last_day:
		healing_cooldowns.clear()
	last_day = day
	for id: int in healing_cooldowns:
		healing_cooldowns[id] = maxf(float(healing_cooldowns[id]) - delta, 0)
	if active() and day and blessing_time > 0:
		blessing_time = maxf(blessing_time - delta * efficiency(), 0)
		if blessing_time <= 0 and not stored.is_empty():
			stored.payload["flame_blessed"] = true
			AudioCue.at(self, &"complete", -5.0)
	status.text = "%d" % ceili(blessing_time) if blessing_time > 0 else ("◆" if not stored.is_empty() else "")
	if facility_type == &"healing_spring":
		_regenerate_kitchen(delta)
	if facility_type == &"duplicator":
		_collect_raw_copies()
	if facility_type == &"fire_furnace":
		queue_redraw()

func _draw() -> void:
	if facility_type != &"fire_furnace":
		return
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
	if blessing_time > 0.0:
		for i in range(5):
			var angle := float(i) * TAU / 5.0 + pulse * 0.4
			var at := Vector2(cos(angle), sin(angle) * 0.55) * (32.0 + pulse * 8.0) + Vector2(0, -32)
			draw_circle(at, 4.0 + pulse * 2.0, Color(1.0, 0.72, 0.18, 0.8))
	if bool(stored.get("payload", {}).get("flame_blessed", false)):
		draw_circle(Vector2(0, -60), 9.0 + pulse * 3.0, Color(1.0, 0.84, 0.25, 0.78))

func can_receive_item(player: Node) -> bool:
	if preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(self):
		return false
	if not active() or not stored.is_empty() or not is_day():
		return false
	var item := Cargo.held(player)
	if facility_type == &"fire_furnace":
		return not item.is_empty() and Cargo.Items.is_dish(StringName(item.item_id)) and not bool(item.payload.get("flame_blessed", false))
	if facility_type == &"duplicator":
		return Cargo.copyable(item)
	return false

func receive_item_from_player(player: Node) -> bool:
	if not can_receive_item(player):
		return false
	var cost := _magic_cost(player)
	if not pay(player, cost):
		return false
	stored = Cargo.held(player)
	if facility_type == &"fire_furnace":
		blessing_time = 2.0 if Upgrades.has(self, &"furnace_time") else 6.0
		player.clear_held_item()
	else:
		extra_copies = 1 if Upgrades.has(self, &"duplicator_yield") else 0
		# The original stays in hand. Metadata, including the once-only energy
		# marker, is inherited; a small seasoning box never grows on copying.
		if StringName(stored.item_id) == Cargo.Items.SEASONING_BOX_ID:
			stored.payload.servings = mini(int(stored.payload.get("servings", 0)), 4)
		_collect_raw_copies()
	return true

func can_take_item(player: Node) -> bool:
	if not active():
		return false
	# Only the battlefield support facilities remain usable during night rest.
	# Other magic facilities keep their daytime-only gameplay rules.
	if not is_day() and facility_type not in [&"net_rack", &"healing_spring"]:
		return false
	if not stored.is_empty():
		return blessing_time <= 0 and super.can_take_item(player)
	return not player.is_holding_item() and facility_type in [&"flyer", &"water_dispenser", &"net_rack", &"healing_spring"]

func take_item_to_player(player: Node) -> bool:
	if not stored.is_empty():
		var copy := stored.duplicate(true)
		var taken := super.take_item_to_player(player) if blessing_time <= 0 else false
		if taken and stored.is_empty() and extra_copies > 0:
			extra_copies -= 1
			stored = copy
		return taken
	if not can_take_item(player):
		return false
	match facility_type:
		&"flyer":
			var reference: Node = refs()
			var flow: Node = reference.get_level_flow_controller() if reference != null else null
			if flow == null or not flow.can_summon_flyer_customer():
				player.show_hint("营业期间才能招揽客人")
				return false
			if not pay(player, _magic_cost(player)):
				return false
			return flow.summon_flyer_customer(1.0 + (0.1 if Upgrades.has(self, &"flyer_reward") else 0.0) + (0.1 if _has_blessing(player, "营销话术") else 0.0))
		&"water_dispenser", &"net_rack":
			if not pay(player, _magic_cost(player)):
				return false
			return Cargo.give(player, {"item_id": &"ice_water" if facility_type == &"water_dispenser" else &"magic_net", "payload": {"max_patience_water": Upgrades.has(self, &"water_power"), "net_duration_multiplier": 2.0 if Upgrades.has(self, &"net_duration") else 1.0}})
		&"healing_spring":
			var id := player.get_instance_id()
			if float(healing_cooldowns.get(id, 0)) > 0:
				player.show_hint("泉水冷却 %d秒" % ceili(healing_cooldowns[id]))
				return false
			if player.combat_controller.current_health >= player.get_current_max_health() or not pay(player, _magic_cost(player)):
				return false
			player.combat_controller.heal(roundi(player.get_current_max_health() * (1.0 if Upgrades.has(self, &"spring_heal") else 0.5)))
			healing_cooldowns[id] = 180.0
			return true
	return false

func get_interaction_button_prompt(_player: Node) -> String:
	if preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(self):
		return ""
	if not stored.is_empty():
		return "J 取出 / K 搬起" if blessing_time <= 0 else ""
	match facility_type:
		&"flyer": return "J 揽客 / K 搬起"
		&"water_dispenser": return "J 接水 / K 搬起"
		&"net_rack": return "J 取网 / K 搬起"
		&"healing_spring": return "J 治疗 / K 搬起"
		&"fire_furnace": return "J 赐福 / K 搬起"
	return "J 复制 / K 搬起"

func get_interaction_magic_costs_for_player(player: Node) -> Dictionary:
	return {"J": _magic_cost(player)} if stored.is_empty() else {}

func reset_state() -> void:
	super.reset_state()
	extra_copies = 0
	blessing_time = 0.0
	healing_cooldowns.clear()
	last_day = is_day()

func _magic_cost(player: Node) -> int:
	var base := preload("res://Scripts/Facilities/FacilityCatalog.gd").magic_cost(facility_type)
	if facility_type == &"duplicator":
		var item := Cargo.held(player) if player != null else {}
		base = 1 if not item.is_empty() and Cargo.Items.is_raw_state(StringName(item.get("process_state", &""))) and StringName(item.item_id) != Cargo.Items.SEASONING_BOX_ID else 2
	return Upgrades.magic_cost(self, facility_type, base)

func _collect_raw_copies() -> void:
	if facility_type != &"duplicator" or not active() or stored.is_empty() or not Upgrades.has(self, &"duplicator_collect"):
		return
	if preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(self): return
	var id := StringName(stored.item_id)
	if not Cargo.Items.is_ingredient(id) or not Cargo.Items.is_raw_state(StringName(stored.get("process_state", &""))): return
	var reference: Node = refs()
	var storage: Node = reference.get_storage_manager() if reference != null else null
	if storage == null: return
	storage.add_stock(id, 1 + extra_copies, &"fresh")
	stored = {}
	extra_copies = 0

func _regenerate_kitchen(delta: float) -> void:
	if not active() or not Upgrades.has(self, &"spring_regen") or preload("res://Scripts/Facilities/FacilityWorkPause.gd").is_paused(self):
		return
	var reference: Node = refs()
	var map: Node = reference.get_prototype_map() if reference != null else null
	if map == null: return
	regeneration_tick += delta
	if regeneration_tick < 1.0: return
	var seconds := floori(regeneration_tick)
	regeneration_tick -= seconds
	for actor: Node2D in get_tree().get_nodes_in_group("player"):
		if map.is_point_in_kitchen_zone(actor.global_position) and actor.get("combat_controller") != null:
			actor.combat_controller.heal(maxi(roundi(actor.get_current_max_health() * 0.01 * seconds), 1))

func _actor(carrier: Node) -> Node:
	if carrier == null: return null
	if carrier.has_method("get_blessing_controller"): return carrier
	var id := int(Cargo.held(carrier).get("payload", {}).get("serving_player_id", 0))
	return instance_from_id(id) if id > 0 and is_instance_id_valid(id) else null

func _has_blessing(carrier: Node, title: String) -> bool:
	var actor := _actor(carrier)
	return actor != null and actor.has_method("has_blessing_title") and actor.has_blessing_title(title)
