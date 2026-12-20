extends VBoxContainer

const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Rules = preload("res://Scripts/Core/MenuPlanRules.gd")
const RecipeCard = preload("res://Scripts/UI/MenuRecipeCard.gd")
const Keys = preload("res://Scripts/Input/GameKeys.gd")
const Audio = preload("res://Scripts/Audio/AudioCue.gd")
const Style = preload("res://Scripts/UI/AtelierStyle.gd")

signal saved(ids: Array[StringName], start_requested: bool)
signal menu_changed(ids: Array[StringName])
signal cancelled

var progression: RefCounted
var draft: Array[StringName] = []
var original: Array[StringName] = []
var available: Array[StringName] = []
var boss_menu_dish_ids: Array[StringName] = []
var category_index := 0
var cursor := 0
var area := 1 # Categories, library, selected menu.
var pending_dish: StringName = &""
var pending_slot := -1
var confirm_open := false
var confirm_released := true
var confirm_frame := -1
var start_after_save := false
var compact := false
var title_label: Label
var goal_label: Label
var ingredient_row: HBoxContainer
var bonus_label: Label
var flavor_heading: Label
var category_column: VBoxContainer
var cards: GridContainer
var card_buttons: Array[Button] = []
var library_scroll: ScrollContainer
var slots: VBoxContainer
var slot_buttons: Array[Button] = []
var slot_ids: Array[StringName] = []
var slot_categories: Array[StringName] = []
var selected_scroll: ScrollContainer
var library_column: VBoxContainer
var message_label: Label
var back_button: Button
var confirmation: PanelContainer
var body: HBoxContainer
var side_panel: PanelContainer
var category_buttons: Array[Button] = []
var footer: HBoxContainer
var popular_label: Label

func _ready() -> void:
	name = "DailyMenuPlanner"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)
	_build()
	get_viewport().size_changed.connect(_on_viewport_changed)

func open(state: RefCounted, boss_mechanism_id: StringName = &"") -> void:
	progression = state
	available = Rules.normalize(state.get_unlocked_dish_ids())
	original = state.get_menu_dish_ids()
	draft = Rules.normalize(original)
	# Old snapshots can contain six drinks. Preserve them in the library and
	# retain the first three on the draft; no recipe is forgotten.
	for category in Rules.CATEGORIES:
		var category_dishes := Rules.category_ids(draft, category)
		for id in category_dishes.slice(int(Rules.CAPACITIES[category])): draft.erase(id)
	if Rules.is_first_day_fixed(state.day_index): draft = Rules.INITIAL.duplicate()
	boss_menu_dish_ids = state.get_or_create_boss_menu_selection(boss_mechanism_id, draft) if state.has_method("get_or_create_boss_menu_selection") else []
	for id: StringName in boss_menu_dish_ids:
		if id not in available: available.append(id)
	draft = Rules.normalize(state.get_menu_dish_ids())
	category_index = 0
	cursor = 0
	area = 1
	pending_dish = &""
	confirm_open = false
	start_after_save = false
	confirm_released = not Input.is_action_pressed("ui_confirm")
	confirm_frame = Engine.get_process_frames()
	visible = true
	library_scroll.scroll_vertical = 0
	selected_scroll.scroll_vertical = 0
	_refresh_all()

