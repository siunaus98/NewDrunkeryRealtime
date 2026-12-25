extends Control

const AudioCue = preload("res://Scripts/Audio/AudioCue.gd")

const MAIN_SCENE_PATH := "res://Scenes/Main/main.tscn"
const PLAYER_AVATAR := preload("res://ArtResource/Player/CBB_QQ_172x271.png")
const CodexController = preload("res://Scripts/UI/CodexController.gd")
const HelpSettingsPanel = preload("res://Scripts/UI/HelpSettingsPanel.gd")
const SmallSkillDefs = preload("res://Scripts/Player/SmallSkillDefs.gd")
const BigSkillDefs = preload("res://Scripts/Player/BigSkillDefs.gd")
const Keys = preload("res://Scripts/Input/GameKeys.gd")
const DiceDefs = preload("res://Scripts/Player/LuckyDiceDefs.gd")
const VanillaDefs = preload("res://Scripts/Player/VanillaSkillDefs.gd")
const NefertitiDefs = preload("res://Scripts/Player/NefertitiSkillDefs.gd")
const ABILITY_ICONS := {
	&"dash": preload("res://ArtResource/UI/dash.svg"),
	&"skill_small": preload("res://ArtResource/UI/small_skill.svg"),
	&"skill_big": preload("res://ArtResource/UI/ultimate_skill.svg")
}
const CHINESE_FONT_NAMES := [
	"PingFang SC",
	"Hiragino Sans GB",
	"Heiti SC",
	"Songti SC",
	"Arial Unicode MS"
]

const CHARACTER_OPTIONS := {
	&"nefertiti": {
		"name": "纳芙蒂蒂", "role": "流浪神侍 / 狩猎与护卫",
		"intro": "以生命发动狩猎，在生命与魔力间维持平衡；关键时刻挥斩护住同伴。当前使用临时立绘。",
		"story": ["离开太阳神庙的猫娘神侍，平时散漫慵懒，关键时刻总会护住同伴。"]
	},
	&"vanilla": {
		"name": "梵倪拉", "role": "失格女神 / 经营成长与宴会增益",
		"intro": "通过采集、击杀与上菜收回神权。五种神力轮流显现，为宴席创造机会。当前使用临时立绘。",
		"story": ["失去神位的美酒与美食女神，正在酒馆中重新积攒信仰。"]
	},
	&"chi_baobao": {
		"name": "池饱饱",
		"role": "幸运料理人 / 服务与救场",
		"intro": "总能把翻车做成能上桌的一盘。",
		"story": [
			"她第一次踏进酒馆时，先学会的不是切菜，而是怎么在锅铲、客人和敌人同时喊人的时候，把盘子端稳。",
			"池饱饱的自我评价很朴素：不一定每局都漂亮，但至少要把每次翻车都修成能上桌的东西。",
			"她不太信命运会自动帮忙，更信另一件事：只要还在厨房里站着，就总还有一次翻回来的机会。"
		]
	}
}

const BIG_SKILL_OPTIONS := [
	{"id": BigSkillDefs.BASE, "name": "稳住这锅", "summary": "基础技能"},
	{"id": BigSkillDefs.EXTEND, "name": "忙中有序", "summary": "完成工作与上菜可以续时"},
	{"id": BigSkillDefs.FOCUS, "name": "专心掌勺", "summary": "持续时间更长并免疫控制"},
	{"id": BigSkillDefs.AURA, "name": "灶火共鸣", "summary": "范围内设施获得效率增益"},
	{"id": BigSkillDefs.INSTANT, "name": "连环快手", "summary": "数次手动工作瞬间完成"},
	{"id": BigSkillDefs.SIGNATURE, "name": "名灶点化", "summary": "长期强化一台料理设施"},
	{"id": BigSkillDefs.RECOVERY, "name": "回春开席", "summary": "完成工作回复生命与魔力"}
]

enum ScreenMode {
	TITLE,
	PREPARE
}

enum PrepareFocusSection {
	CHARACTER,
	ACTION
}

var current_mode: ScreenMode = ScreenMode.TITLE
var selected_character_id: StringName = &"chi_baobao"
var selected_small_skill_id: StringName = &"rush_order"
var selected_big_skill_id: StringName = BigSkillDefs.BASE
var small_skill_selector: OptionButton
var small_skill_detail: RichTextLabel
var big_skill_selector: OptionButton
var big_skill_detail: RichTextLabel

var title_root: Control
var prepare_root: Control
var selected_summary_label: Label
var character_name_label: Label
var character_role_label: Label
var character_intro_label: Label
var character_avatar_button: Button
var vanilla_avatar_button: Button
var nefertiti_avatar_button: Button
var passive_column: VBoxContainer
var abilities_column: VBoxContainer
var title_menu_buttons: Array[Button] = []
var prepare_action_buttons: Array[Button] = []
var prepare_start_button: Button
var codex_controller: CodexController
var help_settings_panel: CanvasLayer
var title_confirm_hint: Label
var selected_title_menu_index: int = 0
var prepare_focus_section: PrepareFocusSection = PrepareFocusSection.CHARACTER
var prepare_focus_index: int = 0
var is_character_confirmed: bool = false
var detail_focus_kind: StringName = &"small_skill"
var detail_focus_id: StringName = &"rush_order"
var chinese_ui_font: Font
var starting_profile: Dictionary = {}
var ability_key_labels: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	starting_profile = _read_starting_profile()
	AudioCue.play_music(&"title")
	_apply_chinese_ui_font()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_title_screen()
	_build_prepare_screen()
	_build_codex()
	help_settings_panel = HelpSettingsPanel.new()
	add_child(help_settings_panel)
	_show_title()

