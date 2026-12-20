extends RefCounted

const ItemDefinitions = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const CarryItemRules = preload("res://Scripts/Kitchen/CarryItemRules.gd")

# Reads a detached item snapshot and only writes the supplied visual nodes.
static func update_item(item_sprite: Sprite2D, state_mark: Node2D, item: Dictionary, style: Dictionary) -> void:
	if item_sprite == null:
		return
	var has_item: bool = bool(item.has_item)
	var item_id: StringName = StringName(item.item_id)
	var state: StringName = StringName(item.process_state)
	var highlighted: bool = bool(item.highlighted)
	item_sprite.visible = has_item
	item_sprite.texture = item.texture
	item_sprite.scale = style.highlight_scale if highlighted else style.normal_scale
	var state_modulate: Color = ItemDefinitions.get_item_modulate(state, item_id)
	item_sprite.modulate = state_modulate * (style.highlight_modulate if highlighted else style.normal_modulate)
	if is_instance_valid(state_mark):
		state_mark.scale = item_sprite.scale
		if ItemDefinitions.get_process_family(state) == &"grind":
			var data: Dictionary = CarryItemRules.seasoning(item_id, state)
			if int(item.batch_servings) >= 0:
				data["servings"] = int(item.batch_servings)
			item_sprite.texture = ItemDefinitions.get_item_texture(ItemDefinitions.SEASONING_BOX_ID)
			state_mark.call("set_item_data", ItemDefinitions.SEASONING_BOX_ID, &"", data, has_item)
		else:
			state_mark.call("set_item_data", item_id, state, {}, has_item)
