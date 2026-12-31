extends Node

const Upgrades = preload("res://Scripts/Progression/FacilityUpgradeDefs.gd")

const ShopSectionList = preload("res://Scripts/UI/ShopSectionList.gd")

const AudioCue = preload("res://Scripts/Audio/AudioCue.gd")

signal purchase_completed(new_gold: int)

const RunProgressionState = preload("res://Scripts/Core/RunProgressionState.gd")
const ItemDefinitions = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const IngredientSourceDefs = preload("res://Scripts/Core/IngredientSourceDefs.gd")
const AttributeForgeDefs = preload("res://Scripts/Progression/AttributeForgeDefs.gd")
const ShopVisuals = preload("res://Scripts/UI/ShopItemVisuals.gd")
const ShopStyle = preload("res://Scripts/UI/AtelierStyle.gd")

var overlay_title_label: Label
var overlay_body_label: Label
var overlay_hint_label: Label
var blessing_timer_label: Label
var blessing_timer_bar_frame: ColorRect
var blessing_cards_root: HBoxContainer
var shop_root: VBoxContainer
var shop_category_tabs: HBoxContainer
var shop_scroll: ScrollContainer
var shop_item_list: ShopSectionList
var shop_section_grids: Array[GridContainer] = []

var player: Node
var storage_manager: Node
var progression_state: RunProgressionState
var facility_purchase_callback: Callable
var kitchen_upgrade_callback: Callable
var attribute_forge_callback: Callable

var pending_shop_message: String = ""
var merchant_shop_items: Array[Dictionary] = []
var selected_shop_index: int = -1
var hovered_shop_index: int = -1
var selected_shop_category_index: int = 0
var is_refreshing_shop_ui: bool = false
var shop_item_panels: Array[Panel] = []
var shop_item_panel_by_index: Dictionary = {}
var shop_item_footer_by_index: Dictionary = {}
var pending_forge_options: Array[Dictionary] = []
var pending_forge_tier: StringName = &""
var pending_forge_selection: int = 0
var reward_forge_active: bool = false
var scroll_request_id: int = 0

const SHOP_FACILITY_LIMITS := {
	&"prep_table": 3,
	&"conveyor": 20,
	&"lamp": 2,
}

# Price per batch of three. Buying substitutes for harvesting/combat time,
# and should consume a meaningful share of the budget for facility upgrades.
# Account for yield and combat difficulty within each region, not only access.
const FROZEN_FOOD_BATCH_SIZE := 3
const FROZEN_FOOD_BATCH_PRICES := {
	ItemDefinitions.VEG_LEAF_ID: 30,
	ItemDefinitions.RICE_ID: 36,
	ItemDefinitions.EGG_ID: 48,
	ItemDefinitions.MEAT_WHITE_ID: 54,
	ItemDefinitions.SHRIMP_ID: 66,
	ItemDefinitions.CABBAGE_ID: 48,
	ItemDefinitions.MUSHROOM_ID: 54,
	ItemDefinitions.TOFU_ID: 66,
	ItemDefinitions.VEG_ROOT_ID: 60,
	ItemDefinitions.SUN_SEED_ID: 72,
	ItemDefinitions.MEAT_RED_ID: 90,
	ItemDefinitions.CAMEL_MEAT_ID: 108,
}

func configure_ui(
	new_overlay_title_label: Label,
	new_overlay_body_label: Label,
	new_overlay_hint_label: Label,
	new_blessing_timer_label: Label,
	new_blessing_timer_bar_frame: ColorRect,
	new_blessing_cards_root: HBoxContainer,
	new_shop_root: VBoxContainer,
	new_shop_category_tabs: HBoxContainer,
	new_shop_scroll: ScrollContainer,
	new_shop_item_list: ShopSectionList
) -> void:
	overlay_title_label = new_overlay_title_label
	overlay_body_label = new_overlay_body_label
	overlay_hint_label = new_overlay_hint_label
	blessing_timer_label = new_blessing_timer_label
	blessing_timer_bar_frame = new_blessing_timer_bar_frame
	blessing_cards_root = new_blessing_cards_root
	shop_root = new_shop_root
	shop_category_tabs = new_shop_category_tabs
	shop_scroll = new_shop_scroll
	shop_item_list = new_shop_item_list
	if shop_scroll != null and not shop_scroll.resized.is_connected(_resize_shop_cards):
		shop_scroll.resized.connect(_resize_shop_cards)
	if shop_category_tabs != null and not shop_category_tabs.resized.is_connected(_resize_shop_header):
		shop_category_tabs.resized.connect(_resize_shop_header)
	if storage_manager != null and storage_manager.has_signal("inventory_changed") and not storage_manager.inventory_changed.is_connected(_refresh_frozen_stock_labels):
		storage_manager.inventory_changed.connect(_refresh_frozen_stock_labels)
	if storage_manager != null and storage_manager.has_signal("stock_changed") and not storage_manager.stock_changed.is_connected(_refresh_frozen_stock_labels):
		storage_manager.stock_changed.connect(_refresh_frozen_stock_labels)

func _refresh_frozen_stock_labels(_item_id: Variant = null, _amount: int = -1) -> void:
	if not is_inside_tree(): return
	for index: int in shop_item_footer_by_index:
		if index < 0 or index >= merchant_shop_items.size(): continue
		var item: Dictionary = merchant_shop_items[index]
		if StringName(item.get("type", &"")) != &"frozen_food": continue
		var panel: Control = shop_item_panel_by_index.get(index)
		var stock_label: Label = panel.find_child("FrozenStock", true, false) if is_instance_valid(panel) else null
		if is_instance_valid(stock_label): stock_label.text = "库存 %d" % (storage_manager.get_stock(item.item_id) if storage_manager != null else 0)

func _resize_shop_header() -> void:
	if shop_category_tabs == null or shop_category_tabs.size.x <= 0:
		return
	var tab_width := clampf((shop_category_tabs.size.x - 288.0) / 4.0, 98.0, 170.0)
	for child: Control in shop_category_tabs.get_children():
		if child.has_meta("category_tab"):
			child.custom_minimum_size.x = tab_width