func _unhandled_input(event: InputEvent) -> void:
	if help_settings_panel != null and help_settings_panel.visible:
		return
	if event.is_echo():
		return
	if _is_modifier_only_key_event(event):
		return
	if current_mode == ScreenMode.TITLE and _is_ui_confirm_pressed(event):
		AudioCue.play_ui()
		_activate_selected_title_menu_item()
		_mark_input_as_handled()
		return
	if current_mode == ScreenMode.TITLE:
		if _is_down_pressed(event):
			_move_title_menu_selection(1)
			AudioCue.play_ui(&"ui_move")
			_mark_input_as_handled()
			return
		if _is_up_pressed(event):
			_move_title_menu_selection(-1)
			AudioCue.play_ui(&"ui_move")
			_mark_input_as_handled()
			return
	if current_mode == ScreenMode.PREPARE:
		if _is_ui_confirm_pressed(event):
			_mark_input_as_handled()
			AudioCue.play_ui()
			_activate_prepare_focus()
			return
		if _is_ui_cancel_pressed(event):
			_show_title()
			AudioCue.play_ui(&"ui_cancel")
			_mark_input_as_handled()
			return
		if _is_right_pressed(event):
			AudioCue.play_ui(&"ui_move")
			_move_prepare_focus_horizontal(1)
			_mark_input_as_handled()
			return
		if _is_left_pressed(event):
			AudioCue.play_ui(&"ui_move")
			_move_prepare_focus_horizontal(-1)
			_mark_input_as_handled()
			return
		if _is_down_pressed(event):
			AudioCue.play_ui(&"ui_move")
			_move_prepare_focus_vertical(1)
			_mark_input_as_handled()
			return
		if _is_up_pressed(event):
			AudioCue.play_ui(&"ui_move")
			_move_prepare_focus_vertical(-1)
			_mark_input_as_handled()
			return

func _is_modifier_only_key_event(event: InputEvent) -> bool:
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed:
		return false
	return key_event.keycode in [
		Key.KEY_ALT,
		Key.KEY_CTRL,
		Key.KEY_META
	] or key_event.physical_keycode in [
		Key.KEY_ALT,
		Key.KEY_CTRL,
		Key.KEY_META
	]

func _apply_chinese_ui_font() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(CHINESE_FONT_NAMES)
	chinese_ui_font = font
	add_theme_font_override("font", chinese_ui_font)

func _mark_input_as_handled() -> void:
	var viewport := get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()

func _is_up_pressed(event: InputEvent) -> bool:
	return event.is_action_pressed("move_up") or event.is_action_pressed("ui_up")

func _is_down_pressed(event: InputEvent) -> bool:
	return event.is_action_pressed("move_down") or event.is_action_pressed("ui_down")

func _is_left_pressed(event: InputEvent) -> bool:
	return event.is_action_pressed("move_left") or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_navigate_left")

func _is_right_pressed(event: InputEvent) -> bool:
	return event.is_action_pressed("move_right") or event.is_action_pressed("ui_right") or event.is_action_pressed("ui_navigate_right")

func _is_ui_confirm_pressed(event: InputEvent) -> bool:
	return event.is_action_pressed("ui_confirm")

func _is_ui_cancel_pressed(event: InputEvent) -> bool:
	return event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact")

func _is_key_pressed(event: InputEvent, keycode: Key) -> bool:
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed:
		return false
	return key_event.keycode == keycode or key_event.physical_keycode == keycode

func _build_background() -> void:
	var base := ColorRect.new()
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.color = Color(0.045, 0.055, 0.06, 1.0)
	add_child(base)

	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("172b2e"), Color("243532"), Color("483522")])
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(1, 0)
	texture.fill_to = Vector2(0, 1)
	var wash := TextureRect.new()
	wash.texture = texture
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wash)
	var backdrop := preload("res://Scripts/UI/TitleBackdrop.gd").new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

func _build_title_screen() -> void:
	title_root = Control.new()
	title_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(title_root)

	var content := VBoxContainer.new()
	content.set_anchors_preset(Control.PRESET_CENTER)
	content.size = Vector2(760.0, 900.0)
	content.position = Vector2(-380.0, -450.0)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 14)
	title_root.add_child(content)

	var title := Label.new()
	title.text = "New Drunkery"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 78)
	title.modulate = Color(1.0, 0.88, 0.56, 1.0)
	content.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "异世界酒馆试营业"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 30)
	subtitle.modulate = Color(0.86, 0.9, 0.88, 0.9)
	content.add_child(subtitle)

	var version_label := Label.new()
	version_label.name = "VersionLabel"
	version_label.text = "版本 " + String(ProjectSettings.get_setting("application/config/version", "dev"))
	version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	version_label.add_theme_font_size_override("font_size", 16)
	version_label.modulate = Color(0.75, 0.8, 0.78, 0.72)
	version_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(version_label)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(1.0, 28.0)
	content.add_child(spacer)

	var start_button := _create_menu_button("开始")
	start_button.pressed.connect(_show_prepare)
	start_button.mouse_entered.connect(_set_title_menu_selection.bind(0))
	content.add_child(start_button)

	var codex_button := _create_menu_button("图鉴")
	codex_button.pressed.connect(_open_codex)
	codex_button.mouse_entered.connect(_set_title_menu_selection.bind(1))
	content.add_child(codex_button)
	var tutorial_button := _create_menu_button("教学模式")
	tutorial_button.pressed.connect(_start_tutorial)
	tutorial_button.mouse_entered.connect(_set_title_menu_selection.bind(2))
	content.add_child(tutorial_button)
	var manual_button := _create_menu_button("说明书")
	manual_button.pressed.connect(_open_manual)
	manual_button.mouse_entered.connect(_set_title_menu_selection.bind(3))
	content.add_child(manual_button)
	var settings_button := _create_menu_button("设置")
	settings_button.pressed.connect(_open_settings)
	settings_button.mouse_entered.connect(_set_title_menu_selection.bind(4))
	content.add_child(settings_button)

	var exit_button := _create_menu_button("结束")
	exit_button.pressed.connect(_quit_game)
	exit_button.mouse_entered.connect(_set_title_menu_selection.bind(5))
	content.add_child(exit_button)
	title_menu_buttons = [start_button, codex_button, tutorial_button, manual_button, settings_button, exit_button]

	var hint := Label.new()
	title_confirm_hint = hint
	hint.name = "TitleConfirmHint"
	hint.text = preload("res://Scripts/Input/GameKeys.gd").text("Space 确认")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 18)
	hint.modulate = Color(0.78, 0.82, 0.8, 0.72)
	content.add_child(hint)
	preload("res://Scripts/Input/GameKeys.gd").manager().bindings_changed.connect(_refresh_keys)

