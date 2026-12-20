class_name CodexCatalog
extends RefCounted

const ItemDefinitions = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const IngredientSourceDefs = preload("res://Scripts/Core/IngredientSourceDefs.gd")
const FacilityCatalog = preload("res://Scripts/Facilities/FacilityCatalog.gd")

const BASIC_FACILITIES: Array[Dictionary] = [
	{"id": &"cut_station", "name": "切菜台", "cost": 24, "detail": "将生食材加工为切片。", "texture": "res://ArtResource/Cooker/cut_station.svg"},
	{"id": &"roast_station", "name": "烤台", "cost": 30, "detail": "自动烤制食材，经过全熟后继续加热会焦糊。", "texture": "res://ArtResource/Cooker/roast_station.svg"},
	{"id": &"grind_station", "name": "研磨台", "cost": 28, "detail": "将食材研磨为4份小料。", "texture": "res://ArtResource/Cooker/grind_station.svg"},
	{"id": &"prep_table", "name": "备料桌", "cost": 10, "detail": "存放食材、小料盒与盘子，增加料理区的备料空间。", "texture": "res://ArtResource/Restaurant/prep_table.svg"},
	{"id": &"conveyor", "name": "履带", "cost": 30, "detail": "沿箭头运输物品与玩家，可转接履带。购买自动交互强化后，出口可向合法设施投料或给对应客人上菜。", "texture": "res://ArtResource/Facilities/conveyor.svg"},
	{"id": &"lamp", "name": "明光灯", "cost": 80, "detail": "范围内设施加工效率+25%；购买强化后，范围可扩大或加速效果提高至50%。", "texture": "res://ArtResource/Facilities/lamp.svg"}
]

static func get_dish_subcategories() -> Array[Dictionary]:
	return [
		{"id": &"drink", "name": "酒水"},
		{"id": &"small_plate", "name": "小菜"},
		{"id": &"main_dish", "name": "主菜"},
		{"id": &"dessert", "name": "甜品"},
		{"id": &"boss", "name": "BOSS料理"}
	]

static func get_purchasable_facility_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var seen: Dictionary = {}
	for source: Dictionary in BASIC_FACILITIES:
		_append_facility_entry(entries, seen, source)
	for source: Dictionary in FacilityCatalog.ENTRIES:
		_append_facility_entry(entries, seen, source)
	return entries

static func _append_facility_entry(entries: Array[Dictionary], seen: Dictionary, source: Dictionary) -> void:
	var id := StringName(source.get("id", &""))
	if id == &"" or seen.has(id):
		return
	seen[id] = true
	var texture_path := String(source.get("texture", ""))
	if texture_path.is_empty():
		texture_path = "res://ArtResource/Facilities/%s.svg" % String(id)
	var texture: Texture2D = load(texture_path) if ResourceLoader.exists(texture_path) else null
	var limit := int(source.get("limit", 0))
	var manual_limits := preload("res://Scripts/Progression/NightShopController.gd").SHOP_FACILITY_LIMITS
	if manual_limits.has(id): limit = int(manual_limits[id])
	var limit_text := "可重复购买" if limit <= 0 else "最多购买 %d 个" % limit
	var detail := String(source.get("detail", source.get("description", "")))
	if id == &"lamp": detail += "重叠光照的效率加成按加法叠加。"
	entries.append({
		"id": id,
		"name": String(source.get("name", "设施")),
		"body": "可购买设施\n基础价格：%d 金币\n购买限制：%s\n\n%s" % [int(source.get("cost", 0)), limit_text, detail],
		"texture": texture
	})

static func get_ingredient_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for item_id in ItemDefinitions.get_all_ingredient_ids():
		var meta := _get_ingredient_meta(item_id)
		entries.append({
			"id": item_id,
			"name": ItemDefinitions.get_item_display_name(item_id),
			"body": "类型：%s\n主要来源：%s\n说明：%s" % [
				meta.get("kind", "食材"),
				IngredientSourceDefs.format_source_hint(item_id) if not IngredientSourceDefs.get_sources_for_item(item_id).is_empty() else "击败对应 BOSS",
				ItemDefinitions.get_item_description(item_id)
			],
			"texture": ItemDefinitions.get_item_texture(item_id)
		})
	return entries