func _build() -> void:
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 20)
	add_child(heading)
	title_label = _label("", 34)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title_label)
	var preview := _label("有味 · 收益预览", 21)
	flavor_heading = preview
	preview.modulate = Color("e9ca8f")
	heading.add_child(preview)
	var start_space := Control.new()
	start_space.custom_minimum_size.x = 285
	heading.add_child(start_space)
	goal_label = _label("", 22)
	add_child(goal_label)
	popular_label = _label("", 18)
	popular_label.name = "PopularDishesPreview"
	popular_label.modulate = Color("f4d796")
	add_child(popular_label)
	var flavors := HBoxContainer.new()
	flavors.add_theme_constant_override("separation", 14)
	add_child(flavors)
	ingredient_row = HBoxContainer.new()
	ingredient_row.add_theme_constant_override("separation", 5)
	ingredient_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flavors.add_child(ingredient_row)
	bonus_label = _label("", 22)
	bonus_label.modulate = Color("f4d796")
	flavors.add_child(bonus_label)
	body = HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)
	category_column = VBoxContainer.new()
	category_column.custom_minimum_size = Vector2(130, 0)
	category_column.add_theme_constant_override("separation", 12)
	body.add_child(category_column)
	for index in range(Rules.CATEGORIES.size()):
		var button := _button("", _category_pressed.bind(index))
		button.custom_minimum_size.y = 76
		category_column.add_child(button)
		category_buttons.append(button)
	var library := VBoxContainer.new()
	library_column = library
	library.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	library.size_flags_stretch_ratio = 1.18
	library.add_theme_constant_override("separation", 10)
	body.add_child(library)
	var library_heading := _label("本局菜谱", 24)
	library.add_child(library_heading)
	library_scroll = ScrollContainer.new()
	library_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	library_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	library_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	library.add_child(library_scroll)
	cards = GridContainer.new()
	cards.columns = 3
	cards.add_theme_constant_override("h_separation", 10)
	cards.add_theme_constant_override("v_separation", 10)
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	library_scroll.add_child(cards)
	side_panel = PanelContainer.new()
	side_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_panel.size_flags_stretch_ratio = 1.0
	side_panel.add_theme_stylebox_override("panel", Style.panel())
	body.add_child(side_panel)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 8)
	_inset(side_panel, 16).add_child(side)
	side.add_child(_label("当日菜单", 26))
	selected_scroll = ScrollContainer.new()
	selected_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	selected_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(selected_scroll)
	slots = VBoxContainer.new()
	slots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots.add_theme_constant_override("separation", 5)
	selected_scroll.add_child(slots)
	message_label = _label("", 20)
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(message_label)
	footer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	add_child(footer)
	var hint := _label(Keys.text("Space 选择 / 确认 · K 返回"), 20)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(hint)
	back_button = _button(Keys.text("K 返回"), _cancel)
	back_button.custom_minimum_size = Vector2(120, 44)
	footer.add_child(back_button)

func _refresh_all() -> void:
	compact = get_viewport_rect().size.x < 1500
	add_theme_constant_override("separation", 8 if compact else 12)
	cards.columns = 2
	side_panel.custom_minimum_size.x = 0
	category_column.custom_minimum_size.x = 100 if compact else 130
	for button in category_buttons:
		button.custom_minimum_size.y = 60 if compact else 76
	title_label.add_theme_font_size_override("font_size", 28 if compact else 34)
	title_label.text = "第%d日 · %s" % [progression.day_index + 1, "固定菜单" if Rules.is_first_day_fixed(progression.day_index) else "搭配菜单"]
	_refresh_categories()
	_refresh_cards()
	_refresh_slots()
	_refresh_summary()
	_update_focus()

func _refresh_categories() -> void:
	for index in range(Rules.CATEGORIES.size()):
		var category: StringName = Rules.CATEGORIES[index]
		var count := Rules.category_ids(draft, category).size()
		category_buttons[index].text = "%s\n%d / %d%s" % [Rules.NAMES[category], count, Rules.CAPACITIES[category], " 可选" if category == &"dessert" else ""]
		category_buttons[index].add_theme_font_size_override("font_size", 18 if compact else 22)
		_apply_button(category_buttons[index], index == category_index, false)

func _category_pressed(index: int) -> void:
	if confirm_open or pending_dish != &"": return
	Audio.play_ui(&"ui_tab")
	category_index = index
	cursor = 0
	area = 1
	library_scroll.scroll_vertical = 0
	_refresh_categories()
	_refresh_cards()
	_update_focus()