func _refresh_keys() -> void:
	title_confirm_hint.text = preload("res://Scripts/Input/GameKeys.gd").text("Space 确认")
	for action: StringName in ability_key_labels:
		ability_key_labels[action].text = Keys.label(action)
	_refresh_selection_state()

func _build_prepare_screen() -> void:
	prepare_root = Control.new()
	prepare_root.name = "CharacterSelect"
	prepare_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	prepare_root.visible = false
	add_child(prepare_root)
	var root_margin := MarginContainer.new()
	root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]: root_margin.add_theme_constant_override("margin_"+side, 64)
	for side: String in ["top", "bottom"]: root_margin.add_theme_constant_override("margin_"+side, 24)
	prepare_root.add_child(root_margin)
	var frame := _prepare_card("", "SelectionFrame", 22)
	root_margin.add_child(frame.panel)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	frame.content.add_child(page)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var page_header := HBoxContainer.new()
	page_header.alignment = BoxContainer.ALIGNMENT_CENTER
	page.add_child(page_header)
	var page_title := Label.new()
	page_title.text = "选择角色"
	page_title.add_theme_font_size_override("font_size", 38)
	page_title.modulate = Color(1.0, 0.88, 0.56, 1.0)
	page_header.add_child(page_title)
	var main_row := HBoxContainer.new()
	main_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_row.add_theme_constant_override("separation", 28)
	main_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(main_row)
	var character_card := _prepare_card("", "CharacterPortrait", 20)
	character_card.panel.custom_minimum_size.x = 308
	main_row.add_child(character_card.panel)
	var character_column: VBoxContainer = character_card.content
	character_column.alignment = BoxContainer.ALIGNMENT_CENTER
	character_column.add_theme_constant_override("separation", 18)
	var avatar_panel := _create_avatar_button()
	avatar_panel.custom_minimum_size = Vector2(250, 230)
	avatar_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	avatar_panel.pressed.connect(_select_character.bind(&"chi_baobao", true))
	avatar_panel.mouse_entered.connect(_set_prepare_focus.bind(PrepareFocusSection.CHARACTER, 0))
	character_avatar_button = avatar_panel
	character_column.add_child(avatar_panel)
	var character_tag := Label.new()
	character_tag.text = "池饱饱"
	character_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	character_tag.add_theme_font_size_override("font_size", 30)
	character_tag.modulate = Color(1.0, 0.94, 0.72, 1.0)
	character_column.add_child(character_tag)
	vanilla_avatar_button = _create_avatar_button()
	vanilla_avatar_button.custom_minimum_size = Vector2(250, 190)
	vanilla_avatar_button.icon = preload("res://ArtResource/Player/VanillaPlaceholder.svg")
	vanilla_avatar_button.text = "梵倪拉\n临时立绘"
	vanilla_avatar_button.pressed.connect(_select_character.bind(&"vanilla", true))
	vanilla_avatar_button.mouse_entered.connect(_set_prepare_focus.bind(PrepareFocusSection.CHARACTER, 1))
	character_column.add_child(vanilla_avatar_button)

	nefertiti_avatar_button = _create_avatar_button()
	nefertiti_avatar_button.custom_minimum_size = Vector2(250, 190)
	nefertiti_avatar_button.icon = preload("res://ArtResource/Player/NefertitiPlaceholder.svg")
	nefertiti_avatar_button.text = "纳芙蒂蒂\n临时立绘"
	nefertiti_avatar_button.pressed.connect(_select_character.bind(&"nefertiti", true))
	nefertiti_avatar_button.mouse_entered.connect(_set_prepare_focus.bind(PrepareFocusSection.CHARACTER, 2))
	character_column.add_child(nefertiti_avatar_button)
	var detail_column := VBoxContainer.new()
	detail_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_column.add_theme_constant_override("separation", 14)
	main_row.add_child(detail_column)

	character_name_label = Label.new()
	character_name_label.add_theme_font_size_override("font_size", 36)
	character_name_label.modulate = Color(0.98, 0.92, 0.74, 1.0)
	detail_column.add_child(character_name_label)
	character_role_label = Label.new()
	character_role_label.add_theme_font_size_override("font_size", 21)
	character_role_label.modulate = Color("9bd5ed")
	detail_column.add_child(character_role_label)
	character_intro_label = Label.new()
	character_intro_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	character_intro_label.add_theme_font_size_override("font_size", 24)
	character_intro_label.modulate = Color(0.82, 0.9, 0.9, 0.94)
	detail_column.add_child(character_intro_label)
	var info_row := HBoxContainer.new()
	info_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_row.add_theme_constant_override("separation", 14)
	detail_column.add_child(info_row)
	passive_column = VBoxContainer.new()
	passive_column.name = "CharacterPassive"
	passive_column.custom_minimum_size.x = 470
	info_row.add_child(passive_column)
	_build_passive_card(passive_column)
	var abilities := VBoxContainer.new()
	abilities.name = "StartingAbilities"
	abilities.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	abilities.add_theme_constant_override("separation", 14)
	info_row.add_child(abilities)
	abilities_column = abilities
	_build_starting_abilities(abilities)
	selected_summary_label = Label.new()
	selected_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	selected_summary_label.add_theme_font_size_override("font_size", 18)
	selected_summary_label.modulate = Color(0.72, 0.82, 0.84, 0.9)
	var action_row := HBoxContainer.new()
	action_row.alignment = BoxContainer.ALIGNMENT_END
	action_row.add_theme_constant_override("separation", 14)
	page.add_child(action_row)
	selected_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selected_summary_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	action_row.add_child(selected_summary_label)
	var back_button := _create_footer_button("返回标题")
	back_button.pressed.connect(_show_title)
	back_button.mouse_entered.connect(_set_prepare_focus.bind(PrepareFocusSection.ACTION, 0))
	action_row.add_child(back_button)

	var start_button := _create_footer_button("开始游戏")
	start_button.pressed.connect(_start_run)
	start_button.mouse_entered.connect(_set_prepare_focus.bind(PrepareFocusSection.ACTION, 1))
	prepare_start_button = start_button
	action_row.add_child(start_button)
	prepare_action_buttons = [back_button, start_button]

	_refresh_character_details()
	_refresh_selection_state()

