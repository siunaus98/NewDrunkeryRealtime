extends PanelContainer

signal continued
var cards: HBoxContainer
var continue_button: Button
var needs_release := true
var opened_frame := -1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 64
	offset_right = -64
	offset_top = 72
	offset_bottom = -72
	add_theme_stylebox_override("panel", preload("res://Scripts/UI/AtelierStyle.gd").panel())
	var margin := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + edge, 24)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	margin.add_child(column)
	var title := Label.new()
	title.text = "新菜谱 · 已全部解锁"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	column.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	cards = HBoxContainer.new()
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", 18)
	scroll.add_child(cards)
	continue_button = Button.new()
	continue_button.text = preload("res://Scripts/Input/GameKeys.gd").text("Space 继续")
	continue_button.focus_mode = Control.FOCUS_NONE
	continue_button.custom_minimum_size.y = 52
	continue_button.add_theme_font_size_override("font_size", 24)
	continue_button.pressed.connect(advance)
	column.add_child(continue_button)
	hide()

func present(ids: Array[StringName]) -> void:
	for child in cards.get_children(): child.free()
	for id in ids:
		var card := preload("res://Scripts/UI/MenuRecipeCard.gd").new()
		card.configure(id, false)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size.x = 250
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_theme_stylebox_override("normal", preload("res://Scripts/UI/AtelierStyle.gd").panel())
		cards.add_child(card)
	needs_release = true
	opened_frame = Engine.get_process_frames()
	show()

func _process(_delta: float) -> void:
	if visible and not Input.is_action_pressed("ui_confirm") and Engine.get_process_frames() > opened_frame: needs_release = false

func advance() -> void:
	if not visible or needs_release or opened_frame == Engine.get_process_frames(): return
	preload("res://Scripts/Audio/AudioCue.gd").play_ui()
	hide()
	continued.emit()
