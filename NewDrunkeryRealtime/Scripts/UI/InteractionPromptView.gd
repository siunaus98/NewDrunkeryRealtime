extends RefCounted

# Owns presentation nodes and the last rendered actions, never interaction state.
var interaction_button_prompt: Control
var last_prompt_actions: Array[Dictionary] = []

func setup(parent: Node) -> void:
	if not is_instance_valid(parent) or is_instance_valid(interaction_button_prompt):
		return
	var root := Control.new()
	root.name = "InteractionButtonPrompt"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.visible = false
	root.z_index = 30
	root.position = Vector2(-58.0, -154.0)
	root.size = Vector2(116.0, 46.0)
	parent.add_child(root)
	interaction_button_prompt = root

func update_prompt(raw_text: String, bottom_row_y: float, magic_costs: Dictionary = {}) -> void:
	if not is_instance_valid(interaction_button_prompt):
		return
	var actions: Array[Dictionary] = _parse_actions(raw_text)
	for action: Dictionary in actions:
		if magic_costs.has(action.key):
			action["magic_cost"] = int(magic_costs[action.key])
	interaction_button_prompt.visible = not actions.is_empty()
	if actions != last_prompt_actions:
		last_prompt_actions = actions.duplicate(true)
		_rebuild_interaction_keycaps(actions, bottom_row_y)
	else:
		var prompt_y: float = bottom_row_y
		# Keep the bottom key anchored at prompt_y even while the key list is
		# unchanged; otherwise the container would jump back to a top-aligned
		# position every frame after a vertical stack was built.
		interaction_button_prompt.position.y = prompt_y - interaction_button_prompt.size.y + 38.0