func _resize_shop_cards() -> void:
	if shop_scroll == null or shop_item_list == null or shop_scroll.size.y <= 0:
		return
	var h_gap: int = int(shop_item_list.get_theme_constant("h_separation"))
	var v_gap: int = int(shop_item_list.get_theme_constant("v_separation"))
	var scrollbar_width := shop_scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var grid_margin := shop_item_list.get_parent() as MarginContainer
	var right_margin := grid_margin.get_theme_constant("margin_right") if grid_margin != null else 0
	var available_width := shop_scroll.size.x - scrollbar_width - right_margin
	var columns := clampi(int((available_width + h_gap) / (340 + h_gap)), 1, 3)
	columns = mini(columns, maxi(shop_item_panels.size(), 1))
	shop_item_list.set("columns", columns)
	var width := floorf((available_width - h_gap * (columns - 1)) / columns)
	# Compact cards keep their proportions in sparse categories; unused space
	# belongs around the grid rather than stretching each product to fill it.
	width = minf(width, 300.0 if selected_shop_category_index == 3 else 390.0)
	# Frozen cards also need room below the icon/stock header for one price row.
	var target_height := 264.0 if selected_shop_category_index == 2 else (184.0 if selected_shop_category_index == 3 else 240.0)
	var height := minf(target_height, floorf((shop_scroll.size.y - v_gap) * 0.5))
	for grid: GridContainer in shop_section_grids:
		grid.columns = mini(columns, maxi(grid.get_child_count(), 1))
	for panel: Panel in shop_item_panels:
		panel.custom_minimum_size = Vector2(maxf(width, 260.0), maxf(height, 184.0 if selected_shop_category_index == 3 else target_height - 12.0))

func set_scene_refs(new_player: Node, new_storage_manager: Node) -> void:
	player = new_player
	storage_manager = new_storage_manager
	if storage_manager != null and storage_manager.has_signal("inventory_changed") and not storage_manager.inventory_changed.is_connected(_refresh_frozen_stock_labels):
		storage_manager.inventory_changed.connect(_refresh_frozen_stock_labels)
	if storage_manager != null and storage_manager.has_signal("stock_changed") and not storage_manager.stock_changed.is_connected(_refresh_frozen_stock_labels):
		storage_manager.stock_changed.connect(_refresh_frozen_stock_labels)

func set_facility_purchase_callback(callback: Callable) -> void:
	facility_purchase_callback = callback

func set_kitchen_upgrade_callback(callback: Callable) -> void:
	kitchen_upgrade_callback = callback

func set_attribute_forge_callback(callback: Callable) -> void:
	attribute_forge_callback = callback

func reset_persistent_state(state: RunProgressionState) -> void:
	progression_state = state
	pending_shop_message = ""
	selected_shop_index = -1
	hovered_shop_index = -1
	selected_shop_category_index = 0
	merchant_shop_items.clear()
	pending_forge_options.clear()
	pending_forge_tier = &""
	reward_forge_active = false

func prepare_for_open(state: RunProgressionState) -> void:
	progression_state = state
	selected_shop_index = -1
	hovered_shop_index = -1
	pending_shop_message = ""
	_open_reward_forge_if_available()
	_rebuild_merchant_shop_items()
	_refresh_night_shop_overlay()

func get_current_gold() -> int:
	return progression_state.gold if progression_state != null else 0

func clear_runtime_selection() -> void:
	selected_shop_index = -1
	hovered_shop_index = -1

func has_pending_forge() -> bool:
	return not pending_forge_options.is_empty()

func move_forge_selection(direction: int) -> void:
	if pending_forge_options.is_empty():
		return
	pending_forge_selection = wrapi(pending_forge_selection + direction, 0, pending_forge_options.size())
	_refresh_forge_overlay()

func confirm_forge_selection(index: int = -1) -> bool:
	if pending_forge_options.is_empty() or progression_state == null:
		return false
	var chosen_index := pending_forge_selection if index < 0 else index
	if chosen_index < 0 or chosen_index >= pending_forge_options.size():
		return false
	progression_state.add_forged_attribute(pending_forge_options[chosen_index])
	AudioCue.play_sfx(&"forge", -1.0)
	if attribute_forge_callback.is_valid():
		attribute_forge_callback.call(pending_forge_options[chosen_index])
	if reward_forge_active:
		progression_state.modifiers.pending_forges.pop_front()
		reward_forge_active = false
	pending_forge_options.clear()
	pending_forge_tier = &""
	pending_forge_selection = 0
	_open_reward_forge_if_available()
	_rebuild_merchant_shop_items()
	_refresh_night_shop_overlay()
	return true

func move_category_selection(direction: int) -> void:
	var category_count: int = _get_shop_categories().size()
	if category_count <= 0:
		return
	selected_shop_category_index = wrapi(selected_shop_category_index + direction, 0, category_count)
	selected_shop_index = -1
	hovered_shop_index = -1
	_refresh_night_shop_overlay()

func move_selection(direction: int) -> void:
	var category_items: Array[int] = _get_shop_item_indices_for_category(selected_shop_category_index)
	if category_items.is_empty():
		selected_shop_index = -1
		_refresh_night_shop_overlay()
		return
	if selected_shop_index < 0 or not category_items.has(selected_shop_index):
		selected_shop_index = category_items[0]
		hovered_shop_index = -1
		_update_shop_item_highlight_states()
		_scroll_shop_item_into_view(selected_shop_index)
		return
	var current_local_index: int = category_items.find(selected_shop_index)
	var next_local_index: int = wrapi(current_local_index + direction, 0, category_items.size())
	selected_shop_index = category_items[next_local_index]
	hovered_shop_index = -1
	_update_shop_item_highlight_states()
	_scroll_shop_item_into_view(selected_shop_index)

