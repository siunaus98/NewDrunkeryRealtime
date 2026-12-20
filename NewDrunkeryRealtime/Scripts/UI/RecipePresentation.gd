extends RefCounted

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const BREW_BADGE = preload("res://ArtResource/UI/brew_badge.svg")

static func add_brew_badge(icon: Control, badge_size: float = 18.0) -> TextureRect:
	var badge := TextureRect.new()
	badge.name = "BrewBadge"
	badge.texture = BREW_BADGE
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.add_child(badge)
	badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	badge.offset_left = -badge_size
	badge.offset_top = -badge_size
	return badge

static func _icon(parent: Node, texture: Texture2D, tip: String, extent: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = Vector2.ONE * extent
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.tooltip_text = tip
	parent.add_child(icon)
	return icon

static func _bracket(parent: Node, value: String) -> void:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", 32)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)

static func build_recipe(dish_id: StringName, disabled: bool = false, visual_scale: float = 1.0) -> Control:
	var flow := HFlowContainer.new()
	flow.name = "RecipeIcons"
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", roundi(12 * visual_scale))
	flow.add_theme_constant_override("v_separation", roundi(8 * visual_scale))
	if disabled:
		flow.modulate.a = 0.5
	for entry: Dictionary in Items.get_display_recipe_for_dish(dish_id):
		var item_id := StringName(entry.get("item_id", &""))
		for portion in range(maxi(int(entry.get("count", 1)), 1)):
			var group := VBoxContainer.new()
			group.name = "Portion"
			group.set_meta("item_id", item_id)
			group.add_theme_constant_override("separation", 2)
			flow.add_child(group)
			var ingredients := HBoxContainer.new()
			ingredients.alignment = BoxContainer.ALIGNMENT_CENTER
			ingredients.add_theme_constant_override("separation", 1)
			group.add_child(ingredients)
			var ingredient := _icon(ingredients, Items.get_item_texture(item_id), Items.get_item_display_name(item_id), 60 * visual_scale)
			if StringName(entry.get("source", &"")) == &"barrel":
				ingredient.custom_minimum_size = Vector2(76, 76) * visual_scale
				add_brew_badge(ingredient, 24 * visual_scale)
			elif Items.is_barrel_drink(item_id):
				_bracket(ingredients, "(")
				var raw_id := Items.get_barrel_input_item_id(item_id)
				var raw := _icon(ingredients, Items.get_item_texture(raw_id), Items.get_item_display_name(raw_id), 48 * visual_scale)
				add_brew_badge(raw, 20 * visual_scale)
				_bracket(ingredients, ")")
			var states := HBoxContainer.new()
			states.alignment = BoxContainer.ALIGNMENT_CENTER
			states.add_theme_constant_override("separation", 1)
			group.add_child(states)
			for state: StringName in Items.get_recipe_entry_process_states(entry):
				var texture := Items.get_process_icon_texture(state)
				if texture != null:
					_icon(states, texture, Items.get_process_display_name(state), 26 * visual_scale)
	return flow