func _build_passive_card(parent: VBoxContainer) -> void:
	if selected_character_id == &"nefertiti":
		var card := _prepare_card("被动 / 平衡", "NefertitiBalance", 16)
		parent.add_child(card.panel)
		var text := Label.new()
		text.custom_minimum_size.x = 430
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_theme_font_size_override("font_size", 22)
		text.text = "生命＞50%\n每损失10%最大生命，额外恢复0.05魔力/秒。\n\n生命≤50%\n每损失10%最大魔力，额外恢复0.3%最大生命/秒。\n\n按比例连续计算，切换时保留小数进度。\n\n狩猎消耗最大生命，生命不足时无法释放，不会使自己倒地。"
		card.content.add_child(text)
		return
	if selected_character_id == &"vanilla":
		var card := _prepare_card("被动 / 神权回收", "DivineReclamation", 16)
		parent.add_child(card.panel)
		var text := Label.new()
		text.custom_minimum_size.x = 430
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_theme_font_size_override("font_size", 22)
		text.text = "采集、击杀与上菜恢复神力。\n队友上菜按50%计入。\n"
		for i in range(VanillaDefs.THRESHOLDS.size()):
			text.text += "\n%d：%s" % [VanillaDefs.THRESHOLDS[i], VanillaDefs.STAGES[i]]
		text.text += "\n\n1500后，每100神力随机成长。\n仅营业与BOSS缓冲期累计。"
		card.content.add_child(text)
		return
	var card := _prepare_card("", "LuckyDicePassive", 16)
	card.content.add_theme_constant_override("separation", 6)
	parent.add_child(card.panel)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 10)
	card.content.add_child(heading)
	var die := preload("res://Scripts/UI/DiceFace.gd").new()
	die.face = 6
	die.custom_minimum_size = Vector2(42, 42)
	heading.add_child(die)
	var title := Label.new()
	title.text = "被动 / " + DiceDefs.TITLE
	title.add_theme_font_size_override("font_size", 26)
	title.modulate = Color("f4d796")
	heading.add_child(title)
	var trigger := Label.new()
	trigger.text = "每次成功上菜，掷一次骰子。"
	trigger.add_theme_font_size_override("font_size", 20)
	card.content.add_child(trigger)
	for face in range(1, 7):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.content.add_child(row)
		var icon := preload("res://Scripts/UI/DiceFace.gd").new()
		icon.face = face
		icon.custom_minimum_size = Vector2(28, 28)
		row.add_child(icon)
		var text := Label.new()
		text.name = "DiceEffect%d" % face
		text.text = DiceDefs.DESCRIPTIONS[face - 1]
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_theme_font_size_override("font_size", 20)
		if face == 6: text.modulate = Color("f4d796")
		row.add_child(text)

func _prepare_card(title_text: String, node_name: String, padding: int) -> Dictionary:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.add_theme_stylebox_override("panel", _create_panel_style(Color(), Color(), 2, 12))
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_"+side, padding)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	if not title_text.is_empty():
		var label := Label.new()
		label.text = title_text
		label.add_theme_font_size_override("font_size", 27)
		label.modulate = Color("f4d796")
		column.add_child(label)
	return {"panel":panel,"content":column}

