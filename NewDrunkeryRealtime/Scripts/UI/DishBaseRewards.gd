extends RefCounted

static func build(dish_id: StringName, font_size: int = 20) -> HBoxContainer:
	var items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
	var row := HBoxContainer.new()
	row.name = "DishBaseRewards"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	row.tooltip_text = "基础金币 / 经验收益"
	row.set_meta("gold", items.get_dish_gold_reward(dish_id))
	row.set_meta("xp", items.get_dish_xp_reward(dish_id))
	for kind in ["gold", "xp"]:
		var icon: Control
		if kind == "gold":
			icon = preload("res://Scripts/UI/CurrencyIcon.gd").new()
		else:
			var texture := TextureRect.new()
			texture.texture = preload("res://ArtResource/Effects/reward_mote.svg")
			texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			texture.modulate = Color("86baf5")
			icon = texture
		icon.custom_minimum_size = Vector2.ONE * (font_size + 4)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var value := Label.new()
		value.text = str(row.get_meta(kind))
		value.add_theme_font_size_override("font_size", font_size)
		value.modulate = Color("edce89") if kind == "gold" else Color("86baf5")
		row.add_child(value)
	return row
