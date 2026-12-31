extends RefCounted

const ICON_SHADER = preload("res://ArtResource/Shaders/shop_icon.gdshader")
const UPGRADE_ICONS := {
	&"random_forge": preload("res://ArtResource/UI/Shop/random_forge.svg"),
	&"diamond_forge": preload("res://ArtResource/UI/Shop/diamond_forge.svg"),
	&"magic_capacity": preload("res://ArtResource/UI/Shop/magic_capacity.svg"),
	&"magic_regen": preload("res://ArtResource/UI/Shop/magic_regen.svg"),
	&"station_speed": preload("res://ArtResource/UI/Shop/station_speed.svg"),
}

static func texture_for(item: Dictionary) -> Texture2D:
	var type := StringName(item.get("type", &""))
	if type == &"plate":
		var items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
		return items.get_item_texture(items.PLATE_ID)
	if type == &"frozen_food":
		return preload("res://Scripts/Kitchen/ItemDefinitions.gd").get_item_texture(StringName(item.get("item_id", &"")))
	if type == &"kitchen_upgrade":
		var facility: StringName = item.get("facility_type", &"")
		if facility == &"goddess": return UPGRADE_ICONS.get(item.get("upgrade_id"))
		if facility == &"roast_station": return preload("res://ArtResource/Cooker/roast_station.svg")
		if facility == &"grind_station": return preload("res://ArtResource/Cooker/grind_station.svg")
	if type == &"stat":
		return UPGRADE_ICONS.get(StringName(item.get("upgrade_id", item.get("id", &""))))
	var id := StringName(item.get("facility_type", &"forklift"))
	var path := "res://ArtResource/Facilities/%s.svg" % id
	if id == &"prep_table":
		path = "res://ArtResource/Restaurant/prep_table.svg"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

static func icon_for(item: Dictionary) -> TextureRect:
	var icon := TextureRect.new()
	icon.name = "ProductIcon"
	icon.texture = texture_for(item)
	icon.custom_minimum_size = Vector2(84, 84)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.tooltip_text = String(item.get("title", ""))
	var mat := ShaderMaterial.new()
	mat.shader = ICON_SHADER
	icon.material = mat
	return icon
