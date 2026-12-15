extends VBoxContainer

const Keys = preload("res://Scripts/Input/GameKeys.gd")
const Style = preload("res://Scripts/UI/AtelierStyle.gd")
var buttons: Array[Button] = []
var selected := 0
var capture_action: StringName = &""
var capture_frame := -1
var status: Label
var scroll: ScrollContainer
var defaults_button: Button
var reset_pending := false

func _ready() -> void:
	add_theme_constant_override("separation", 14)
	status = Label.new()
	status.text = "选择一项，再按新按键；Esc 取消录入。"
	status.custom_minimum_size.y = 42
	status.add_theme_font_size_override("font_size", 23)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	for index in range(Keys.ENTRIES.size()):
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, 46)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 21)
		button.pressed.connect(begin_capture.bind(index))
		grid.add_child(button)
		buttons.append(button)
	defaults_button = Button.new()
	defaults_button.text = "恢复默认按键"
	defaults_button.custom_minimum_size = Vector2(280, 48)
	defaults_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	defaults_button.focus_mode = Control.FOCUS_NONE
	defaults_button.add_theme_font_size_override("font_size", 23)
	defaults_button.pressed.connect(_restore_defaults)
	add_child(defaults_button)
	Keys.manager().bindings_changed.connect(refresh)
	refresh()

func begin_capture(index: int) -> void:
	selected = index
	capture_action = Keys.ENTRIES[index][0]
	capture_frame = Engine.get_process_frames()
	reset_pending = false
	defaults_button.text = "恢复默认按键"
	status.text = "“%s”：请按新按键或鼠标键 · Esc 取消" % Keys.ENTRIES[index][1]
	refresh()

func cancel_capture() -> void:
	preload("res://Scripts/Audio/AudioCue.gd").play_ui(&"ui_cancel")
	capture_action = &""
	status.text = "已取消录入，原按键保持不变。"
	refresh()

func refresh() -> void:
	for index in range(buttons.size()):
		buttons[index].text = "%s    %s" % [Keys.ENTRIES[index][1], "等待按键…" if capture_action == Keys.ENTRIES[index][0] else Keys.label(Keys.ENTRIES[index][0])]
		buttons[index].add_theme_stylebox_override("normal", Style.panel(index == selected))
		buttons[index].add_theme_stylebox_override("hover", Style.panel(true))

func handle_input(event: InputEvent) -> bool:
	if not is_visible_in_tree(): return false
	if capture_action != &"":
		if event is InputEventKey or event is InputEventMouseButton:
			if not event.pressed or event.is_echo() or Engine.get_process_frames() <= capture_frame: return true
			if event is InputEventKey and event.keycode == KEY_ESCAPE:
				cancel_capture()
				return true
			var error: String = Keys.manager().rebind(capture_action, event)
			if not error.is_empty():
				status.text = error + " · 请重试，Esc 取消"
			else:
				capture_action = &""
				status.text = "已保存 · 立即生效"
				refresh()
			return true
		return false
	# Mouse clicks outside capture belong to the clicked GUI button, even
	# when that mouse button is also the menu-confirm binding.
	if event is InputEventMouseButton: return false
	if not event.is_pressed() or event.is_echo(): return false
	if event.is_action_pressed("ui_confirm"):
		preload("res://Scripts/Audio/AudioCue.gd").play_ui()
		if selected == buttons.size(): _restore_defaults()
		else: begin_capture(selected)
		return true
	var change := 0
	if event.is_action_pressed("move_up") or event.is_action_pressed("ui_up"): change = -2
	elif event.is_action_pressed("move_down") or event.is_action_pressed("ui_down"): change = 2
	elif event.is_action_pressed("move_left") or event.is_action_pressed("ui_left"): change = -1
	elif event.is_action_pressed("move_right") or event.is_action_pressed("ui_right"): change = 1
	if change:
		preload("res://Scripts/Audio/AudioCue.gd").play_ui(&"ui_move")
		selected = clampi(selected + change, 0, buttons.size())
		refresh()
		defaults_button.add_theme_stylebox_override("normal", Style.panel(selected == buttons.size()))
		if selected < buttons.size(): scroll.ensure_control_visible(buttons[selected])
		return true
	return false

func _restore_defaults() -> void:
	if not reset_pending:
		reset_pending = true
		defaults_button.text = "再次确认恢复默认"
		status.text = "恢复后将覆盖全部自定义按键。再次点击确认。"
		return
	capture_action = &""
	reset_pending = false
	var error: Error = Keys.manager().restore_defaults()
	defaults_button.text = "恢复默认按键"
	status.text = "已恢复并保存默认按键" if error == OK else "已恢复，但保存失败"
	refresh()
