extends RefCounted

const ENTRIES = [
	[&"move_up", "向上移动 / 采集上方"], [ &"move_down", "向下移动 / 采集下方"],
	[&"move_left", "向左移动 / 采集左侧"], [&"move_right", "向右移动 / 采集右侧"],
	[&"pickup_drop", "取放 / 上菜 / 清洗"], [&"interact", "互动 / 加工 / 搬运 / 返回"],
	[&"primary_attack", "攻击 / 转向 / 营业 / 刷新"], [&"dash", "冲刺"],
	[&"skill_small", "小技能"], [&"skill_big", "大技能"],
	[&"toggle_orders", "订单收展 / 简述详细"], [&"order_previous", "上一订单 / 上一分类"],
	[&"order_next", "下一订单 / 下一分类"], [&"ui_confirm", "菜单选择 / 确认"],
	[&"ui_cancel", "暂停 / 退出"],
	[&"tutorial_next", "教学下一句 / 继续"],
	[&"tutorial_reset", "重置教学"]
]
const EXTRA_KEYS = {&"order_previous": KEY_Q, &"order_next": KEY_E, &"tutorial_next": KEY_ENTER, &"tutorial_reset": KEY_F5}
const TOKENS = {"W":&"move_up", "S":&"move_down", "A":&"move_left", "D":&"move_right", "J":&"pickup_drop", "K":&"interact", "L":&"primary_attack", "U":&"skill_small", "I":&"skill_big", "Space":&"ui_confirm", "SP":&"dash", "Tab":&"toggle_orders", "TAB":&"toggle_orders", "Q":&"order_previous", "E":&"order_next", "Enter":&"tutorial_next", "F5":&"tutorial_reset", "Esc":&"ui_cancel"}
static var token_expression: RegEx

static func manager() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("InputBindings") if tree != null else null

static func label(action: StringName) -> String:
	if not InputMap.has_action(action): return "?"
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			var code: int = event.physical_keycode if event.physical_keycode else event.keycode
			match code:
				KEY_SPACE: return "Space"
				KEY_ESCAPE: return "Esc"
				KEY_ENTER: return "Enter"
				KEY_UP: return "↑"
				KEY_DOWN: return "↓"
				KEY_LEFT: return "←"
				KEY_RIGHT: return "→"
			return OS.get_keycode_string(code)
		if event is InputEventMouseButton:
			return {MOUSE_BUTTON_LEFT:"鼠左", MOUSE_BUTTON_RIGHT:"鼠右", MOUSE_BUTTON_MIDDLE:"鼠中", MOUSE_BUTTON_XBUTTON1:"鼠侧1", MOUSE_BUTTON_XBUTTON2:"鼠侧2"}.get(event.button_index, event.as_text())
	return "?"

static func text(value: String) -> String:
	# Replace authored key tokens once, never the replacement text again. Match
	# complete Latin tokens so dish names, BOSS, cooldowns and prose stay intact.
	if token_expression == null:
		token_expression = RegEx.new()
		token_expression.compile("(?<![A-Za-z0-9_])(WASD|Space|Enter|TAB|Tab|ESC|Esc|F5|SP|空格|[WSADJKLUIQE])(?![A-Za-z0-9_])")
	var result := ""
	var cursor := 0
	for hit: RegExMatch in token_expression.search_all(value):
		result += value.substr(cursor, hit.get_start() - cursor)
		var token := hit.get_string()
		if token == "空格": token = "Space"
		if token == "ESC": token = "Esc"
		result += "/".join([label(&"move_up"), label(&"move_left"), label(&"move_down"), label(&"move_right")]) if token == "WASD" else label(TOKENS[token])
		cursor = hit.get_end()
	return result + value.substr(cursor)

static func cancel(event: InputEvent) -> bool:
	return pressed(event, &"ui_cancel") or pressed(event, &"interact") or event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE

static func confirm(event: InputEvent) -> bool:
	return event.is_action_pressed("ui_confirm") or event.is_action_pressed("pickup_drop")

static func pressed(event: InputEvent, action: StringName) -> bool:
	if event.is_action_pressed(action): return true
	# Synthetic events and some layouts report only the physical code. Match
	# against the current binding, never a fallback to an old default letter.
	if not event is InputEventKey or not event.pressed or event.keycode != 0: return false
	for bound: InputEvent in InputMap.action_get_events(action):
		if bound is InputEventKey and event.physical_keycode == (bound.physical_keycode if bound.physical_keycode else bound.keycode): return true
	return false
