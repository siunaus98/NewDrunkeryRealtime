extends Button

## Both the recipe library and today's menu use the same complete recipe view.
## Flow wrapping contributes to the card height instead of clipping ingredients.
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Recipe = preload("res://Scripts/UI/RecipePresentation.gd")

var content: VBoxContainer
var recipe_icons: Control
var inset: MarginContainer
var padding := 10
var minimum_height := 120.0

func configure(id: StringName, compact: bool, chosen: bool = false, menu_slot: bool = false, boss_locked: bool = false) -> void:
	set_meta("dish_id", id)
	set_meta("boss_locked", boss_locked)
	focus_mode = Control.FOCUS_NONE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	padding = 8 if compact or menu_slot else 12
	minimum_height = 112.0 if menu_slot else (120.0 if compact else 138.0)
	custom_minimum_size.y = minimum_height
	inset = MarginContainer.new()
	inset.name = "CardInset"
	for edge in ["left", "right", "top", "bottom"]: inset.add_theme_constant_override("margin_" + edge, padding)
	add_child(inset)
	inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 8 if compact else 10)
	inset.add_child(content)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	content.add_child(header)
	var icon := TextureRect.new()
	icon.texture = Items.get_item_texture(id)
	icon.custom_minimum_size = Vector2.ONE * (38 if menu_slot else 40 if compact else 50)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header.add_child(icon)
	var text_column := VBoxContainer.new()
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_column.alignment = BoxContainer.ALIGNMENT_CENTER
	text_column.add_theme_constant_override("separation", 1)
	header.add_child(text_column)
	var title := Label.new()
	title.name = "DishName"
	title.text = Items.get_item_display_name(id)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 18 if compact or menu_slot else 21)
	text_column.add_child(title)
	var tier := clampi(Items.get_dish_difficulty(id) - 1, 0, 2)
	var level := Label.new()
	level.text = ["初级", "中级", "高级"][tier]
	level.add_theme_font_size_override("font_size", 15 if compact else 17)
	level.modulate = [Color("dddfd3"), Color("8dbee8"), Color("e9c371")][tier]
	text_column.add_child(level)
	if chosen:
		var tick := Label.new()
		tick.text = "✓"
		tick.add_theme_font_size_override("font_size", 22)
		header.add_child(tick)
	if boss_locked:
		var lock_badge := preload("res://Scripts/UI/BossMenuLockBadge.gd").new()
		lock_badge.name = "BossLockBadge"
		lock_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tooltip_text = "BOSS指定 · 当日不可移除或替换"
		header.add_child(lock_badge)
	recipe_icons = Recipe.build_recipe(id, false, 0.68 if compact else 0.72 if menu_slot else 0.82)
	content.add_child(recipe_icons)
	content.add_child(preload("res://Scripts/UI/DishBaseRewards.gd").build(id, 17 if compact or menu_slot else 20))
	_ignore_mouse(inset)
	content.minimum_size_changed.connect(_queue_fit)
	resized.connect(_queue_fit)
	_queue_fit()

func _queue_fit() -> void:
	_fit_height.call_deferred()

func _fit_height() -> void:
	if not is_inside_tree() or is_queued_for_deletion(): return
	var required := maxf(minimum_height, ceilf(content.get_combined_minimum_size().y) + padding * 2)
	if not is_equal_approx(custom_minimum_size.y, required):
		custom_minimum_size.y = required

static func _ignore_mouse(node: Node) -> void:
	if node is Control: node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children(): _ignore_mouse(child)