func _build_starting_abilities(column: VBoxContainer) -> void:
	var small := SmallSkillDefs.get_definition(SmallSkillDefs.BASE)
	var big := BigSkillDefs.get_definition(BigSkillDefs.BASE)
	if selected_character_id == &"nefertiti":
		_build_starting_ability_card(column, {"action": &"skill_small", "title": "小技能 · 狩猎", "detail": "消耗8%最大生命，冲刺3格，对沿途敌人造成300%攻击伤害。冲刺时短暂免疫伤害与控制，墙壁和设施会阻挡。", "cost": -1, "meta": "冷却6秒 · 生命不足时不可释放"})
		_build_starting_ability_card(column, {"action": &"skill_big", "title": "大招 · 斩", "detail": "0.45秒后对自身周围2.5格的敌人造成1000%攻击伤害。准备期间可以走位，不能同时冲刺或攻击。", "cost": -1, "meta": "满400能量释放"})
		_build_skill_upgrade_note(column)
		return
	if selected_character_id == &"vanilla":
		_build_vanilla_small_skill_briefings(column)
		big = VanillaDefs.big_definition()
		_build_starting_ability_card(column, {
			"action": &"skill_big", "title": "大招 · 宴会时间",
			"detail": "16秒内全队上菜金币与经验 +25%；本人每次上菜额外获得8神力，队友上菜获得4神力。持续期间不能积攒下一次能量。",
			"cost": -1, "meta": "满400能量释放"
		})
		_build_skill_upgrade_note(column)
		return
	var abilities: Array[Dictionary] = [
		{"action": &"skill_small", "title": "小技能 · %s" % small.name, "detail": "移速 +%d%%，持续 %s 秒。" % [roundi((float(starting_profile.small_skill_speed_multiplier)-1)*100), str(starting_profile.small_skill_speed_duration)], "cost":int(starting_profile.small_skill_magic_cost), "meta":"冷却 %s 秒" % str(starting_profile.small_skill_cooldown)},
		{"action": &"skill_big", "title": "大招 · %s" % big.name, "detail": "读条型工作速度 +%d%%，持续 %s 秒。" % [roundi((float(big.work_multiplier)-1)*100), str(starting_profile.big_skill_buff_duration)], "cost":-1, "meta":"满能量释放"}
	]
	for ability: Dictionary in abilities:
		_build_starting_ability_card(column, ability)
	_build_skill_upgrade_note(column)

func _build_vanilla_small_skill_briefings(column: VBoxContainer) -> void:
	var card := _prepare_card("小技能 · 神力乍现", "skill_smallCard", 14)
	column.add_child(card.panel)
	var intro := Label.new()
	intro.text = "基础消耗2魔力，档位6后降为1 · 冷却6秒。五种效果每轮各出现一次；成功释放后轮换，失败不消耗、不换招。"
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override("font_size", 18)
	card.content.add_child(intro)
	var grid := GridContainer.new()
	grid.name = "VanillaSmallSkillBriefings"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	card.content.add_child(grid)
	var briefings: Array[String] = [
		"按住瞄准，WASD移动落点，松开发射；400%攻击、半径1.5格。",
		"随机指定一种菜单类别；本人下次匹配上菜时金币与经验+20%。",
		"面向已接单的普通客人，换一道菜单菜品并恢复30%最大耐心。",
		"获得一份当前菜单食材；制作并上菜后金币与经验+20%。",
		"10秒内下一次读条立即完成；基础费用10金币，每节省1秒加5金币。"
	]
	for index in range(VanillaDefs.CARDS.size()):
		var item := PanelContainer.new()
		item.name = "VanillaSkillBriefing%d" % (index + 1)
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.add_theme_stylebox_override("panel", _create_panel_style(Color(0.12, 0.16, 0.17, 0.6), Color("8c7554"), 1, 8))
		grid.add_child(item)
		var padding := MarginContainer.new()
		for side: String in ["left", "right"]: padding.add_theme_constant_override("margin_" + side, 8)
		for side: String in ["top", "bottom"]: padding.add_theme_constant_override("margin_" + side, 6)
		item.add_child(padding)
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", 3)
		padding.add_child(words)
		var name_label := Label.new()
		name_label.text = "%d · %s" % [index + 1, VanillaDefs.CARDS[index]]
		name_label.add_theme_font_size_override("font_size", 18)
		name_label.modulate = Color("f4d796")
		words.add_child(name_label)
		var detail := Label.new()
		detail.text = briefings[index]
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.add_theme_font_size_override("font_size", 16)
		words.add_child(detail)
	var aim_note := Label.new()
	aim_note.text = "雷击按住U瞄准，松开U释放；WASD移动落点。强化于女神像选择。"
	aim_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	aim_note.add_theme_font_size_override("font_size", 17)
	aim_note.modulate = Color("b8c5bd")
	card.content.add_child(aim_note)

func _build_starting_ability_card(column: VBoxContainer, ability: Dictionary) -> void:
	var card := _prepare_card("", String(ability.action) + "Card", 16)
	column.add_child(card.panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.content.add_child(row)
	var icon := TextureRect.new()
	icon.texture = ABILITY_ICONS[ability.action]
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(56, 56)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 4)
	row.add_child(words)
	var title := Label.new()
	title.text = String(ability.title)
	title.add_theme_font_size_override("font_size", 24)
	title.modulate = Color("f4d796")
	words.add_child(title)
	var detail := Label.new()
	detail.name = "AbilityDescription"
	detail.text = String(ability.detail)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_font_size_override("font_size", 20)
	words.add_child(detail)
	var metrics := HBoxContainer.new()
	metrics.add_theme_constant_override("separation", 7)
	words.add_child(metrics)
	var key := Label.new()
	key.text = Keys.label(StringName(ability.action))
	key.add_theme_font_size_override("font_size", 20)
	key.modulate = Color("9bd5ed")
	metrics.add_child(key)
	ability_key_labels[StringName(ability.action)] = key
	if int(ability.cost) >= 0:
		var mana := TextureRect.new()
		mana.texture = preload("res://ArtResource/UI/mana_cost.svg")
		mana.custom_minimum_size = Vector2(22, 22)
		mana.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mana.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		metrics.add_child(mana)
		var amount := Label.new()
		amount.text = str(ability.cost)
		amount.add_theme_font_size_override("font_size", 20)
		metrics.add_child(amount)
	var meta := Label.new()
	meta.text = " · " + String(ability.meta)
	meta.add_theme_font_size_override("font_size", 19)
	meta.modulate = Color("b8c5bd")
	metrics.add_child(meta)

