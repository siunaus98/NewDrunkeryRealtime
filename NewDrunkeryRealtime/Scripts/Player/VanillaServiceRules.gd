extends RefCounted

## Synchronous service hooks. Tokens live in the run snapshot, never on a
## duplicated ingredient alone; processing/refunds cannot duplicate a payout.
const TOKEN_KEY := "divine_ingredient_tokens"
const Defs = preload("res://Scripts/Player/VanillaSkillDefs.gd")

static func controller(actor: Node) -> RefCounted:
	if not is_instance_valid(actor): return null
	var skills: Variant = actor.get("skill_controller")
	return skills if skills != null and skills.divinity != null else null

static func patience_frozen(tree: SceneTree) -> bool:
	for actor: Node in tree.get_nodes_in_group("player"):
		var skills := controller(actor)
		if skills != null and skills.big.remaining > 0.0 and Defs.big_index(skills.big.variant_id) == 4 and skills.divinity.active(): return true
	return false

static func indirect_kill(actor: Node, target: Node) -> void:
	var skills := controller(actor)
	if skills != null and is_instance_valid(target) and bool(target.get("is_dead")):
		skills.divinity.add_power(Defs.region_power(StringName(target.get_meta("spawn_region", &"near"))))

static func collect_tokens(value: Variant) -> Array[String]:
	var found: Array[String] = []
	_collect(value, found)
	return found

static func _collect(value: Variant, found: Array[String]) -> void:
	if value is Dictionary:
		for key: Variant in value:
			if String(key) == TOKEN_KEY:
				for token: Variant in value[key]:
					if not found.has(String(token)): found.append(String(token))
			elif value[key] is Dictionary or value[key] is Array:
				_collect(value[key], found)
	elif value is Array:
		for entry: Variant in value: _collect(entry, found)

static func assembled(source: Variant) -> Dictionary:
	var tokens := collect_tokens(source)
	for token: String in tokens:
		var owner_id := token.get_slice(":", 0).to_int()
		var actor: Node = instance_from_id(owner_id) if is_instance_id_valid(owner_id) else null
		var skills := controller(actor)
		if skills == null: continue
		var registry: Dictionary = skills.divinity.progression().divine_ingredient_tokens
		if registry.has(token): registry[token]["made"] = true
	return {TOKEN_KEY: tokens} if not tokens.is_empty() else {}

static func reward_order(tree: SceneTree, source: Dictionary, actor: Node) -> Dictionary:
	var result := source.duplicate(true)
	if bool(source.get("rewards_disabled", false)): return result
	var bonus := Vector2.ZERO
	for member: Node in tree.get_nodes_in_group("player"):
		var skills := controller(member)
		if skills == null or not skills.divinity.active(): continue
		var feast: Vector2 = skills.big.reward_bonus()
		bonus.x = maxf(bonus.x, feast.x)
		bonus.y = maxf(bonus.y, feast.y)
	var actor_skills := controller(actor)
	if actor_skills != null:
		bonus += Vector2.ONE * actor_skills.small.consume_category_bonus(StringName(source.get("dish_item_id", &"")))
	# A token can only be claimed by the first real paid serving, even if an
	# ingredient was portioned, passed to a teammate, refunded or copied.
	for token: String in collect_tokens(source):
		var owner_id := token.get_slice(":", 0).to_int()
		var owner: Node = instance_from_id(owner_id) if is_instance_id_valid(owner_id) else null
		var skills := controller(owner)
		if skills == null or not skills.divinity.active(): continue
		var registry: Dictionary = skills.divinity.progression().divine_ingredient_tokens
		if not registry.has(token) or bool(registry[token].get("claimed", false)): continue
		var data: Dictionary = registry[token]
		data.claimed = true
		var enhanced: bool = bool(data.enhanced)
		var timely: bool = bool(data.get("made", false)) and skills.divinity.clock - float(data.created) <= 35.0
		bonus += Vector2.ONE * (0.5 if enhanced and timely else (0.3 if enhanced else 0.2))
		if enhanced and timely: _queue_power(result, owner_id, 20.0 + (6.0 if bool(data.random_upgrade) else 0.0))
	for key: String in ["gold_reward", "xp_reward"]:
		result[key] = roundi(float(result.get(key, 0)) * (1.0 + (bonus.x if key == "gold_reward" else bonus.y)))
	return result

static func _queue_power(result: Dictionary, owner_id: int, amount: float) -> void:
	var pending: Array = result.get("vanilla_pending_power", [])
	pending.append({"owner": owner_id, "power": amount})
	result["vanilla_pending_power"] = pending

static func after_served(tree: SceneTree, order: Dictionary, actor: Node) -> void:
	if bool(order.get("rewards_disabled", false)): return
	for entry: Dictionary in order.get("vanilla_pending_power", []):
		var owner_id := int(entry.owner)
		var skills := controller(instance_from_id(owner_id) if is_instance_id_valid(owner_id) else null)
		if skills != null: skills.divinity.add_power(float(entry.power))
	for member: Node in tree.get_nodes_in_group("player"):
		var skills := controller(member)
		if skills == null: continue
		var amount := Defs.serve_power(StringName(order.get("dish_item_id", &""))) * (1.0 if member == actor else 0.5)
		skills.divinity.add_power(amount)
		skills.small.on_served(order, actor)
		skills.big.on_served(actor)