func _visible_ids() -> Array[StringName]:
	var result := Rules.category_ids(available, Rules.CATEGORIES[category_index])
	result.sort_custom(func(a: StringName, b: StringName) -> bool:
		var tier_a := Items.get_dish_difficulty(a)
		var tier_b := Items.get_dish_difficulty(b)
		return String(a) < String(b) if tier_a == tier_b else tier_a < tier_b)
	return result

func _refresh_cards() -> void:
	_clear(cards)
	card_buttons.clear()
	var ids := _visible_ids()
	cursor = clampi(cursor, 0, maxi(ids.size() - 1, 0)) if area == 1 else cursor
	if ids.is_empty():
		cards.add_child(_label("尚未解锁 · 甜品可留空" if Rules.CATEGORIES[category_index] == &"dessert" else "尚未解锁", 22))
	for index in range(ids.size()):
		var id: StringName = ids[index]
		var button := RecipeCard.new()
		button.configure(id, compact, id in draft)
		button.pressed.connect(_dish_pressed.bind(id), CONNECT_DEFERRED)
		button.mouse_entered.connect(_hover_dish.bind(index, id))
		cards.add_child(button)
		card_buttons.append(button)
		_apply_button(button, area == 1 and index == cursor, id in draft)

func _hover_dish(index: int, _id: StringName) -> void:
	if pending_dish != &"" or confirm_open: return
	area = 1
	cursor = index
	_update_focus(false)

func _dish_pressed(id: StringName) -> void:
	if confirm_open or pending_dish != &"": return
	Audio.play_ui()
	if Rules.is_first_day_fixed(progression.day_index): return
	if id in draft:
		if id in boss_menu_dish_ids:
			message_label.text = "BOSS指定 · 不可移除"
			message_label.show()
			return
		draft.erase(id)
	else:
		var category := Items.get_item_category(id)
		if Rules.category_ids(draft, category).size() >= int(Rules.CAPACITIES[category]):
			pending_dish = id
			area = 2
			pending_slot = 0
			cursor = 0
			_refresh_slots()
			_update_focus()
			message_label.text = "选择要替换的%s · K 返回" % Rules.NAMES[category]
			message_label.show()
			return
		draft.append(id)
	draft = Rules.normalize(draft)
	_persist_changes()
	_refresh_all()

func _refresh_slots() -> void:
	_clear(slots)
	slot_buttons.clear()
	slot_ids.clear()
	slot_categories.clear()
	slots.add_theme_constant_override("separation", 8)
	for category in Rules.CATEGORIES:
		var ids := Rules.category_ids(draft, category)
		if pending_dish != &"" and Items.get_item_category(pending_dish) != category: continue
		var heading := _label("%s  %d/%d" % [Rules.NAMES[category], ids.size(), Rules.CAPACITIES[category]], 18 if compact else 20)
		heading.modulate = Color("d9bd88")
		slots.add_child(heading)
		var grid := GridContainer.new()
		grid.name = "Selected_%s" % category
		grid.columns = 1 if compact else 2
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		slots.add_child(grid)
		for index in range(int(Rules.CAPACITIES[category])):
			var id: StringName = ids[index] if index < ids.size() else &""
			var button: Button
			if id != &"":
				button = RecipeCard.new()
				button.configure(id, compact, false, true, id in boss_menu_dish_ids)
				button.pressed.connect(_slot_pressed.bind(id, category), CONNECT_DEFERRED)
			else:
				button = _button("不选甜品" if category == &"dessert" else "待选择", _slot_pressed.bind(id, category))
				button.custom_minimum_size.y = 44
			grid.add_child(button)
			slot_ids.append(id)
			slot_categories.append(category)
			slot_buttons.append(button)
			button.mouse_entered.connect(_hover_slot.bind(slot_buttons.size() - 1))
			_apply_button(button, false, id in boss_menu_dish_ids)

func _hover_slot(index: int) -> void:
	if confirm_open: return
	area = 2
	cursor = index
	_update_focus(false)