func move_selection_2d(dx: int, dy: int) -> void:
	var category_items: Array[int] = _get_shop_item_indices_for_category(selected_shop_category_index)
	if category_items.is_empty():
		selected_shop_index = -1
		_refresh_night_shop_overlay()
		return

	var columns: int = shop_item_list.columns if shop_item_list != null else 3
	if selected_shop_index < 0 or not category_items.has(selected_shop_index):
		selected_shop_index = category_items[0]
		hovered_shop_index = -1
		_update_shop_item_highlight_states()
		_scroll_shop_item_into_view(selected_shop_index)
		return

	var current_local_index: int = category_items.find(selected_shop_index)
	var target_local_index: int = get_grid_target_index(current_local_index, category_items.size(), columns, dx, dy)
	if dx == 0 and dy != 0 and not shop_section_grids.is_empty():
		target_local_index = category_items.find(_get_vertical_shop_target(dy, category_items))
	if target_local_index == current_local_index:
		return

	selected_shop_index = category_items[target_local_index]
	hovered_shop_index = -1
	_update_shop_item_highlight_states()
	_scroll_shop_item_into_view(selected_shop_index)

func _get_shop_rows() -> Array[Array]:
	var rows: Array[Array] = []
	for grid: GridContainer in shop_section_grids:
		var row: Array[int] = []
		for panel: Control in grid.get_children():
			row.append(int(panel.get_meta("shop_item_index")))
			if row.size() == grid.columns:
				rows.append(row)
				row = []
		if not row.is_empty():
			rows.append(row)
	return rows

func _get_vertical_shop_target(dy: int, category_items: Array[int]) -> int:
	var rows := _get_shop_rows()
	for row_index: int in range(rows.size()):
		var column_index := rows[row_index].find(selected_shop_index)
		if column_index < 0:
			continue
		if dy > 0 and row_index == rows.size() - 1:
			return category_items.front()
		if dy < 0 and row_index == 0:
			return category_items.back()
		var target_row: Array = rows[row_index + (1 if dy > 0 else -1)]
		return int(target_row[mini(column_index, target_row.size() - 1)])
	return selected_shop_index

static func get_grid_target_index(current_index: int, item_count: int, columns: int, dx: int, dy: int) -> int:
	if current_index < 0 or current_index >= item_count or item_count <= 0 or columns <= 0:
		return current_index
	if dx != 0:
		return wrapi(current_index + dx, 0, item_count)
	var current_row: int = int(current_index / columns)
	var last_row: int = int((item_count - 1) / columns)
	if dy > 0 and current_row == last_row:
		return 0
	if dy < 0 and current_row == 0:
		return item_count - 1
	return clampi(current_index + dy * columns, 0, item_count - 1)

func purchase_selected() -> bool:
	if has_pending_forge():
		return false
	if merchant_shop_items.is_empty():
		return false

	var target_index: int = selected_shop_index
	if target_index < 0 and hovered_shop_index >= 0:
		target_index = hovered_shop_index
	if target_index < 0 or target_index >= merchant_shop_items.size():
		pending_shop_message = "还没有选中商品。"
		_refresh_night_shop_overlay()
		return false

	var item_data: Dictionary = merchant_shop_items[target_index]
	# Reprice repeat purchases at commit, including stale cards after a restore.
	if StringName(item_data.get("type", &"")) == &"plate": item_data = _build_plate_shop_item()
	var previous_local_index: int = _get_shop_item_indices_for_category(selected_shop_category_index).find(target_index)
	if StringName(item_data.get("type", &"")) == &"forklift_repair":
		# Price the current damage at commit, not the old card's snapshot.
		item_data = _build_forklift_repair_item()
		if item_data.is_empty():
			pending_shop_message = "铲车无需修理。"
			_rebuild_merchant_shop_items()
			_restore_purchased_item_selection(&"forklift_repair", previous_local_index)
			_refresh_night_shop_overlay()
			return false
	if bool(item_data.get("purchased", false)):
		pending_shop_message = "该项已强化。"
		_refresh_night_shop_overlay()
		return false
	var cost: int = int(item_data.get("cost", 0))
	if progression_state == null or not progression_state.can_afford(cost):
		pending_shop_message = "金币不足。"
		_refresh_night_shop_overlay()
		return false

	var purchased: bool = false
	match StringName(item_data.get("type", &"")):
		&"plate":
			purchased = _purchase_plate()
		&"stat":
			purchased = _purchase_forge(item_data)
		&"frozen_food":
			purchased = _purchase_frozen_food(item_data)
		&"facility":
			purchased = _purchase_facility(item_data)
		&"kitchen_upgrade":
			purchased = _purchase_kitchen_upgrade(item_data)
		&"forklift_repair":
			var vehicle: Node = _get_damaged_forklift()
			purchased = vehicle != null and vehicle.repair()

	if not purchased:
		if pending_shop_message == "":
			pending_shop_message = "购买失败。"
		_refresh_night_shop_overlay()
		return false

	progression_state.spend_gold(cost)
	AudioCue.play_sfx(&"forge" if StringName(item_data.get("type", &"")) == &"stat" else &"purchase", -3.0)
	_rebuild_merchant_shop_items()
	_restore_purchased_item_selection(StringName(item_data.get("id", &"")), previous_local_index)
	if has_pending_forge():
		pending_shop_message = "请选择一项属性锻造。"
		_refresh_forge_overlay()
		purchase_completed.emit(progression_state.gold)
		return true
	pending_shop_message = "已购买：%s" % String(item_data.get("title", "商品"))
	_refresh_night_shop_overlay()
	purchase_completed.emit(progression_state.gold)
	return true

func _restore_purchased_item_selection(item_id: StringName, previous_local_index: int) -> void:
	var indices: Array[int] = _get_shop_item_indices_for_category(selected_shop_category_index)
	hovered_shop_index = -1
	selected_shop_index = -1
	for index: int in indices:
		if StringName(merchant_shop_items[index].get("id", &"")) == item_id:
			selected_shop_index = index
			return
	# Removing a limited item leaves its successor in the old slot. Removing
	# the last item wraps to the category's first item, never another category.
	if not indices.is_empty():
		selected_shop_index = indices[wrapi(previous_local_index, 0, indices.size())]

func scroll_list(amount: int) -> void:
	if shop_scroll == null:
		return
	shop_scroll.scroll_vertical = maxi(shop_scroll.scroll_vertical + amount, 0)