func _build_skill_upgrade_note(column: VBoxContainer) -> void:
	var upgrade_note := Label.new()
	upgrade_note.text = "第 2 天后升级小技能，第 4 天后升级大招；前往女神像选择。"
	upgrade_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	upgrade_note.add_theme_font_size_override("font_size", 20)
	upgrade_note.modulate = Color("b8c5bd")
	column.add_child(upgrade_note)

func _read_starting_profile() -> Dictionary:
	# Read the same exported defaults used by the gameplay scene without starting a run.
	# Keeping this local avoids relying on SceneState's serialized NodePath format.
	var player_script: Script = preload("res://Scripts/Player/RealtimePlayer.gd")
	var flow_script: Script = preload("res://Scripts/Core/LevelFlowController.gd")
	var player_defaults: Node = player_script.new()
	var flow_defaults: Node = flow_script.new()
	var profile: Dictionary = {}
	for field: String in ["max_health", "move_speed", "attack_damage", "dash_cooldown", "dash_magic_cost", "small_skill_magic_cost", "small_skill_cooldown", "small_skill_speed_multiplier", "small_skill_speed_duration", "big_skill_buff_duration"]:
		profile[field] = player_defaults.get(field)
	profile["magic_max"] = flow_defaults.get("magic_max")
	player_defaults.free()
	flow_defaults.free()
	# Apply serialized scene overrides as well as script defaults.
	var state: SceneState = (load(MAIN_SCENE_PATH) as PackedScene).get_state()
	for index in range(state.get_node_count()):
		if state.get_node_name(index) not in [&"Player", &"LevelFlowController"]:
			continue
		for property_index in range(state.get_node_property_count(index)):
			var field := String(state.get_node_property_name(index, property_index))
			if profile.has(field):
				profile[field] = state.get_node_property_value(index, property_index)
	return profile

func _build_codex() -> void:
	codex_controller = CodexController.new()
	add_child(codex_controller)

func _create_menu_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(340.0, 62.0)
	button.add_theme_font_size_override("font_size", 28)
	_apply_menu_button_style(button, false)
	return button

func _create_footer_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(210.0, 54.0)
	button.add_theme_font_size_override("font_size", 22)
	_apply_footer_button_style(button, false)
	return button

func _create_avatar_button() -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(184.0, 184.0)
	button.text = ""
	button.icon = PLAYER_AVATAR
	button.expand_icon = true
	_apply_avatar_button_style(button, false)
	return button

func _create_locked_character_slot(name_text: String) -> Panel:
	var panel := Panel.new()
	panel.custom_minimum_size = Vector2(184.0, 86.0)
	panel.add_theme_stylebox_override("panel", _create_panel_style(Color(0.08, 0.09, 0.1, 0.72), Color(0.42, 0.45, 0.46, 0.52), 2, 12))

	var label := Label.new()
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.text = "%s\n暂未开放" % name_text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 18)
	label.modulate = Color(0.78, 0.8, 0.78, 0.64)
	panel.add_child(label)
	return panel

func _on_small_skill_test_selected(index: int) -> void:
	var options: Array[Dictionary] = SmallSkillDefs.get_options()
	var selected: Dictionary = options[clampi(index, 0, options.size() - 1)]
	selected_small_skill_id = StringName(selected.id)
	if small_skill_selector != null:
		small_skill_selector.select(index)
	if small_skill_detail != null:
		small_skill_detail.text = SmallSkillDefs.get_description(selected_small_skill_id)
	_refresh_selection_state()

func _on_big_skill_test_selected(index: int) -> void:
	var options: Array[Dictionary] = BigSkillDefs.get_options()
	var safe_index := clampi(index, 0, options.size() - 1)
	var selected: Dictionary = options[safe_index]
	selected_big_skill_id = StringName(selected.id)
	if big_skill_selector != null:
		big_skill_selector.select(safe_index)
	if big_skill_detail != null:
		big_skill_detail.text = "%s\n%s\n%s" % [String(selected.name), String(selected.detail), String(selected.note)]
	_refresh_selection_state()

func _create_full_skill_card(data: Dictionary) -> Button:
	var button := Button.new()
	button.toggle_mode = false
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.text = ""
	button.custom_minimum_size = Vector2(0.0, 178.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_contents = true
	button.add_theme_stylebox_override("normal", _create_card_style(Color(0.13, 0.15, 0.18, 0.9), Color(0.42, 0.45, 0.5, 0.8), 2, 12))
	button.add_theme_stylebox_override("hover", _create_card_style(Color(0.18, 0.2, 0.22, 0.95), Color(1.0, 0.82, 0.36, 0.95), 2, 12))
	button.add_theme_stylebox_override("pressed", _create_card_style(Color(0.24, 0.2, 0.12, 1.0), Color(1.0, 0.9, 0.5, 1.0), 2, 12))
	button.add_theme_stylebox_override("focus", _create_card_style(Color(0.18, 0.2, 0.22, 0.95), Color(1.0, 0.9, 0.5, 1.0), 2, 12))

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 12)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)
	var name_label := Label.new()
	name_label.text = String(data.get("name", ""))
	name_label.add_theme_font_size_override("font_size", 27)
	name_label.modulate = Color(1.0, 0.9, 0.58, 1.0)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(name_label)
	var summary_label := Label.new()
	summary_label.text = String(data.get("summary", ""))
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_label.add_theme_font_size_override("font_size", 20)
	summary_label.modulate = Color(0.84, 0.94, 0.94, 0.96)
	summary_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(summary_label)
	var detail_label := Label.new()
	detail_label.text = String(data.get("detail", ""))
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_label.add_theme_font_size_override("font_size", 20)
	detail_label.modulate = Color(0.9, 0.93, 0.9, 0.94)
	detail_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(detail_label)
	return button