static func get_battle_zone_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = [
		{"id": &"near", "name": "近门旱地", "enemies": "沙原禽、疾风沙兔", "texture": null},
		{"id": &"left", "name": "西侧花冠区", "enemies": "脆芽甲虫、莳萝沙甲、砂冠守卫", "texture": null},
		{"id": &"right", "name": "东侧砂谷区", "enemies": "红鬃岩羊、沙漠战驼、日轮沙蛾、裂根兽", "texture": null},
		{"id": &"top", "name": "顶部沙丘区", "enemies": "当日 BOSS", "texture": null}
	]
	for entry: Dictionary in entries:
		var region := StringName(entry.id)
		var feature: String = {
			&"near": "距离料理区最近，开局三种酒水及禽肉、兔肉料理均可在这里取材。",
			&"left": "采集可找到白菜、砂冠花和莳萝。砂冠守卫会加入此区战斗。",
			&"right": "采集可找到沙薯和太阳籽。日轮沙蛾与裂根兽会加入此区战斗。",
			&"top": "BOSS 日的特殊战斗区域。"
		}.get(region, "")
		entry.body = "常驻敌人：%s\n战斗掉落：%s\n采集食材：%s\n特点：%s" % [entry.enemies, IngredientSourceDefs.format_item_list(IngredientSourceDefs.get_enemy_drop_items(region)), IngredientSourceDefs.format_item_list(IngredientSourceDefs.get_forage_items(region)), feature]
		if region != &"top":
			entry.body += "\n菜单引入顺序：中区 → 左区 → 右区"
	return entries

static func get_dish_entries(category: StringName = &"") -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for dish_id in ItemDefinitions.get_all_dish_ids():
		var dish_category := ItemDefinitions.get_item_category(dish_id)
		var is_boss := ItemDefinitions.is_boss_dish(dish_id)
		if category == &"boss":
			if not is_boss:
				continue
		elif is_boss and category != &"":
			continue
		elif category != &"" and dish_category != category:
			continue
		entries.append(_build_dish_entry(dish_id))
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var boss_a := ItemDefinitions.is_boss_dish(a.id)
		var boss_b := ItemDefinitions.is_boss_dish(b.id)
		if boss_a != boss_b:
			return not boss_a
		var stage_a := ItemDefinitions.get_dish_difficulty(a.id)
		var stage_b := ItemDefinitions.get_dish_difficulty(b.id)
		if stage_a != stage_b:
			return stage_a < stage_b
		var source_a := IngredientSourceDefs.get_dish_stage(a.id)
		var source_b := IngredientSourceDefs.get_dish_stage(b.id)
		if source_a != source_b:
			return source_a < source_b
		return String(a.name) < String(b.name)
	)
	return entries

static func _build_dish_entry(dish_id: StringName) -> Dictionary:
	var tier := _get_tier(dish_id)

	return {
		"id": dish_id,
		"name": ItemDefinitions.get_item_display_name(dish_id),
		"category": ItemDefinitions.get_item_category(dish_id),
		"base_gold": ItemDefinitions.get_dish_gold_reward(dish_id),
		"base_xp": ItemDefinitions.get_dish_xp_reward(dish_id),
		"body": "等级：%s\n原料阶段：%s\n备菜：%s\n配方：%s\n说明：%s" % [
			tier,
			IngredientSourceDefs.get_dish_source_text(dish_id),
			ItemDefinitions.get_dish_preparation_text(dish_id),
			_format_recipe(dish_id),
			ItemDefinitions.get_item_description(dish_id)
		],
		"texture": ItemDefinitions.get_item_texture(dish_id),
		"process_states": _get_dish_process_states(dish_id)
	}

static func _get_tier(dish_id: StringName) -> String:
	if ItemDefinitions.is_boss_dish(dish_id):
		return "BOSS"
	if ItemDefinitions.is_barrel_drink(dish_id):
		return "初级"
	match ItemDefinitions.get_dish_difficulty(dish_id):
		1:
			return "初级"
		2:
			return "中级"
		_:
			return "高级"

static func _get_ingredient_meta(item_id: StringName) -> Dictionary:
	return {"kind": "肉类" if item_id in [ItemDefinitions.MEAT_RED_ID, ItemDefinitions.MEAT_WHITE_ID, ItemDefinitions.SHRIMP_ID, ItemDefinitions.CAMEL_MEAT_ID] or ItemDefinitions.is_boss_ingredient(item_id) else "植物食材"}

static func _format_recipe(dish_id: StringName) -> String:
	if ItemDefinitions.is_barrel_drink(dish_id):
		var input_id := ItemDefinitions.get_barrel_input_item_id(dish_id)
		return "%s（酿）*1" % ItemDefinitions.get_item_display_name(input_id)

	var parts: Array[String] = []
	for entry in ItemDefinitions.get_recipe_for_dish(dish_id):
		if not (entry is Dictionary):
			continue
		var item_id := StringName(entry.get("item_id", &""))
		var count := int(entry.get("count", 1))
		parts.append("%s（%s）*%d" % [
			ItemDefinitions.get_item_display_name(item_id),
			_format_entry_process(entry),
			count
		])
	return " + ".join(parts)

static func _format_entry_process(entry: Dictionary) -> String:
	return ItemDefinitions.get_recipe_entry_process_text(entry)

static func _get_dish_process_states(dish_id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	for entry in ItemDefinitions.get_recipe_for_dish(dish_id):
		if not (entry is Dictionary):
			continue
		for process_state in ItemDefinitions.get_recipe_entry_process_states(entry):
			if ItemDefinitions.get_process_icon_texture(process_state) != null and process_state not in result:
				result.append(process_state)
	return result