func _refresh_night_shop_overlay() -> void:
	if has_pending_forge():
		_refresh_forge_overlay()
		if overlay_title_label != null:
			overlay_title_label.text = "属性锻造"
		if overlay_hint_label != null:
			overlay_hint_label.text = "Space 选择 · K 返回"
		if overlay_body_label != null:
			overlay_body_label.show()
			overlay_body_label.text = "品质：%s\n%s，请选择一项属性。" % [_tier_display_name(pending_forge_tier), "关卡奖励（免费）" if reward_forge_active else "购买已完成"]
		return
	is_refreshing_shop_ui = true
	if overlay_title_label != null:
		overlay_title_label.text = "夜间商人"
	if overlay_hint_label != null:
		overlay_hint_label.text = "Q/E 分类 · Space 购买 · K 关闭"
	if blessing_timer_label != null:
		blessing_timer_label.visible = false
	if blessing_timer_bar_frame != null:
		blessing_timer_bar_frame.visible = false
	if blessing_cards_root != null:
		blessing_cards_root.visible = false
	if shop_root != null:
		shop_root.visible = true
	_refresh_shop_category_tabs()
	_refresh_shop_item_list()
	if overlay_body_label != null:
		overlay_body_label.text = pending_shop_message
		overlay_body_label.visible = not pending_shop_message.is_empty()
	_resize_shop_cards()
	is_refreshing_shop_ui = false
	_scroll_shop_item_into_view(selected_shop_index)

func _tier_display_name(tier: StringName) -> String:
	match tier:
		AttributeForgeDefs.SILVER:
			return "白银"
		AttributeForgeDefs.GOLD:
			return "黄金"
		AttributeForgeDefs.DIAMOND:
			return "钻石"
	return "未知"

func _rebuild_merchant_shop_items() -> void:
	merchant_shop_items.clear()
	merchant_shop_items.append(_build_stat_shop_item(&"random_forge", "随机属性锻造器", "随机获得一项属性强化。", 45, "锻造"))
	merchant_shop_items.append(_build_stat_shop_item(&"diamond_forge", "钻石属性锻造器", "获得高品质属性强化。", 120, "锻造"))
	merchant_shop_items.append(_build_plate_shop_item())
	_append_facility_upgrades()
	# Facility cards are intentionally grouped in the same page: general
	# kitchen helpers first, magic facilities in the middle, outdoor tools last.
	_append_manual_facility_if_available(&"prep_table", "备料桌", "存放食材、小料盒与盘子。", 10, "增加备料空间", &"general")
	_append_manual_facility_if_available(&"stack_table", "堆叠台", "堆放同类食材，节省备料空间。", 22, "增加堆叠空间", &"general")
	_append_manual_facility_if_available(&"conveyor", "履带", "运送物品和玩家；强化后可自动投料与上菜。", 30, "推动玩家/物品", &"general")
	_append_manual_facility_if_available(&"lamp", "明光灯", "提高附近设施的加工效率25%。", 80, "附近设施效率提高", &"general")
	_append_catalog_facilities([&"culture"], &"general")
	var repair_item: Dictionary = _build_forklift_repair_item()
	_append_catalog_facilities([&"fire_furnace", &"water_dispenser", &"net_rack", &"healing_spring", &"portal", &"duplicator"], &"magic")
	_append_catalog_facilities([&"flyer"], &"magic")
	_append_catalog_facilities([&"forklift", &"trap_rack", &"ballista"], &"outdoor")
	if not repair_item.is_empty():
		merchant_shop_items.append(repair_item)
	for item_id: StringName in get_unlocked_frozen_food_ids():
		merchant_shop_items.append(_build_frozen_food_shop_item(item_id))

func _append_catalog_facilities(ids: Array[StringName], group: StringName) -> void:
	var catalog = preload("res://Scripts/Facilities/FacilityCatalog.gd")
	for id: StringName in ids:
		var entry: Dictionary = catalog.definition(id)
		if entry.is_empty():
			continue
		var count: int = progression_state.get_stat_purchase_count(StringName("facility_%s" % id)) if progression_state != null else 0
		if catalog.available(id, count):
			merchant_shop_items.append(_build_facility_shop_item(id, String(entry.name), String(entry.shop_description), int(entry.cost), "限购%d" % int(entry.limit) if int(entry.limit) > 0 else "可重复购买", group))

func _get_damaged_forklift() -> Node:
	if not is_inside_tree():
		return null
	for vehicle: Node in get_tree().get_nodes_in_group("forklifts"):
		if not vehicle.is_queued_for_deletion() and vehicle.get_repair_cost() > 0:
			return vehicle
	return null

func _build_forklift_repair_item() -> Dictionary:
	var vehicle: Node = _get_damaged_forklift()
	if vehicle == null:
		return {}
	return {
		"id": &"forklift_repair", "type": &"forklift_repair", "category": &"facilities",
		"title": "修理铲车", "description": "修复受损的铲车。",
		"cost": vehicle.get_repair_cost(), "state_text": "当前耐久 %d/%d" % [vehicle.health, vehicle.MAX_HEALTH],
		"facility_group": &"outdoor"
	}

func _facility_shop_limit(facility_type: StringName) -> int:
	if SHOP_FACILITY_LIMITS.has(facility_type):
		return int(SHOP_FACILITY_LIMITS[facility_type])
	var definition := preload("res://Scripts/Facilities/FacilityCatalog.gd").definition(facility_type)
	return int(definition.get("limit", 0))

func _append_manual_facility_if_available(facility_type: StringName, title: String, description: String, cost: int, state_text: String, group: StringName) -> void:
	var shop_id := StringName("facility_%s" % String(facility_type))
	var count: int = progression_state.get_stat_purchase_count(shop_id) if progression_state != null else 0
	if _facility_shop_limit(facility_type) > 0 and count >= _facility_shop_limit(facility_type):
		return
	merchant_shop_items.append(_build_facility_shop_item(facility_type, title, description, cost, state_text, group))

func _build_stat_shop_item(stat_id: StringName, title: String, description: String, base_cost: int, detail: String) -> Dictionary:
	var purchase_count: int = progression_state.get_stat_purchase_count(stat_id) if progression_state != null else 0
	var cost: int = base_cost + purchase_count * max(2, int(round(float(base_cost) * 0.35)))
	return {
		"id": stat_id,
		"type": &"stat",
		"category": &"stats",
		"title": title,
		"description": description,
		"cost": cost,
		"state_text": "已购 %d" % purchase_count
	}

