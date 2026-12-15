extends Control

signal requested(day_index: int)
signal closed

const Keys = preload("res://Scripts/Input/GameKeys.gd")
const AudioCue = preload("res://Scripts/Audio/AudioCue.gd")
const Style = preload("res://Scripts/UI/AtelierStyle.gd")
var buttons: Array[Button] = []
var selected := 0
var starting := false

func _ready() -> void:
	name = "BossPlaytestPanel"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	add_child(margin)
	var center := CenterContainer.new()
	margin.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 880
	panel.add_theme_stylebox_override("panel", Style.panel())
	center.add_child(panel)
	var padding := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		padding.add_theme_constant_override("margin_" + side, 28)
	panel.add_child(padding)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	padding.add_child(column)
	_add_label(column, "BOSS宴会测试", 38)
	_add_label(column, "直接进入群体客人到来的转场，无需从第一日开始。", 23)
	_add_label(column, "共享耐心倒计时 · 拒绝冰水 · 耐心恢复仅发挥20%", 23)
	_add_label(column, "测试物资：1000金币、各普通食材30份。\n2份BOSS食材放在出生点右侧，可直接拾取。\n包含一道甜品；暂停战斗与地图干扰，专注测试上菜。", 22)
	for entry: Array in [["第四日宴会 · 3位客人 / 7道菜 / 300秒", 3], ["第七日宴会 · 5位客人 / 10道菜 / 420秒", 6], ["返回主菜单", -1]]:
		var button := Button.new()
		button.text = entry[0]
		button.custom_minimum_size.y = 76
		button.add_theme_font_size_override("font_size", 26)
		button.focus_mode = Control.FOCUS_NONE
		var index := buttons.size()
		button.mouse_entered.connect(_select.bind(index))
		button.pressed.connect(_activate.bind(index))
		buttons.append(button)
		column.add_child(button)
	_add_label(column, Keys.text("W/S 或方向键选择 · Space 确认 · Esc / K 返回"), 20)
	hide()

func _add_label(parent: Node, value: String, font_size: int) -> void:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 800
	parent.add_child(label)

func open() -> void:
	starting = false
	show()
	_select(0)

func _select(index: int) -> void:
	selected = wrapi(index, 0, buttons.size())
	for i in range(buttons.size()):
		buttons[i].add_theme_stylebox_override("normal", Style.panel(i == selected))
		buttons[i].add_theme_stylebox_override("hover", Style.panel(true))
		buttons[i].add_theme_stylebox_override("pressed", Style.panel(true))

func _activate(index: int) -> void:
	if starting: return
	AudioCue.play_ui()
	if index == 2:
		hide()
		closed.emit()
	else:
		starting = true
		requested.emit(3 if index == 0 else 6)

func _unhandled_input(event: InputEvent) -> void:
	if not visible or event.is_echo(): return
	if Keys.cancel(event) or event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_activate(2)
	elif Keys.confirm(event):
		get_viewport().set_input_as_handled()
		_activate(selected)
	elif event.is_action_pressed("move_up") or event.is_action_pressed("ui_up"):
		get_viewport().set_input_as_handled()
		_select(selected - 1)
		AudioCue.play_ui(&"ui_move")
	elif event.is_action_pressed("move_down") or event.is_action_pressed("ui_down"):
		get_viewport().set_input_as_handled()
		_select(selected + 1)
		AudioCue.play_ui(&"ui_move")
