extends PanelContainer

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Recipe = preload("res://Scripts/UI/RecipePresentation.gd")
const Style = preload("res://Scripts/UI/AtelierStyle.gd")
const HOLD_SECONDS := 2.0
const TRAVEL_SECONDS := 0.65
var current_ids: Array[StringName] = []
var row: HBoxContainer
var title_label: Label
var compact_mode := true
var dish_names: Array[Label] = []
var dish_icons: Array[TextureRect] = []
var recipe_views: Array[Control] = []
var intro_elapsed := -1.0
var viewport_extent := Vector2(1920, 1080)
var dock_bottom := 850.0
var dock_left := 28.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", Style.panel())
	var margin := MarginContainer.new()
	for edge: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 12)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var title := Label.new()
	title_label = title
	title.text = "今日热门 · 提前备菜"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color("f4d796"))
	column.add_child(title)
	row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	_ignore_mouse(self)
	resized.connect(_update_placement)
	minimum_size_changed.connect(_queue_fit)
	set_process(false)

func set_dishes(ids: Array[StringName]) -> void:
	if ids == current_ids: return
	current_ids = ids.duplicate()
	dish_names.clear()
	dish_icons.clear()
	recipe_views.clear()
	for child: Node in row.get_children():
		row.remove_child(child)
		child.queue_free()
	for id: StringName in ids:
		var card := PanelContainer.new()
		card.name = "PopularRecipeCard"
		card.set_meta("dish_id", id)
		card.custom_minimum_size.x = 256
		card.add_theme_stylebox_override("panel", Style.panel())
		row.add_child(card)
		var margin := MarginContainer.new()
		for edge: String in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + edge, 10)
		card.add_child(margin)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 8)
		margin.add_child(column)
		var header := HBoxContainer.new()
		header.alignment = BoxContainer.ALIGNMENT_CENTER
		header.add_theme_constant_override("separation", 8)
		column.add_child(header)
		var icon := TextureRect.new()
		icon.texture = Items.get_item_texture(id)
		icon.custom_minimum_size = Vector2(40, 40)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		header.add_child(icon)
		dish_icons.append(icon)
		var name_label := Label.new()
		name_label.text = Items.get_item_display_name(id)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.add_theme_font_size_override("font_size", 22)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		header.add_child(name_label)
		dish_names.append(name_label)
		var recipe := Recipe.build_recipe(id, false, 0.72)
		recipe.name = "PopularRecipeIcons"
		column.add_child(recipe)
		recipe_views.append(recipe)
		_ignore_mouse(card)
	# Both announcement and dock retain all processing and drink-source icons.
	_apply_presentation()

func present(ids: Array[StringName]) -> void:
	compact_mode = false
	set_dishes(ids)
	_apply_presentation()
	intro_elapsed = 0.0
	show()
	z_index = 20
	set_process(true)
	_update_placement()

func layout_in(extent: Vector2, bottom: float, left: float) -> void:
	viewport_extent = extent
	dock_bottom = bottom
	dock_left = left
	_update_placement()

func _process(delta: float) -> void:
	if not is_visible_in_tree() or get_tree().paused: return
	intro_elapsed += delta
	_update_placement()
	if intro_elapsed >= HOLD_SECONDS + TRAVEL_SECONDS:
		intro_elapsed = -1.0
		compact_mode = true
		_apply_presentation()
		z_index = 0
		set_process(false)

func _apply_presentation() -> void:
	title_label.text = "今日热菜" if compact_mode else "今日热门 · 提前备菜"
	for label: Label in dish_names:
		label.visible = not compact_mode
	for icon: TextureRect in dish_icons:
		icon.custom_minimum_size = Vector2.ONE * (48 if compact_mode else 40)
	for recipe: Control in recipe_views:
		recipe.add_theme_constant_override("h_separation", 4 if compact_mode else 9)
		recipe.add_theme_constant_override("v_separation", 8 if compact_mode else 6)
		for portion: Node in recipe.get_children():
			for index in range(portion.get_child_count()):
				for icon: Node in portion.get_child(index).get_children():
					if not icon is TextureRect: continue
					if not icon.has_meta("expanded_icon_size"):
						icon.set_meta("expanded_icon_size", icon.custom_minimum_size)
					var original: Vector2 = icon.get_meta("expanded_icon_size")
					# Recover HUD legibility without enlarging the opening cards:
					# ingredients +25%, processing/maturity markers +80% at the dock.
					icon.custom_minimum_size = original * ((1.25 if index == 0 else 1.8) if compact_mode else 1.0)
	_queue_fit()

func _queue_fit() -> void:
	_fit_content.call_deferred()

func _fit_content() -> void:
	if not is_inside_tree() or is_queued_for_deletion(): return
	size = get_combined_minimum_size()
	_update_placement()

func _update_placement() -> void:
	if not is_inside_tree() or size.x <= 0.0: return
	var compact_scale := minf(0.72, minf(viewport_extent.x * 0.47, 600.0) / size.x)
	var expanded_scale := minf(1.0, (viewport_extent.x - 56.0) / size.x)
	var dock := Vector2(dock_left, dock_bottom - size.y * compact_scale)
	var center := (viewport_extent - size * expanded_scale) * 0.5
	var blend := 1.0 if intro_elapsed < 0.0 else smoothstep(HOLD_SECONDS, HOLD_SECONDS + TRAVEL_SECONDS, intro_elapsed)
	scale = Vector2.ONE * lerpf(expanded_scale, compact_scale, blend)
	position = center.lerp(dock, blend)

static func _ignore_mouse(node: Node) -> void:
	if node is Control: node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children(): _ignore_mouse(child)