func _build_plate_shop_item() -> Dictionary:
	var count: int = progression_state.get_stat_purchase_count(&"extra_plate") if progression_state != null else 0
	return {"id": &"extra_plate", "type": &"plate", "category": &"facilities", "facility_group": &"general",
		"title": "额外瓷盘", "description": "本局盘子总数+1，干净盘子放入组合台。每次购买后价格增加100金币。",
		"cost": progression_state.get_next_plate_price() if progression_state != null else 150, "state_text": "已购 %d · 本局永久" % count}

func _purchase_plate() -> bool:
	if progression_state == null or not is_inside_tree(): return false
	var refs := preload("res://Scripts/Core/LevelRefs.gd").find_from(self)
	var scene_root: Node = refs.get_scene_root() if refs != null else null
	for assembly: Node in get_tree().get_nodes_in_group("assembly_stations"):
		if scene_root != null and not scene_root.is_ancestor_of(assembly): continue
		progression_state.increment_stat_purchase_count(&"extra_plate")
		assembly.clean_plates += 1
		assembly._update_item_visual()
		return true
	pending_shop_message = "暂无组合台存放瓷盘。"
	return false

func _open_reward_forge_if_available() -> void:
	if progression_state == null or has_pending_forge() or progression_state.modifiers.pending_forges.is_empty():
		return
	reward_forge_active = true
	pending_forge_tier = progression_state.modifiers.pending_forges[0]
	pending_forge_options = _build_forge_options(pending_forge_tier)
	pending_forge_selection = 0

func _purchase_forge(item_data: Dictionary) -> bool:
	if progression_state == null:
		return false
	var id := StringName(item_data.get("id", &""))
	var tier := AttributeForgeDefs.DIAMOND if id == &"diamond_forge" else _roll_forge_tier()
	pending_forge_tier = tier
	pending_forge_options = _build_forge_options(tier)
	pending_forge_selection = 0
	return not pending_forge_options.is_empty()

func _roll_forge_tier() -> StringName:
	var roll := randf()
	if roll < 0.60:
		return AttributeForgeDefs.SILVER
	if roll < 0.90:
		return AttributeForgeDefs.GOLD
	return AttributeForgeDefs.DIAMOND

func _build_forge_options(tier: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var ids: Array[StringName] = []
	for id in AttributeForgeDefs.ATTRIBUTE_NAMES.keys():
		ids.append(StringName(id))
	ids.shuffle()
	for attribute_id in ids:
		if result.size() >= 3:
			break
		if tier == AttributeForgeDefs.DIAMOND:
			for option in AttributeForgeDefs.DIAMOND_OPTIONS:
				if StringName(option.get("attribute_id", &"")) == attribute_id:
					result.append(option.duplicate(true))
					break
		else:
			result.append({
				"id": StringName("%s_%s" % [String(tier), String(attribute_id)]),
				"attribute_id": attribute_id,
				"tier": tier,
				"title": "%s·%s" % ["黄金" if tier == AttributeForgeDefs.GOLD else "白银", AttributeForgeDefs.get_attribute_name(attribute_id)],
				"description": "%s %s" % [AttributeForgeDefs.get_attribute_name(attribute_id), AttributeForgeDefs.format_value(attribute_id, AttributeForgeDefs.get_fixed_value(tier, attribute_id))],
				"fixed": AttributeForgeDefs.get_fixed_value(tier, attribute_id)
			})
	return result

func _refresh_forge_overlay() -> void:
	if shop_root != null:
		shop_root.visible = false
	if blessing_cards_root == null:
		return
	blessing_cards_root.visible = true
	blessing_cards_root.alignment = BoxContainer.ALIGNMENT_CENTER
	blessing_cards_root.add_theme_constant_override("separation", 24)
	var cards_scroll := blessing_cards_root.get_parent()
	if cards_scroll != null and cards_scroll is ScrollContainer:
		cards_scroll.visible = true
		(cards_scroll as ScrollContainer).scroll_horizontal = 0
		(cards_scroll as ScrollContainer).scroll_vertical = 0
	var panels: Array[Node] = blessing_cards_root.get_children()
	for i in range(panels.size()):
		var panel := panels[i] as Panel
		if panel == null:
			continue
		panel.visible = i < pending_forge_options.size()
		for child in panel.get_children():
			child.free()
		if i >= pending_forge_options.size():
			continue
		# Forge choices use a compact, fixed card size so the three options fit
		# inside the night overlay instead of inheriting the taller blessing-card
		# layout and clipping their descriptions.
		panel.custom_minimum_size = Vector2(320.0, 320.0)
		panel.size = Vector2(320.0, 320.0)
		panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var data: Dictionary = pending_forge_options[i]
		var label := Label.new()
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 24)
		label.text = "%s\n\n%s\n\n%s" % [String(data.get("title", "属性")), String(data.get("description", "")), "已选择" if i == pending_forge_selection else "选项 %d" % (i + 1)]
		panel.add_child(label)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.48, 0.48, 0.48, 0.98) if i == pending_forge_selection else Color(0.34, 0.34, 0.34, 0.95)
		style.border_color = Color(1.0, 0.88, 0.36, 1.0) if i == pending_forge_selection else Color(0.72, 0.72, 0.72, 0.88)
		style.set_border_width_all(4)
		panel.add_theme_stylebox_override("panel", style)

func get_unlocked_frozen_food_ids() -> Array[StringName]:
	var current_day_index: int = progression_state.day_index if progression_state != null else 0
	var stage := IngredientSourceDefs.get_menu_stage(current_day_index)
	var result: Array[StringName] = []
	for item_id: StringName in ItemDefinitions.INGREDIENT_IDS:
		if not ItemDefinitions.is_boss_ingredient(item_id) and IngredientSourceDefs.get_ingredient_stage(item_id) <= stage:
			result.append(item_id)
	return result