func _create_card_style(bg: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.2)
	style.shadow_size = 4
	preload("res://Scripts/UI/AtelierStyle.gd").finish(style, border.r > 0.9 and border.g > 0.65)
	return style

func _create_panel_style(bg: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.26)
	style.shadow_size = 8
	preload("res://Scripts/UI/AtelierStyle.gd").finish(style)
	return style

func _show_title() -> void:
	current_mode = ScreenMode.TITLE
	title_root.visible = true
	prepare_root.visible = false
	_refresh_title_menu_highlight()

func _show_prepare() -> void:
	current_mode = ScreenMode.PREPARE
	title_root.visible = false
	prepare_root.visible = true
	prepare_focus_section = PrepareFocusSection.CHARACTER
	prepare_focus_index = 0
	is_character_confirmed = false
	_refresh_character_details()
	_refresh_selection_state()
	_refresh_prepare_focus_highlight()

func _select_character(character_id: StringName, confirm_character: bool = false) -> void:
	selected_character_id = character_id
	if confirm_character:
		is_character_confirmed = true
		_set_prepare_focus(PrepareFocusSection.ACTION, 1)
	_refresh_character_details()
	_refresh_selection_state()
	_refresh_prepare_focus_highlight()

func _refresh_character_details() -> void:
	var character_data: Dictionary = CHARACTER_OPTIONS.get(selected_character_id, CHARACTER_OPTIONS[&"chi_baobao"])
	if character_name_label != null:
		character_name_label.text = String(character_data.get("name", ""))
	if character_intro_label != null:
		character_intro_label.text = String(character_data.get("intro", ""))
	if character_role_label != null:
		character_role_label.text = String(character_data.get("role", ""))
	if passive_column != null and abilities_column != null:
		for child: Node in passive_column.get_children(): child.free()
		for child: Node in abilities_column.get_children(): child.free()
		_build_passive_card(passive_column)
		_build_starting_abilities(abilities_column)

func _refresh_selection_state() -> void:
	if selected_summary_label != null:
		selected_summary_label.text = Keys.text("Space 确认角色 · K 返回") if not is_character_confirmed else Keys.text("Space 确认 · K 返回")
	_refresh_prepare_focus_highlight()

func _get_character_name(character_id: StringName) -> String:
	var character_data: Dictionary = CHARACTER_OPTIONS.get(character_id, CHARACTER_OPTIONS[&"chi_baobao"])
	return String(character_data.get("name", ""))

func _get_skill_name(skill_id: StringName, options: Array) -> String:
	for skill_data in options:
		if StringName(skill_data.get("id", &"")) == skill_id:
			return String(skill_data.get("name", ""))
	return ""

func _start_run() -> void:
	get_tree().set_meta("run_setup", {
		"character_id": selected_character_id,
		# Skill variants are earned at the goddess statue after day 2/day 4.
		# Runs begin with the base skills; variants unlock during progression.
		"small_skill_variant": NefertitiDefs.SMALL if selected_character_id == &"nefertiti" else (VanillaDefs.SMALL if selected_character_id == &"vanilla" else &"rush_order"),
		"big_skill_variant": NefertitiDefs.BIG if selected_character_id == &"nefertiti" else (VanillaDefs.BIG if selected_character_id == &"vanilla" else &"steady_pot"),
		"start_ultimate_full": false,
	})
	get_tree().change_scene_to_file(MAIN_SCENE_PATH)

func _start_tutorial() -> void:
	get_tree().set_meta("run_setup", {"tutorial": true, "tutorial_step": 0, "small_skill_variant": &"rush_order", "big_skill_variant": &"steady_pot"})
	get_tree().change_scene_to_file(MAIN_SCENE_PATH)

func _quit_game() -> void:
	get_tree().quit()

func _move_title_menu_selection(direction: int) -> void:
	if title_menu_buttons.is_empty():
		return
	selected_title_menu_index = wrapi(selected_title_menu_index + direction, 0, title_menu_buttons.size())
	_refresh_title_menu_highlight()

func _set_title_menu_selection(index: int) -> void:
	if index < 0 or index >= title_menu_buttons.size():
		return
	selected_title_menu_index = index
	_refresh_title_menu_highlight()

func _activate_selected_title_menu_item() -> void:
	if selected_title_menu_index == 5:
		_quit_game()
	elif selected_title_menu_index == 4:
		_open_settings()
	elif selected_title_menu_index == 3:
		_open_manual()
	elif selected_title_menu_index == 2:
		_start_tutorial()
	elif selected_title_menu_index == 1:
		_open_codex()
	else:
		_show_prepare()

func _open_manual() -> void:
	if help_settings_panel != null:
		help_settings_panel.open_manual()

func _open_settings() -> void:
	if help_settings_panel != null:
		help_settings_panel.open_settings()

func _open_codex() -> void:
	if codex_controller != null:
		codex_controller.open_codex()

func _refresh_title_menu_highlight() -> void:
	for i in range(title_menu_buttons.size()):
		var button := title_menu_buttons[i]
		if button != null:
			_apply_menu_button_style(button, i == selected_title_menu_index)

func _set_prepare_focus(section: PrepareFocusSection, index: int) -> void:
	if not is_character_confirmed and section != PrepareFocusSection.CHARACTER:
		return
	prepare_focus_section = section
	prepare_focus_index = _clamp_prepare_focus_index(section, index)
	_refresh_prepare_focus_highlight()

func _move_prepare_focus_horizontal(direction: int) -> void:
	var item_count := _get_prepare_focus_item_count(prepare_focus_section)
	if item_count <= 1:
		return
	prepare_focus_index = wrapi(prepare_focus_index + direction, 0, item_count)
	_refresh_prepare_focus_highlight()