func _slot_pressed(id: StringName, category: StringName) -> void:
	if confirm_open or Rules.is_first_day_fixed(progression.day_index): return
	if id in boss_menu_dish_ids:
		message_label.text = "BOSS指定 · 不可移除"
		message_label.show()
		return
	Audio.play_ui()
	if pending_dish != &"":
		if Items.get_item_category(pending_dish) != category or id == &"": return
		draft[draft.find(id)] = pending_dish
		pending_dish = &""
		pending_slot = -1
		area = 1
		cursor = 0
	else:
		if id != &"": draft.erase(id)
		category_index = Rules.CATEGORIES.find(category)
		area = 1
		cursor = 0
	draft = Rules.normalize(draft)
	_persist_changes()
	_refresh_all()

func _persist_changes() -> bool:
	for locked_id: StringName in boss_menu_dish_ids:
		if locked_id not in draft: return false
	if not Rules.inspect(draft, available, progression.day_index).composition_valid:
		return false
	if draft != progression.get_menu_dish_ids():
		menu_changed.emit(draft.duplicate())
	return true

func can_start_business() -> bool:
	return pending_dish == &"" and not confirm_open and boss_menu_dish_ids.all(func(id: StringName) -> bool: return id in draft) and bool(Rules.inspect(draft, available, progression.day_index).valid)

func _refresh_summary() -> void:
	var popular: Array[StringName] = []
	if progression.daily_popular_dishes.has(str(progression.day_index)):
		popular = progression.get_popular_dishes()
	var names: PackedStringArray = []
	for id: StringName in popular: names.append(Items.get_item_display_name(id))
	popular_label.text = "今日热菜：备菜开始时揭晓" if popular.is_empty() else "今日热菜：%s" % "、".join(names)
	popular_label.add_theme_font_size_override("font_size", 16 if compact else 18)
	popular_label.tooltip_text = "至少一半的点单从两道热菜中等概率抽取，其余按当日规则点单。"
	var report := Rules.inspect(draft, available, progression.day_index)
	flavor_heading.text = "有味 · 最终日助力" if progression.day_index == 6 else "有味 · 收益预览"
	var needed: Dictionary = report.required
	goal_label.text = "第一日菜单固定" if Rules.is_first_day_fixed(progression.day_index) else "搭配目标   中高级 %d/%d   ·   高级 %d/%d   （甜品不计）" % [report.mixed, needed.mixed, report.high, needed.high]
	goal_label.modulate = Color("e5d7b7") if report.tier_valid else Color("efc086")
	goal_label.tooltip_text = "第3日：2中高级；第4日：3中高级；第5日：3中高级含1高级；第6日：3中高级含2高级；第7日：4中高级含2高级。高级可替代中级。"
	_clear(ingredient_row)
	var flavor := Rules.flavor(draft)
	ingredient_row.add_child(_label("原料 %d" % flavor.raw_ids.size(), 18 if compact else 21))
	for id: StringName in flavor.raw_ids:
		var icon := _icon(Items.get_item_texture(id), 25 if compact else 32)
		icon.tooltip_text = Items.get_item_display_name(id)
		ingredient_row.add_child(icon)
	bonus_label.text = "+%d%%  =  原料 %d%% + 等级 %d%%" % [flavor.total_percent, flavor.variety_percent, flavor.tier_percent]
	if progression.day_index == 6:
		bonus_label.text = "能量 / 自然回魔 +%d%%" % flavor.total_percent
	bonus_label.add_theme_font_size_override("font_size", 18 if compact else 22)
	bonus_label.tooltip_text = "金币与经验加成预览。原料7/8/9/10/11/12种：4/8/13/18/24/30%；中级每道2%，高级每道3%。酒水拆回酿造原料；甜品不计。"
	if progression.day_index == 6:
		bonus_label.tooltip_text = "最终日：正常订单上菜能量与魔力自然恢复速度，分别增加同等百分比；与同属性强化相加。原料加成%d%%，等级加成%d%%。甜品和BOSS订单不提供额外能量；采集、击杀回魔不变。" % [flavor.variety_percent, flavor.tier_percent]
	message_label.text = " · ".join(report.errors) if not report.composition_valid else ""
	if not report.tier_valid: message_label.text += (" · " if not message_label.text.is_empty() else "") + "开业需中高级%d道，其中高级%d道（甜品不计）" % [needed.mixed, needed.high]
	message_label.visible = not message_label.text.is_empty()