func _build_frozen_food_shop_item(selected_item_id: StringName) -> Dictionary:
	return {
		"id": StringName("frozen_%s" % selected_item_id),
		"type": &"frozen_food",
		"category": &"frozen",
		"title": ItemDefinitions.get_item_display_name(selected_item_id),
		"description": "",
		"cost": _frozen_food_price(selected_item_id),
		"state_text": "库存 %d" % (storage_manager.get_stock(selected_item_id) if storage_manager != null else 0),
		"item_id": selected_item_id,
		"amount": FROZEN_FOOD_BATCH_SIZE
	}


func _frozen_food_price(item_id: StringName) -> int:
	return int(FROZEN_FOOD_BATCH_PRICES.get(item_id, 0))

func _build_facility_shop_item(facility_type: StringName, title: String, description: String, base_cost: int, state_text: String, group: StringName = &"general") -> Dictionary:
	var facility_shop_id := StringName("facility_%s" % String(facility_type))
	var purchase_count: int = progression_state.get_stat_purchase_count(facility_shop_id) if progression_state != null else 0
	return {
		"id": facility_shop_id,
		"type": &"facility",
		"category": &"facilities",
		"title": title,
		"description": description,
		"cost": base_cost,
		"state_text": "已购 %d / 剩余 %d" % [purchase_count, maxi(_facility_shop_limit(facility_type) - purchase_count, 0)] if _facility_shop_limit(facility_type) > 0 else "已购 %d" % purchase_count,
		"facility_type": facility_type,
		"facility_group": group
	}

func _append_facility_upgrades() -> void:
	for entry: Dictionary in Upgrades.ENTRIES:
		if not Upgrades.owns(progression_state, entry.facility): continue
		var count: int = Upgrades.count(progression_state, entry.id)
		var done: bool = count > 0 and not entry.has("step")
		var status := "已强化" if done else "同类设施共用"
		if entry.has("step"):
			status = "已购 %d 次 · 每次涨价 %d" % [count, int(entry.step)]
		merchant_shop_items.append({
			"id": Upgrades.shop_id(entry.id), "type": &"kitchen_upgrade", "category": &"upgrades",
			"upgrade_id": entry.id, "facility_type": entry.facility, "upgrade_group": entry.facility,
			"title": entry.name, "description": entry.description, "cost": Upgrades.price(entry, count),
			"state_text": status, "purchased": done
		})

func _purchase_stat_upgrade(item_data: Dictionary) -> bool:
	if player == null:
		return false
	var stat_id: StringName = StringName(item_data.get("id", &""))
	match stat_id:
		&"move_speed":
			if player.has_method("add_shop_move_speed_bonus"):
				player.add_shop_move_speed_bonus(1.1)
		&"attack_damage":
			if player.has_method("add_shop_attack_damage_bonus"):
				player.add_shop_attack_damage_bonus(1.1)
		&"max_health":
			if player.has_method("add_shop_max_health_bonus"):
				player.add_shop_max_health_bonus(1)
		_:
			return false
	if progression_state != null:
		progression_state.increment_stat_purchase_count(stat_id)
	return true

func _purchase_frozen_food(item_data: Dictionary) -> bool:
	if storage_manager == null or not storage_manager.has_method("add_stock"):
		return false
	var item_id: StringName = StringName(item_data.get("item_id", &""))
	var amount: int = int(item_data.get("amount", 0))
	if amount <= 0 or item_id not in get_unlocked_frozen_food_ids():
		return false
	storage_manager.add_stock(item_id, amount, &"frozen")
	return true

func _purchase_facility(item_data: Dictionary) -> bool:
	var facility_type := StringName(item_data.get("facility_type", &""))
	var catalog = preload("res://Scripts/Facilities/FacilityCatalog.gd")
	var limit := _facility_shop_limit(facility_type)
	var count: int = progression_state.get_stat_purchase_count(StringName(item_data.id)) if progression_state != null else 0
	if limit > 0 and count >= limit:
		pending_shop_message = "该设施已达到购买上限。"
		return false
	if not facility_purchase_callback.is_valid():
		return false
	if not bool(facility_purchase_callback.call(item_data)):
		pending_shop_message = "厨房暂时没有安全位置放下这个设施。"
		return false
	if progression_state != null:
		progression_state.increment_stat_purchase_count(StringName(item_data.get("id", &"facility")))
	return true

func _purchase_kitchen_upgrade(item_data: Dictionary) -> bool:
	var entry := Upgrades.definition(StringName(item_data.get("upgrade_id", &"")))
	if not Upgrades.can_buy(progression_state, entry): return false
	var current_price := Upgrades.price(entry, Upgrades.count(progression_state, entry.id))
	if int(item_data.get("cost", -1)) != current_price: return false
	if not kitchen_upgrade_callback.is_valid() or not bool(kitchen_upgrade_callback.call(item_data)):
		return false
	progression_state.increment_stat_purchase_count(Upgrades.shop_id(entry.id))
	return true

func _get_shop_categories() -> Array[Dictionary]:
	return [
		{"id": &"stats", "title": "属性"},
		{"id": &"upgrades", "title": "强化"},
		{"id": &"facilities", "title": "设施"},
		{"id": &"frozen", "title": "冷冻食材"}
	]

func _get_shop_item_indices_for_category(category_index: int) -> Array[int]:
	var categories: Array[Dictionary] = _get_shop_categories()
	if category_index < 0 or category_index >= categories.size():
		return []
	var category_id: StringName = StringName(categories[category_index].get("id", &""))
	var indices: Array[int] = []
	for i in range(merchant_shop_items.size()):
		if StringName(merchant_shop_items[i].get("category", &"")) == category_id:
			indices.append(i)
	return indices