func _move_prepare_focus_vertical(direction: int) -> void:
	if not is_character_confirmed:
		return
	var sections: Array[PrepareFocusSection] = [
		PrepareFocusSection.CHARACTER,
		PrepareFocusSection.ACTION
	]
	var current_section_index := sections.find(prepare_focus_section)
	if current_section_index < 0:
		current_section_index = 0
	var next_section: PrepareFocusSection = sections[wrapi(current_section_index + direction, 0, sections.size())]
	prepare_focus_section = next_section
	prepare_focus_index = _clamp_prepare_focus_index(next_section, prepare_focus_index)
	_refresh_prepare_focus_highlight()

func _activate_prepare_focus() -> void:
	match prepare_focus_section:
		PrepareFocusSection.CHARACTER:
			_select_character([&"chi_baobao", &"vanilla", &"nefertiti"][prepare_focus_index], true)
			_set_prepare_focus(PrepareFocusSection.ACTION, 1)
		PrepareFocusSection.ACTION:
			if prepare_focus_index == 0:
				_show_title()
			else:
				_start_run()

func _refresh_prepare_focus_highlight() -> void:
	_apply_avatar_button_style(
		character_avatar_button,
		prepare_focus_section == PrepareFocusSection.CHARACTER and prepare_focus_index == 0,
		is_character_confirmed and selected_character_id == &"chi_baobao"
	)
	_apply_avatar_button_style(vanilla_avatar_button, prepare_focus_section == PrepareFocusSection.CHARACTER and prepare_focus_index == 1, is_character_confirmed and selected_character_id == &"vanilla")
	_apply_avatar_button_style(nefertiti_avatar_button, prepare_focus_section == PrepareFocusSection.CHARACTER and prepare_focus_index == 2, is_character_confirmed and selected_character_id == &"nefertiti")
	for i in range(prepare_action_buttons.size()):
		var button := prepare_action_buttons[i]
		if button != null:
			_apply_footer_button_style(button, prepare_focus_section == PrepareFocusSection.ACTION and i == prepare_focus_index)
			button.disabled = not is_character_confirmed

func _get_prepare_focus_item_count(section: PrepareFocusSection) -> int:
	match section:
		PrepareFocusSection.CHARACTER:
			return 3
		PrepareFocusSection.ACTION:
			return prepare_action_buttons.size()
	return 1

func _clamp_prepare_focus_index(section: PrepareFocusSection, index: int) -> int:
	return clampi(index, 0, max(_get_prepare_focus_item_count(section) - 1, 0))

func _apply_menu_button_style(button: Button, is_selected: bool) -> void:
	var normal_bg := Color(0.3, 0.2, 0.1, 0.98) if is_selected else Color(0.15, 0.16, 0.16, 0.92)
	var normal_border := Color(1.0, 0.86, 0.36, 1.0) if is_selected else Color(0.5, 0.5, 0.48, 0.78)
	button.add_theme_stylebox_override("normal", _create_card_style(normal_bg, normal_border, 4 if is_selected else 2, 14))
	button.add_theme_stylebox_override("hover", _create_card_style(Color(0.34, 0.24, 0.12, 1.0), Color(1.0, 0.92, 0.5, 1.0), 4, 14))
	button.add_theme_stylebox_override("pressed", _create_card_style(Color(0.42, 0.28, 0.1, 1.0), Color(1.0, 0.74, 0.28, 1.0), 4, 14))
	button.modulate = Color(1.0, 1.0, 1.0, 1.0) if is_selected else Color(0.86, 0.88, 0.86, 0.92)

func _apply_footer_button_style(button: Button, is_selected: bool) -> void:
	var normal_bg := Color(0.58, 0.46, 0.18, 1.0) if is_selected else Color(0.13, 0.15, 0.18, 0.9)
	var normal_border := Color(1.0, 0.98, 0.78, 1.0) if is_selected else Color(0.42, 0.45, 0.5, 0.8)
	var border_width := 7 if is_selected else 2
	button.add_theme_stylebox_override("normal", _create_card_style(normal_bg, normal_border, border_width, 12))
	button.add_theme_stylebox_override("hover", _create_card_style(Color(0.62, 0.5, 0.2, 1.0), Color(1.0, 0.98, 0.78, 1.0), 7, 12))
	button.add_theme_stylebox_override("pressed", _create_card_style(normal_bg, normal_border, border_width, 12))
	button.add_theme_stylebox_override("disabled", _create_card_style(Color(0.1, 0.11, 0.12, 0.72), Color(0.32, 0.34, 0.36, 0.58), 2, 12))

func _apply_avatar_button_style(button: Button, is_focused: bool, is_selected: bool = false) -> void:
	if button == null:
		return
	var bg := Color(0.54, 0.44, 0.18, 1.0) if is_focused else (Color(0.2, 0.18, 0.13, 0.95) if is_selected else Color(0.14, 0.15, 0.15, 0.9))
	var border := Color(1.0, 0.98, 0.78, 1.0) if is_focused else (Color(0.84, 0.66, 0.24, 0.9) if is_selected else Color(0.52, 0.48, 0.42, 0.72))
	var border_width := 7 if is_focused else (3 if is_selected else 2)
	button.add_theme_stylebox_override("normal", _create_panel_style(bg, border, border_width, 16))
	button.add_theme_stylebox_override("hover", _create_panel_style(Color(0.6, 0.48, 0.2, 1.0), Color(1.0, 0.98, 0.78, 1.0), 7, 16))
	button.add_theme_stylebox_override("pressed", _create_panel_style(Color(0.66, 0.46, 0.16, 1.0), Color(1.0, 0.86, 0.36, 1.0), 7, 16))