func request_save(start_requested: bool = false, wait_for_release: bool = false) -> void:
	if pending_dish != &"" or confirm_open: return
	if start_requested and not can_start_business():
		_refresh_summary()
		return
	if not _persist_changes():
		_refresh_summary()
		return
	if not start_requested:
		cancelled.emit()
		return
	Audio.play_ui()
	start_after_save = start_requested
	confirm_open = true
	confirm_released = not wait_for_release and not Input.is_action_pressed("ui_confirm")
	confirm_frame = Engine.get_process_frames()
	confirmation = PanelContainer.new()
	confirmation.name = "MenuSaveConfirmation"
	confirmation.z_index = 20
	confirmation.add_theme_stylebox_override("panel", Style.panel(true))
	add_child(confirmation)
	move_child(confirmation, get_child_count() - 2)
	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	_inset(confirmation, 12).add_child(content)
	var title := _label("使用这份菜单并开始营业？" if start_requested else "使用这份菜单？", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(title)
	content.add_child(_button(Keys.text("Space 确认"), _mouse_commit))
	content.add_child(_button(Keys.text("K 返回"), _cancel_confirmation))

func _mouse_commit() -> void:
	_commit()

func _commit() -> void:
	if not confirm_open: return
	Audio.play_ui()
	var ids := Rules.normalize(draft)
	var should_start := start_after_save
	_cancel_confirmation()
	saved.emit(ids, should_start)

func _cancel_confirmation() -> void:
	confirm_open = false
	start_after_save = false
	confirm_released = not Input.is_action_pressed("ui_confirm")
	if is_instance_valid(confirmation): confirmation.queue_free()
	confirmation = null

func release_confirm() -> void:
	confirm_released = true

func handle_action(action: int) -> void:
	var Action = preload("res://Scripts/Core/LevelFlowInputAdapter.gd").Action
	if action == Action.CANCEL:
		_cancel()
		return
	if confirm_open:
		if action == Action.CONFIRM and confirm_released and confirm_frame != Engine.get_process_frames(): _commit()
		return
	if action == Action.CONFIRM:
		if not confirm_released or confirm_frame == Engine.get_process_frames(): return
		confirm_released = false
		confirm_frame = Engine.get_process_frames()
		match area:
			0: _category_pressed(category_index)
			1:
				var ids := _visible_ids()
				if not ids.is_empty(): _dish_pressed(ids[clampi(cursor, 0, ids.size() - 1)])
			2:
				if not slot_ids.is_empty():
					var id: StringName = slot_ids[clampi(cursor, 0, slot_ids.size() - 1)]
					_slot_pressed(id, slot_categories[clampi(cursor, 0, slot_categories.size() - 1)])
		return
	if action in [Action.PREVIOUS_CATEGORY, Action.NEXT_CATEGORY] and pending_dish == &"":
		_category_pressed(wrapi(category_index + (-1 if action == Action.PREVIOUS_CATEGORY else 1), 0, 4))
		return
	if action not in [Action.LEFT, Action.RIGHT, Action.UP, Action.DOWN]: return
	if pending_dish != &"":
		_move_slot_cursor(action)
	elif area == 0:
		if action == Action.RIGHT:
			area = 1
			cursor = 0
		elif action == Action.LEFT: pass
		else: _category_pressed(wrapi(category_index + (-1 if action == Action.UP else 1), 0, 4)); area = 0
	elif area == 1:
		var ids := _visible_ids()
		if action == Action.LEFT and cursor % cards.columns == 0: area = 0
		elif action == Action.RIGHT and (cursor % cards.columns == cards.columns - 1 or cursor == ids.size() - 1): area = 2; cursor = 0
		elif action == Action.DOWN and cursor + cards.columns >= ids.size(): pass
		elif action == Action.UP and cursor < cards.columns: area = 0
		else: cursor = clampi(cursor + (-1 if action == Action.LEFT else 1 if action == Action.RIGHT else -cards.columns if action == Action.UP else cards.columns), 0, maxi(ids.size() - 1, 0))
	elif area == 2:
		_move_slot_cursor(action)
	_update_focus()

func _move_slot_cursor(action: int) -> void:
	var Action = preload("res://Scripts/Core/LevelFlowInputAdapter.gd").Action
	var rows: Array[Array] = []
	var columns := 1 if compact else 2
	for index in range(slot_ids.size()):
		if index == 0 or slot_categories[index] != slot_categories[index - 1] or rows.back().size() == columns:
			rows.append([])
		rows.back().append(index)
	for row_index in range(rows.size()):
		var column := rows[row_index].find(cursor)
		if column < 0: continue
		match action:
			Action.LEFT:
				if column > 0: cursor = rows[row_index][column - 1]
				elif pending_dish == &"": area = 1; cursor = 0
			Action.RIGHT:
				if column + 1 < rows[row_index].size(): cursor = rows[row_index][column + 1]
			Action.UP, Action.DOWN:
				var next_row := row_index + (-1 if action == Action.UP else 1)
				if next_row >= 0 and next_row < rows.size():
					cursor = rows[next_row][mini(column, rows[next_row].size() - 1)]
		return

func _update_focus(scroll_to_cursor: bool = true) -> void:
	for i in range(category_buttons.size()):
		_apply_button(category_buttons[i], i == category_index, area == 0 and i == category_index)
	var ids := _visible_ids()
	for i in range(card_buttons.size()): _apply_button(card_buttons[i], area == 1 and cursor == i, ids[i] in draft)
	for i in range(slot_buttons.size()): _apply_button(slot_buttons[i], area == 2 and cursor == i, pending_dish != &"")
	if area == 1 and not ids.is_empty():
		var index := clampi(cursor, 0, ids.size() - 1)
		if scroll_to_cursor: library_scroll.ensure_control_visible(card_buttons[index])
	elif area == 2 and not slot_buttons.is_empty():
		selected_scroll.ensure_control_visible(slot_buttons[clampi(cursor, 0, slot_buttons.size() - 1)])

func _cancel() -> void:
	Audio.play_ui(&"ui_cancel")
	if confirm_open:
		_cancel_confirmation()
	elif pending_dish != &"":
		pending_dish = &""
		area = 1
		cursor = 0
		_refresh_all()
	else:
		if _persist_changes(): cancelled.emit()
		else: _refresh_summary()

func _on_viewport_changed() -> void:
	if visible and progression != null: _refresh_all()

static func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

static func _label(value: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("eee8d7"))
	return label

static func _icon(texture: Texture2D, extent: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = Vector2.ONE * extent
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_PASS
	return icon

static func _button(value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 21)
	button.pressed.connect(callback, CONNECT_DEFERRED)
	return button

static func _inset(parent: Node, padding: int) -> MarginContainer:
	var margin := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + edge, padding)
	parent.add_child(margin)
	return margin

static func _ignore_mouse(node: Node) -> void:
	if node is Control: node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children(): _ignore_mouse(child)

static func _apply_button(button: Button, focused: bool, selected: bool) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("465e57") if selected else Color("283b39")
	style.border_color = Color("ffe0a3") if focused else Color("719887") if selected else Color("8b8069")
	style.set_border_width_all(3 if focused else 2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	button.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate()
	hover.border_color = Color("f4d796")
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