func _refresh_shop_category_tabs() -> void:
	if shop_category_tabs == null:
		return
	for child in shop_category_tabs.get_children():
		shop_category_tabs.remove_child(child)
		child.queue_free()

	var left_hint := Label.new()
	left_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	left_hint.custom_minimum_size = Vector2(48.0, 44.0)
	left_hint.add_theme_font_size_override("font_size", 20)
	left_hint.modulate = Color(1.0, 0.9, 0.52, 0.96)
	left_hint.text = "[Q]"
	shop_category_tabs.add_child(left_hint)

	var categories: Array[Dictionary] = _get_shop_categories()
	for i in range(categories.size()):
		var category_data: Dictionary = categories[i]
		var tab := Label.new()
		tab.set_meta("category_tab", true)
		tab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tab.custom_minimum_size = Vector2(170.0, 44.0)
		tab.add_theme_font_size_override("font_size", 23)
		tab.text = String(category_data.get("title", "Category"))
		tab.modulate = Color(1.0, 0.9, 0.52, 1.0) if i == selected_shop_category_index else Color(0.78, 0.8, 0.84, 0.92)
		tab.mouse_filter = Control.MOUSE_FILTER_STOP
		tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tab.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				move_category_selection(i - selected_shop_category_index)
		)
		shop_category_tabs.add_child(tab)

	var right_hint := Label.new()
	right_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	right_hint.custom_minimum_size = Vector2(48.0, 44.0)
	right_hint.add_theme_font_size_override("font_size", 20)
	right_hint.modulate = Color(1.0, 0.9, 0.52, 0.96)
	right_hint.text = "[E]"
	shop_category_tabs.add_child(right_hint)
	var wallet := Label.new()
	wallet.name = "ShopWallet"
	wallet.text = str(get_current_gold())
	wallet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wallet.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wallet.add_theme_font_size_override("font_size", 27)
	wallet.add_theme_color_override("font_color", Color("f4d796"))
	shop_category_tabs.add_child(wallet)
	var coin := preload("res://Scripts/UI/CurrencyIcon.gd").new()
	coin.custom_minimum_size = Vector2(36, 36)
	shop_category_tabs.add_child(coin)
	_resize_shop_header()

func _refresh_shop_item_list() -> void:
	if shop_item_list == null:
		is_refreshing_shop_ui = false
		return
	for child in shop_item_list.get_children():
		shop_item_list.remove_child(child)
		child.queue_free()
	shop_item_panels.clear()
	shop_item_panel_by_index.clear()
	shop_item_footer_by_index.clear()
	shop_section_grids.clear()

	var item_indices: Array[int] = _get_shop_item_indices_for_category(selected_shop_category_index)
	if item_indices.is_empty():
		var empty_label := _shop_label("这个分类下暂时没有商品。", 25)
		shop_item_list.add_child(empty_label)
		return
	var groups: Array[Dictionary] = []
	if selected_shop_category_index == 2:
		for group: StringName in [&"general", &"magic", &"outdoor"]:
			var group_indices: Array[int] = []
			for item_index: int in item_indices:
				if StringName(merchant_shop_items[item_index].get("facility_group", &"general")) == group:
					group_indices.append(item_index)
			if not group_indices.is_empty():
				groups.append({"id": group, "title": _facility_group_title(group), "indices": group_indices})
	elif selected_shop_category_index == 1:
		for facility: StringName in Upgrades.TITLES:
			var indices: Array[int] = []
			for index: int in item_indices:
				if merchant_shop_items[index].get("upgrade_group", &"") == facility:
					indices.append(index)
			if not indices.is_empty():
				groups.append({"id": facility, "title": Upgrades.TITLES[facility], "indices": indices})
	else:
		groups.append({"id": &"", "title": "", "indices": item_indices})
	for group_data: Dictionary in groups:
		var title_text := String(group_data.get("title", ""))
		if not title_text.is_empty():
			var section_title := _shop_label(title_text, 22)
			section_title.name = "FacilitySection_%s" % String(group_data.get("id", &""))
			section_title.modulate = Color("e6c979")
			section_title.custom_minimum_size = Vector2(0, 36)
			section_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			shop_item_list.add_child(section_title)
		var grid := GridContainer.new()
		grid.name = "ShopSectionGrid_%s" % String(group_data.get("id", &"main"))
		grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		grid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		grid.add_theme_constant_override("h_separation", 20)
		grid.add_theme_constant_override("v_separation", 18)
		shop_item_list.add_child(grid)
		shop_section_grids.append(grid)
		for item_index: int in group_data.get("indices", []):
			_add_shop_item_panel(grid, item_index)
	_resize_shop_cards()
	_update_shop_item_highlight_states()