func _rebuild_interaction_keycaps(actions: Array[Dictionary], bottom_row_y: float) -> void:
	if not is_instance_valid(interaction_button_prompt):
		return
	for child in interaction_button_prompt.get_children():
		interaction_button_prompt.remove_child(child)
		child.queue_free()
	if actions.is_empty():
		return

	var key_size := Vector2(42.0, 38.0)
	for action: Dictionary in actions:
		var display := preload("res://Scripts/Input/GameKeys.gd").text(String(action.key))
		key_size.x = maxf(key_size.x, ThemeDB.fallback_font.get_string_size(display, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 16)
	var spacing: float = 8.0
	var label_gap: float = 4.0
	var total_width: float = key_size.x
	for action: Dictionary in actions:
		var content_width := maxf(76.0, ThemeDB.fallback_font.get_string_size(String(action.label), HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x)
		if action.has("magic_cost"):
			content_width += 24.0 + maxf(24.0, ThemeDB.fallback_font.get_string_size(str(int(action.magic_cost)), HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x) + 4.0
		total_width = maxf(total_width, key_size.x + label_gap + content_width)
	var total_height: float = key_size.y * actions.size() + spacing * max(actions.size() - 1, 0)
	interaction_button_prompt.size = Vector2(total_width, total_height)
	var prompt_y: float = bottom_row_y
	# Keep the bottom key at the original anchor and stack additional actions
	# upward, so J is above K when both are available.
	interaction_button_prompt.position = Vector2(-total_width * 0.5, prompt_y - total_height + key_size.y)

	for i in range(actions.size()):
		var key: String = String(actions[i].get("key", ""))
		var action_text: String = String(actions[i].get("label", ""))
		var panel := Panel.new()
		panel.name = "Keycap_%s" % key
		panel.position = Vector2(0.0, float(i) * (key_size.y + spacing))
		panel.size = key_size
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.34, 0.34, 0.34, 0.96)
		style.border_color = Color(0.76, 0.76, 0.76, 1.0)
		style.border_width_left = 4
		style.border_width_top = 4
		style.border_width_right = 4
		style.border_width_bottom = 4
		style.corner_radius_top_left = 2
		style.corner_radius_top_right = 2
		style.corner_radius_bottom_left = 2
		style.corner_radius_bottom_right = 2
		style.shadow_color = Color(0.08, 0.08, 0.08, 0.8)
		style.shadow_size = 3
		style.shadow_offset = Vector2(3.0, 3.0)
		preload("res://Scripts/UI/AtelierStyle.gd").finish(style)
		style.set_corner_radius_all(5)
		style.shadow_size = 3
		panel.add_theme_stylebox_override("panel", style)
		interaction_button_prompt.add_child(panel)

		var label := Label.new()
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 22)
		label.modulate = Color(0.95, 0.95, 0.95, 1.0)
		label.text = preload("res://Scripts/Input/GameKeys.gd").text(key)
		panel.add_child(label)

		var text_x := key_size.x + label_gap
		if actions[i].has("magic_cost"):
			var icon := TextureRect.new()
			icon.name = "ManaIcon_%s" % key
			icon.texture = preload("res://ArtResource/UI/mana_cost.svg")
			# Set expansion before size; otherwise TextureRect clamps the first
			# size assignment to the texture's native 48 px minimum.
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.position = Vector2(text_x, float(i) * (key_size.y + spacing) + 9)
			icon.size = Vector2(20, 20)
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			interaction_button_prompt.add_child(icon)
			var amount := Label.new()
			amount.name = "ManaAmount_%s" % key
			amount.position = Vector2(text_x + 24, float(i) * (key_size.y + spacing))
			amount.size = Vector2(maxf(24, ThemeDB.fallback_font.get_string_size(str(int(actions[i].magic_cost)), HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x), key_size.y)
			amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			amount.add_theme_font_size_override("font_size", 26)
			amount.add_theme_color_override("font_color", Color("9edfff"))
			amount.add_theme_color_override("font_outline_color", Color("201b17"))
			amount.add_theme_constant_override("outline_size", 2)
			amount.text = str(int(actions[i].magic_cost))
			interaction_button_prompt.add_child(amount)
			text_x = amount.position.x + amount.size.x + 4
		var action_label := Label.new()
		action_label.name = "ActionLabel_%s" % key
		action_label.position = Vector2(text_x, float(i) * (key_size.y + spacing))
		action_label.size = Vector2(total_width - text_x, key_size.y)
		action_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		action_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		action_label.add_theme_font_size_override("font_size", 22)
		action_label.add_theme_color_override("font_color", Color(0.98, 0.95, 0.86, 1.0))
		action_label.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.05, 0.96))
		action_label.add_theme_constant_override("outline_size", 5)
		action_label.text = action_text
		interaction_button_prompt.add_child(action_label)

func _parse_actions(raw_text: String) -> Array[Dictionary]:
	var actions: Array[Dictionary] = []
	var normalized_text := raw_text.replace("+", "/").replace("、", "/")
	for raw_part in normalized_text.split("/", false):
		var tokens := String(raw_part).strip_edges().split(" ", false)
		if tokens.is_empty():
			continue
		var key := String(tokens[0]).strip_edges().to_upper()
		if key == "空格":
			key = "SPACE"
		elif key == "退出":
			key = "ESC"
		if key not in ["J", "K", "U", "I", "O", "L", "Q", "E", "W", "A", "S", "D", "SPACE", "ESC"]:
			continue
		var action_text := ""
		if tokens.size() > 1:
			action_text = " ".join(tokens.slice(1))
		action_text = _localize_prompt_action(action_text)
		var already_added := false
		for action in actions:
			if String(action.get("key", "")) == key:
				already_added = true
				break
		if not already_added:
			actions.append({"key": key, "label": action_text})
	return actions

func _localize_prompt_action(action_text: String) -> String:
	match action_text.strip_edges().to_upper():
		"TAKE": return "拿起"
		"PLACE", "STORE": return "放下"
		"MOVE": return "搬起"
		"COOK": return "加工"
		"ORDER": return "接单"
		"SERVE": return "上菜"
		"ASSEMBLE": return "组合"
		"TASK": return "任务"
		"FORAGE", "HARVEST", "HOLD": return "采集"
		_: return action_text

