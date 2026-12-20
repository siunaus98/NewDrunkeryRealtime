extends SceneTree

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func stop_ticks(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child: Node in node.get_children():
		stop_ticks(child)

func run() -> void:
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	await physics_frame
	paused = false
	stop_ticks(main)
	var actor: Node2D = main.get_node("Player")
	var station: Node2D = main.get_node("AssemblyStation")
	var states: Array[StringName] = [Items.PROCESS_STATE_ROAST_RARE, Items.PROCESS_STATE_ROAST_MEDIUM, Items.PROCESS_STATE_ROAST_WELL, Items.PROCESS_STATE_GRIND_COARSE, Items.PROCESS_STATE_GRIND_FINE, Items.PROCESS_STATE_CUT]
	actor.clear_held_item()
	for state: StringName in states:
		station.reset_state()
		var id: StringName = Items.MEAT_RED_ID if Items.get_process_family(state) == &"roast" else Items.RICE_ID
		check(actor.pick_up_item(id, Items.get_item_texture(id), state), "Prepared food picked up")
		check(station.receive_item_from_player(actor), "Prepared food placed into station")
		for highlighted: bool in [false, true]:
			station.set_pickup_drop_highlight(highlighted)
			var sprite: Sprite2D = station.item_sprites.get_child(0)
			var badge := sprite.get_node_or_null("MaturityBadge") as Sprite2D
			if state == Items.PROCESS_STATE_CUT:
				check(badge == null and sprite.get_node("ProcessStateMark").visible, "Cut food retains the X mark")
			else:
				check(badge != null and badge.is_visible_in_tree(), "Roast/grind level has a visible badge")
				if badge != null:
					check(badge.texture == Items.get_process_icon_texture(state), "Badge shows exact preparation level")
					check(badge.modulate == Color.WHITE, "Food tint does not tint badge")
			check(sprite.self_modulate == Items.get_item_modulate(state, id), "Food retains its maturity tint")
		var sprite: Sprite2D = station.item_sprites.get_child(0)
		actor.global_position = sprite.global_position - actor.interaction_origin_offset
		check(station.take_item_to_player(actor), "Prepared food can be retrieved")
		check(actor.get_held_item_process_state() == state, "Retrieval preserves exact preparation level")
		actor.clear_held_item()
	station._apply_back_sorting()
	check(station.item_layer.z_index > station.top_sprite.z_index, "Badges render above worktop from behind")
	check(station.item_sprites.get_child_count() == 0, "Taking all food removes all badges")
	main.queue_free()
	await process_frame
	print("ASSEMBLY MATURITY: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