func _add_shop_item_panel(target_grid: GridContainer, item_index: int) -> void:
	var item_data: Dictionary = merchant_shop_items[item_index]
	var food := StringName(item_data.get("type", &"")) == &"frozen_food"
	var panel := Panel.new()
	panel.process_mode = Node.PROCESS_MODE_ALWAYS
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.custom_minimum_size = Vector2(390, 264)
	panel.set_meta("shop_item_index", item_index)
	target_grid.add_child(panel)
	shop_item_panels.append(panel)
	shop_item_panel_by_index[item_index] = panel
	panel.mouse_entered.connect(_on_shop_item_mouse_entered.bind(item_index))
	panel.mouse_exited.connect(_on_shop_item_mouse_exited.bind(item_index))
	panel.gui_input.connect(_on_shop_item_gui_input.bind(item_index))

	var content := MarginContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		content.add_theme_constant_override("margin_" + side, 16)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(content)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(column)

	var header := HBoxContainer.new()
	header.name = "ProductHeader"
	header.add_theme_constant_override("separation", 14)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(header)
	if food:
		var icon_column := VBoxContainer.new()
		icon_column.add_theme_constant_override("separation", 2)
		icon_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var food_icon := ShopVisuals.icon_for(item_data)
		food_icon.custom_minimum_size = Vector2(68, 68)
		food_icon.size = Vector2(68, 68)
		icon_column.add_child(food_icon)
		var stock_label := _shop_label(String(item_data.get("state_text", "")), 18)
		stock_label.name = "FrozenStock"
		stock_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		stock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stock_label.custom_minimum_size.x = 84
		icon_column.add_child(stock_label)
		header.add_child(icon_column)
	else:
		header.add_child(ShopVisuals.icon_for(item_data))
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	heading.add_theme_constant_override("separation", 6)
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(heading)
	var title := _shop_label(String(item_data.get("title", "")), 28)
	title.name = "ProductTitle"
	heading.add_child(title)
	if StringName(item_data.get("type", &"")) == &"facility" and StringName(item_data.get("facility_group", &"")) == &"magic":
		var mana_row := HBoxContainer.new()
		mana_row.name = "FacilityManaCost"
		mana_row.add_theme_constant_override("separation", 5)
		mana_row.tooltip_text = "单次使用的魔力消耗"
		var mana_icon := TextureRect.new()
		mana_icon.texture = preload("res://ArtResource/UI/mana_cost.svg")
		mana_icon.custom_minimum_size = Vector2(26, 26)
		mana_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mana_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mana_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mana_row.add_child(mana_icon)
		var mana_amount := _shop_label(str(Upgrades.magic_cost(self, StringName(item_data.get("facility_type", &"")), preload("res://Scripts/Facilities/FacilityCatalog.gd").magic_cost(StringName(item_data.get("facility_type", &""))))), 22)
		mana_amount.name = "Amount"
		mana_amount.autowrap_mode = TextServer.AUTOWRAP_OFF
		mana_amount.custom_minimum_size.y = 30
		mana_amount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mana_amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mana_amount.modulate = Color("9edfff")
		mana_row.add_child(mana_amount)
		heading.add_child(mana_row)
	var price_row := HBoxContainer.new()
	price_row.visible = not bool(item_data.get("purchased", false))
	price_row.add_theme_constant_override("separation", 8)
	price_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if food:
		var quantity := _shop_label("×%d" % int(item_data.get("amount", 3)), 24)
		quantity.name = "FrozenQuantity"
		quantity.autowrap_mode = TextServer.AUTOWRAP_OFF
		quantity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		quantity.modulate = Color("f1ecd9")
		price_row.add_child(quantity)
	var price_coin := preload("res://Scripts/UI/CurrencyIcon.gd").new()
	price_coin.custom_minimum_size = Vector2(28, 28)
	price_row.add_child(price_coin)
	var cost: int = int(item_data.get("cost", 0))
	var cost_label := _shop_label(str(cost), 28)
	cost_label.name = "ProductPrice"
	cost_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	cost_label.modulate = Color("f4d796") if get_current_gold() >= cost else Color("ff8570")
	price_row.add_child(cost_label)
	var description_text := String(item_data.get("description", ""))
	if not description_text.is_empty():
		var description := _shop_label(description_text, 22 if StringName(item_data.get("type", &"")) == &"facility" else 24)
		description.name = "ProductDescription"
		description.modulate = Color("e0e3cf")
		column.add_child(description)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var footer := _shop_label(String(item_data.get("state_text", "")), 22)
	footer.name = "ProductState"
	footer.visible = true
	footer.modulate = Color("c8cdbb")
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bottom_row := HBoxContainer.new()
	bottom_row.name = "ProductBottom"
	bottom_row.add_theme_constant_override("separation", 10)
	bottom_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(bottom_row)
	footer.visible = not food
	bottom_row.add_child(footer)
	if food:
		var bottom_spacer := Control.new()
		bottom_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bottom_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bottom_row.add_child(bottom_spacer)
	bottom_row.add_child(price_row)
	shop_item_footer_by_index[item_index] = footer

func _shop_label(value: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", ShopStyle.LIGHT)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _facility_group_title(group: StringName) -> String:
	match group:
		&"magic": return "魔力设施"
		&"outdoor": return "户外道具"
	return "通用设施"

func _on_shop_item_mouse_entered(item_index: int) -> void:
	AudioCue.play_ui(&"ui_move")
	if is_refreshing_shop_ui:
		return
	hovered_shop_index = item_index
	_update_shop_item_highlight_states()

func _on_shop_item_mouse_exited(item_index: int) -> void:
	if is_refreshing_shop_ui:
		return
	if hovered_shop_index == item_index:
		hovered_shop_index = -1
	_update_shop_item_highlight_states()

func _on_shop_item_gui_input(event: InputEvent, item_index: int) -> void:
	if event is not InputEventMouseButton:
		return
	var mouse_event := event as InputEventMouseButton
	if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
		AudioCue.play_ui()
		selected_shop_index = item_index
		hovered_shop_index = -1
		_refresh_night_shop_overlay()
		purchase_selected()

func _update_shop_item_highlight_states() -> void:
	var effective_highlight_index: int = _get_shop_highlighted_item_index()
	for item_index in shop_item_panel_by_index.keys():
		var panel: Panel = shop_item_panel_by_index[item_index]
		if panel == null:
			continue
		var is_selected: bool = int(item_index) == selected_shop_index and effective_highlight_index == selected_shop_index
		var is_hovered: bool = int(item_index) == hovered_shop_index
		var style := ShopStyle.panel(is_selected)
		if int(item_index) < merchant_shop_items.size() and bool(merchant_shop_items[int(item_index)].get("purchased", false)):
			style.bg_color = Color("292e2d")
			style.border_color = Color("59615b")
		if is_hovered and not is_selected:
			style.bg_color = Color("354c46")
			style.border_color = Color("dfc68f")
		panel.add_theme_stylebox_override("panel", style)
		var icon: TextureRect = panel.find_child("ProductIcon", true, false)
		if icon != null and icon.material is ShaderMaterial:
			icon.material.set_shader_parameter("selected", 1.0 if is_selected or is_hovered else 0.0)

func _scroll_shop_item_into_view(item_index: int) -> void:
	scroll_request_id += 1
	var request_id: int = scroll_request_id
	if not is_inside_tree() or shop_scroll == null or item_index < 0:
		return
	# Nested containers sort at the end of the frame. Rebuilt cards otherwise
	# still have their initial position, and the scrollbar range may be stale.
	await get_tree().process_frame
	if request_id != scroll_request_id or item_index != selected_shop_index:
		return
	if not is_instance_valid(shop_scroll) or not shop_scroll.is_visible_in_tree():
		return
	var target_panel: Control = shop_item_panel_by_index.get(item_index)
	if is_instance_valid(target_panel):
		var category_items := _get_shop_item_indices_for_category(selected_shop_category_index)
		if not category_items.is_empty() and item_index == category_items.front():
			shop_scroll.scroll_vertical = 0
		shop_scroll.ensure_control_visible(target_panel)

func _get_shop_highlighted_item_index() -> int:
	if hovered_shop_index >= 0:
		return hovered_shop_index
	return selected_shop_index
