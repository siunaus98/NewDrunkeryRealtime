extends SceneTree

var failures: Array[String] = []
var main: Node
var shop: Node

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func settle_layout() -> void:
	for frame in range(3):
		await process_frame

func selection_visible() -> bool:
	var panel: Control = shop.shop_item_panel_by_index.get(shop.selected_shop_index)
	if not is_instance_valid(panel):
		return false
	var viewport: Rect2 = shop.shop_scroll.get_global_rect()
	var card: Rect2 = panel.get_global_rect()
	return card.position.y >= viewport.position.y - 1.0 and card.end.y <= viewport.end.y + 1.0

func _run() -> void:
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	var flow: Node = main.get_node("LevelFlowController")
	flow.set_process(false)
	flow.overlay_controller.set_transition_visible(false)
	flow.input_release_guard_active = false
	flow._open_night_shop_overlay()
	shop = flow.night_shop_controller
	shop.move_category_selection(2)
	await settle_layout()
	check(shop.shop_section_grids.size() == 3, "Facility page displays three separate section grids")
	var section_titles: Array[String] = []
	for child: Node in shop.shop_item_list.get_children():
		if child is Label:
			section_titles.append(child.text)
	check(section_titles == ["通用设施", "魔力设施", "户外道具"], "Facility headings appear once in the intended order")
	var displayed_ids: Array[StringName] = []
	for grid: GridContainer in shop.shop_section_grids:
		for panel: Control in grid.get_children():
			var item: Dictionary = shop.merchant_shop_items[int(panel.get_meta("shop_item_index"))]
			displayed_ids.append(item.id)
			check(panel.get_parent() == grid, "Each product belongs to the grid beneath its heading")
			check(panel.find_children("ProductTitle", "Label", true, false).size() == 1, "Each card has a single product title")
			for label: Node in panel.find_children("*", "Label", true, false):
				check(label.text not in section_titles, "Facility cards do not repeat section headings")
	check(displayed_ids.size() == shop._get_shop_item_indices_for_category(2).size(), "All available facilities are displayed exactly once")
	check(paused and shop.shop_scroll.is_visible_in_tree(), "Exercise actual paused shop UI")
	var card_height: float = shop.shop_item_panels[0].size.y
	var row_gap: int = shop.shop_item_list.get_theme_constant("v_separation")
	check(card_height * 2 + row_gap <= shop.shop_scroll.size.y + 1.0, "Shop viewport fits two complete compact rows")
	check(shop.shop_item_panels[0].size.x <= 390 and card_height <= 264, "Cards keep a compact size instead of stretching to fill the viewport")
	for item: Dictionary in shop.merchant_shop_items:
		if item.type == &"facility":
			check(not String(item.description).is_empty(), "All facilities retain a brief functional description")
		check(preload("res://Scripts/UI/ShopItemVisuals.gd").texture_for(item) != null, "Every shop item has an appropriate icon")
	var scrollbar_rect: Rect2 = shop.shop_scroll.get_v_scroll_bar().get_global_rect()
	for panel: Panel in shop.shop_item_panels:
		check(panel.get_global_rect().end.x <= scrollbar_rect.position.x - 24, "Every product leaves a clear gutter before the scrollbar")
	check(shop.shop_category_tabs.get_node("ShopWallet").text == str(flow.progression_state.gold), "Wallet value accompanies currency icon in category header")
	check(root.get_visible_rect().encloses(flow.overlay_controller.overlay_panel.get_global_rect()), "Shop panel stays inside screen")
	shop.move_selection_2d(1, 0)
	await settle_layout()
	var indices: Array[int] = shop._get_shop_item_indices_for_category(2)
	for item: Dictionary in shop.merchant_shop_items:
		check(item.id not in [&"facility_cut_station", &"facility_roast_station", &"facility_grind_station"], "Single-player shop omits duplicate basic cooking stations")
		if item.id in [&"facility_prep_table", &"facility_conveyor", &"facility_lamp"]:
			check(String(item.state_text).contains("/"), "Manual facility shows a finite purchase limit")
	var first_panel: Control = shop.shop_item_panel_by_index[indices.front()]
	check(selection_visible(), "First selection is visible")
	var scroll_rect: Rect2 = shop.shop_scroll.get_global_rect()
	check(scroll_rect.encloses(first_panel.get_global_rect()), "The selected facility card is visible after category navigation")
	check(shop.shop_section_grids.size() == 3, "Grouped facility sections remain independently navigable within the scroll area")
	shop.move_selection_2d(0, 1)
	await settle_layout()
	check(shop.shop_scroll.scroll_vertical == 0, "Moving to second row does not jerk the scroll position")
	shop.move_selection_2d(0, -1)
	await settle_layout()
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://_artifact_work/tutorial/shop_two_rows.png")
	# Walk each row through the real input route, rather than just checking
	# the selected index while every panel still has its default position.
	for row in range(shop._get_shop_rows().size() - 1):
		shop.move_selection_2d(0, 1)
		await settle_layout()
		check(selection_visible(), "Down navigation scrolls selected row %d into view" % (row + 1))
	check(shop.shop_scroll.scroll_vertical > 0, "Page scrolls down beyond the viewport")
	check(shop.shop_item_panel_by_index[indices.front()] == first_panel, "Navigation keeps laid-out cards instead of rebuilding them")
	shop.move_selection_2d(0, 1)
	await settle_layout()
	check(shop.selected_shop_index == indices.front() and selection_visible() and shop.shop_scroll.scroll_vertical == 0, "Last row wraps to visible first item")
	shop.move_selection_2d(-1, 0)
	await settle_layout()
	check(shop.selected_shop_index == indices.back() and selection_visible(), "Left wrap scrolls to the last item")
	# Repeated commands before layout settles must follow only the final cursor.
	shop.move_selection_2d(1, 0)
	shop.move_selection_2d(0, -1)
	shop.move_selection_2d(1, 0)
	shop.move_selection_2d(-1, 0)
	await settle_layout()
	check(shop.selected_shop_index == indices.back() and selection_visible(), "Rapid navigation discards stale scroll requests")
	flow.progression_state.gold = 2000
	shop.set_facility_purchase_callback(func(_item: Dictionary) -> bool: return true)
	var last_id: StringName = shop.merchant_shop_items[shop.selected_shop_index].id
	check(shop.purchase_selected(), "Buy a repeatable facility on the last row")
	await settle_layout()
	check(shop.merchant_shop_items[shop.selected_shop_index].id == last_id and selection_visible(), "Purchase rebuild retains both cursor and visible card")
	# A sold-out card changes the partial rows inside its own section. Up/down
	# must follow visible rows instead of adding three in a flattened list.
	var visible_rows: Array[Array] = shop._get_shop_rows()
	for row_index: int in range(visible_rows.size() - 1):
		for column_index: int in range(visible_rows[row_index].size()):
			shop.selected_shop_index = visible_rows[row_index][column_index]
			shop.move_selection_2d(0, 1)
			var next_row: Array = visible_rows[row_index + 1]
			check(shop.selected_shop_index == next_row[mini(column_index, next_row.size() - 1)], "Down follows actual rows across facility section boundaries")
			await settle_layout()
			check(selection_visible(), "Cross-section navigation keeps the selected card fully visible")
	var limited_index: int = -1
	for index: int in indices:
		if shop.merchant_shop_items[index].id == &"facility_healing_spring":
			limited_index = index
	check(limited_index >= 0, "Limited facility exists for removal case")
	if limited_index >= 0:
		shop.selected_shop_index = limited_index
		shop._refresh_night_shop_overlay()
		await settle_layout()
		var next_id: StringName = shop.merchant_shop_items[limited_index + 1].id
		check(shop.purchase_selected(), "Buy and remove a limited facility")
		await settle_layout()
		check(shop.merchant_shop_items[shop.selected_shop_index].id == next_id and selection_visible(), "Sold-out successor scrolls into view after reflow")
	if OS.get_cmdline_user_args().has("--capture-sections"):
		shop.selected_shop_index = shop._get_shop_item_indices_for_category(2).front()
		shop._refresh_night_shop_overlay()
		await settle_layout()
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_artifact_work/shop_sections"))
		root.get_texture().get_image().save_png("res://_artifact_work/shop_sections/general.png")
		for group: StringName in [&"magic", &"outdoor"]:
			var title: Control = shop.shop_item_list.get_node("FacilitySection_%s" % group)
			shop.shop_scroll.scroll_vertical = roundi(title.position.y)
			await settle_layout()
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://_artifact_work/shop_sections/%s.png" % group)
	shop.move_category_selection(1)
	shop.move_selection_2d(1, 0)
	await settle_layout()
	check(selection_visible(), "Category switch and first navigation show the new selection")
	# The actual shop retains earlier stock as later regions join the menu.
	var items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
	var previous_ids: Array[StringName] = []
	for day in range(7):
		flow.progression_state.day_index = day
		shop._rebuild_merchant_shop_items()
		shop.selected_shop_category_index = 3
		shop.selected_shop_index = -1
		shop._refresh_night_shop_overlay()
		await settle_layout()
		var frozen_indices: Array[int] = shop._get_shop_item_indices_for_category(3)
		var available := shop.get_unlocked_frozen_food_ids() as Array[StringName]
		check(available.size() == (5 if day < 2 else (8 if day < 4 else 12)), "Day %d stocks only introduced regions" % (day + 1))
		check(frozen_indices.size() == available.size(), "Each unlocked ingredient has a selectable shop entry")
		for id: StringName in previous_ids:
			check(id in available, "Previously unlocked frozen ingredient remains available")
		for index: int in frozen_indices:
			var entry: Dictionary = shop.merchant_shop_items[index]
			check(not items.is_boss_ingredient(entry.item_id), "Boss ingredients cannot be purchased")
			check(String(entry.id) == "frozen_%s" % entry.item_id, "Frozen items have stable distinct selection IDs")
			check(int(entry.cost) >= 30 and int(entry.cost) % int(entry.amount) == 0, "Frozen ingredients use whole-unit emergency restocking prices")
			check(entry.state_text == "库存 %d" % shop.storage_manager.get_stock(entry.item_id), "Frozen card inventory text contains no purchase-quantity duplicate")
		if day < 4:
			check(items.MEAT_RED_ID not in available and items.VEG_ROOT_ID not in available, "Eastern ingredients stay locked until day five")
			check(not shop._purchase_frozen_food(shop._build_frozen_food_shop_item(items.MEAT_RED_ID)), "Purchase rejects a locked ingredient even through a stale entry")
		var entry: Dictionary = shop.merchant_shop_items[frozen_indices.back()]
		shop.selected_shop_index = frozen_indices.back()
		var food_panel: Panel = shop.shop_item_panel_by_index.get(frozen_indices.back())
		check(food_panel.find_child("FrozenStock", true, false) != null and food_panel.find_child("FrozenQuantity", true, false) != null, "Frozen card shows stock below its icon and purchase quantity separately")
		var stock_before: int = shop.storage_manager.get_frozen_stock(entry.item_id)
		var gold_before: int = flow.progression_state.gold
		check(shop.purchase_selected(), "Unlocked frozen food can be purchased")
		await settle_layout()
		check(shop.storage_manager.get_frozen_stock(entry.item_id) == stock_before + 3 and flow.progression_state.gold == gold_before - int(entry.cost), "Purchase adds frozen stock and charges its difficulty-based price once")
		check(shop.merchant_shop_items[shop.selected_shop_index].id == entry.id and selection_visible(), "Frozen purchase preserves the selected ingredient and scroll position")
		var bar_rect: Rect2 = shop.shop_scroll.get_v_scroll_bar().get_global_rect()
		for panel: Panel in shop.shop_item_panels:
			check(panel.get_global_rect().end.x <= bar_rect.position.x - 24, "Frozen food cards retain the scrollbar gutter after purchase")
		previous_ids = available
	check(shop._frozen_food_price(items.EGG_ID) > shop._frozen_food_price(items.RICE_ID), "Low-yield fruit costs more than abundant grain")
	check(shop._frozen_food_price(items.MEAT_WHITE_ID) > shop._frozen_food_price(items.EGG_ID), "Central combat meat costs more than central forage")
	check(shop._frozen_food_price(items.SHRIMP_ID) > shop._frozen_food_price(items.MEAT_WHITE_ID), "Faster hare costs more than poultry")
	check(shop._frozen_food_price(items.TOFU_ID) > shop._frozen_food_price(items.MUSHROOM_ID), "Low-yield flower costs more than dill with forage and battle sources")
	check(shop._frozen_food_price(items.CAMEL_MEAT_ID) > shop._frozen_food_price(items.MEAT_RED_ID), "Tougher camel costs more than sheep")
	main.queue_free()
	await process_frame
	print("SHOP SCROLL: %d failures; actual paused UI, row navigation, wrapping, rapid input and purchase reflow" % failures.size())
	quit(0 if failures.is_empty() else 1)
