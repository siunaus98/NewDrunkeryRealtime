extends Node

const Keys = preload("res://Scripts/Input/GameKeys.gd")
signal bindings_changed
var defaults: Dictionary = {}
var save_path := "user://input_bindings.cfg"

func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action: StringName in Keys.EXTRA_KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var event := InputEventKey.new()
			event.keycode = Keys.EXTRA_KEYS[action]
			InputMap.action_add_event(action, event)
	for row: Array in Keys.ENTRIES:
		defaults[row[0]] = InputMap.action_get_events(row[0]).duplicate(true)
	load_bindings()

func conflicts(action: StringName, event: InputEvent) -> Array[StringName]:
	var found: Array[StringName] = []
	var gameplay: Array = [&"move_up", &"move_down", &"move_left", &"move_right", &"pickup_drop", &"interact", &"primary_attack", &"dash", &"skill_small", &"skill_big", &"toggle_orders", &"order_previous", &"order_next", &"ui_cancel", &"tutorial_next", &"tutorial_reset"]
	var menus: Array = [&"move_up", &"move_down", &"move_left", &"move_right", &"pickup_drop", &"interact", &"primary_attack", &"order_previous", &"order_next", &"ui_confirm", &"ui_cancel", &"toggle_orders"]
	for row: Array in Keys.ENTRIES:
		var other: StringName = row[0]
		if other == action: continue
		if not (action in gameplay and other in gameplay or action in menus and other in menus): continue
		for bound: InputEvent in InputMap.action_get_events(other):
			if same_button(bound, event):
				found.append(other)
				break
	return found

static func same_button(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventKey and b is InputEventKey:
		return (a.physical_keycode if a.physical_keycode else a.keycode) == (b.physical_keycode if b.physical_keycode else b.keycode)
	return a is InputEventMouseButton and b is InputEventMouseButton and a.button_index == b.button_index

func rebind(action: StringName, event: InputEvent, persist := true) -> String:
	if not defaults.has(action): return "未知操作"
	var normalized := _normalize(event)
	if normalized == null: return "请选择单个按键或鼠标按键"
	if normalized is InputEventKey and normalized.keycode == KEY_ESCAPE and action != &"ui_cancel": return "Esc 保留用于取消与退出"
	if normalized is InputEventKey and normalized.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		var arrows := {KEY_LEFT:&"move_left", KEY_RIGHT:&"move_right", KEY_UP:&"move_up", KEY_DOWN:&"move_down"}
		if action != arrows[normalized.keycode]: return "方向键保留给对应方向，确保菜单始终可操作"
	var collisions := conflicts(action, normalized)
	if not collisions.is_empty():
		for row: Array in Keys.ENTRIES:
			if row[0] == collisions[0]: return "已用于“%s”，请先修改该项" % row[1]
	_set_events(action, [normalized])
	bindings_changed.emit()
	if persist and save_bindings() != OK:
		return "本次已生效，但未能保存按键设置"
	return ""

func _normalize(event: InputEvent) -> InputEvent:
	if event is InputEventKey:
		var code: int = event.physical_keycode if event.physical_keycode else event.keycode
		if code == 0 or OS.get_keycode_string(code).is_empty() or event.alt_pressed or event.ctrl_pressed or event.meta_pressed or event.shift_pressed and code != KEY_SHIFT: return null
		if code in [KEY_ALT, KEY_CTRL, KEY_META]: return null
		var result := InputEventKey.new()
		result.keycode = code
		return result
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]:
		var result := InputEventMouseButton.new()
		result.button_index = event.button_index
		return result
	return null

func _set_events(action: StringName, events: Array) -> void:
	Input.action_release(action)
	# Replace keyboard/mouse only, retaining any future controller bindings.
	for old: InputEvent in InputMap.action_get_events(action):
		if old is InputEventKey or old is InputEventMouseButton: InputMap.action_erase_event(action, old)
	for event: InputEvent in events:
		if event is InputEventKey or event is InputEventMouseButton: InputMap.action_add_event(action, event)
	_sync_navigation()

func _sync_navigation() -> void:
	# Menu navigation follows movement; fixed arrow keys remain a UI fallback.
	for pair: Array in [[&"ui_navigate_left", &"move_left", KEY_LEFT], [&"ui_navigate_right", &"move_right", KEY_RIGHT]]:
		InputMap.action_erase_events(pair[0])
		for event: InputEvent in InputMap.action_get_events(pair[1]): InputMap.action_add_event(pair[0], event)
		var arrow := InputEventKey.new()
		arrow.keycode = pair[2]
		if not InputMap.action_has_event(pair[0], arrow): InputMap.action_add_event(pair[0], arrow)

func restore_defaults(persist := true) -> Error:
	for action: StringName in defaults: _set_events(action, defaults[action])
	bindings_changed.emit()
	return save_bindings() if persist else OK

func save_bindings() -> Error:
	var config := ConfigFile.new()
	for action: StringName in defaults:
		var events: Array = []
		for event: InputEvent in InputMap.action_get_events(action):
			if event is InputEventKey: events.append({"key": event.physical_keycode if event.physical_keycode else event.keycode})
			elif event is InputEventMouseButton: events.append({"mouse": event.button_index})
		config.set_value("bindings", String(action), events)
	return config.save(save_path)

func load_bindings() -> void:
	var config := ConfigFile.new()
	if config.load(save_path) != OK:
		_sync_navigation()
		return
	# Apply the whole profile before checking conflicts: valid key swaps must
	# not be rejected merely because their old defaults are still loaded.
	for action: StringName in defaults:
		var values: Variant = config.get_value("bindings", String(action), [])
		if not values is Array or values.is_empty(): continue
		var events: Array = []
		for value: Variant in values:
			if not value is Dictionary: continue
			var event: InputEvent
			if value.get("key", 0) is int and int(value.get("key", 0)) > 0:
				event = InputEventKey.new()
				event.keycode = value.key
			elif value.get("mouse", 0) is int:
				event = InputEventMouseButton.new()
				event.button_index = value.get("mouse", 0)
			var normalized := _normalize(event)
			if normalized != null and not (normalized is InputEventKey and normalized.keycode == KEY_ESCAPE and action != &"ui_cancel"): events.append(normalized)
		if not events.is_empty(): _set_events(action, events)
	for row: Array in Keys.ENTRIES:
		for event: InputEvent in InputMap.action_get_events(row[0]):
			if not conflicts(row[0], event).is_empty():
				restore_defaults(false)
				return
	_sync_navigation()
	bindings_changed.emit()
