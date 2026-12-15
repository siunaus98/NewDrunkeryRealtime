extends CanvasLayer

signal confirmed
signal canceled

const Style = preload("res://Scripts/UI/AtelierStyle.gd")
var panel: PanelContainer
var question: Label
var accept_button: Button
var cancel_button: Button
var selected := 1
var opened_frame := -1

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, .45)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 270)
	var background := Style.panel()
	background.bg_color.a = 1.0
	panel.add_theme_stylebox_override("panel", background)
	center.add_child(panel)
	var margins := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]: margins.add_theme_constant_override("margin_" + side, 30)
	panel.add_child(margins)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 24)
	margins.add_child(content)
	var title := Label.new()
	title.text = "放弃本局"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", Style.GOLD)
	content.add_child(title)
	question = Label.new()
	question.text = "确定放弃？"
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	question.size_flags_vertical = Control.SIZE_EXPAND_FILL
	question.custom_minimum_size.y = 72
	question.add_theme_font_size_override("font_size", 28)
	question.add_theme_color_override("font_color", Style.LIGHT)
	content.add_child(question)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 24)
	content.add_child(buttons)
	accept_button = _button("放弃", buttons, 0)
	cancel_button = _button("继续", buttons, 1)
	accept_button.pressed.connect(func() -> void: hide(); confirmed.emit())
	cancel_button.pressed.connect(_cancel)
	cancel_button.set_meta("audio_cue", &"ui_cancel")
	hide()

func _button(text: String, parent: Node, index: int) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(148, 52)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 23)
	button.add_theme_color_override("font_color", Style.LIGHT)
	button.mouse_entered.connect(_select.bind(index))
	parent.add_child(button)
	return button

func popup_centered(_size: Vector2i = Vector2i.ZERO) -> void:
	opened_frame = Engine.get_process_frames()
	_select(1)
	show()

func get_label() -> Label:
	return question

func get_ok_button() -> Button:
	return accept_button

func get_cancel_button() -> Button:
	return cancel_button

func _select(index: int) -> void:
	selected = index
	var choices: Array[Button] = [accept_button, cancel_button]
	for button: Button in choices:
		var style := Style.panel(button == choices[index])
		button.add_theme_stylebox_override("normal", style)
		button.add_theme_stylebox_override("hover", Style.panel(true))
		button.add_theme_stylebox_override("pressed", Style.panel(true))

func _cancel() -> void:
	preload("res://Scripts/Audio/AudioCue.gd").play_ui(&"ui_cancel")
	hide()
	canceled.emit()

func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo(): return
	if Engine.get_process_frames() == opened_frame:
		get_viewport().set_input_as_handled()
		return
	if preload("res://Scripts/Input/GameKeys.gd").cancel(event):
		get_viewport().set_input_as_handled()
		_cancel()
	elif event.is_action_pressed("move_left") or event.is_action_pressed("move_right") or event.is_action_pressed("move_up") or event.is_action_pressed("move_down") or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		get_viewport().set_input_as_handled()
		_select(1 - selected)
		preload("res://Scripts/Audio/AudioCue.gd").play_ui(&"ui_move")
	elif preload("res://Scripts/Input/GameKeys.gd").confirm(event) or event.is_action_pressed("tutorial_next"):
		get_viewport().set_input_as_handled()
		([accept_button, cancel_button][selected] as Button).pressed.emit()
