extends RefCounted

const LevelContext = preload("res://Scripts/Core/LevelContext.gd")
const Keys = preload("res://Scripts/Input/GameKeys.gd")

enum Action { NONE, CONSUME, CANCEL, CONFIRM, PRESELECT, LEFT, RIGHT, UP, DOWN, PREVIOUS_CATEGORY, NEXT_CATEGORY, SCROLL_UP, SCROLL_DOWN, TOGGLE_MENU, REFRESH, TOGGLE_DETAILS }

## Translates input only. Flow state, selection and transition guards stay with the host.
static func decode(event: InputEvent, state: int, forge_pending: bool = false, menu_read_only: bool = false) -> Action:
	if event.is_echo() or _is_modifier_only_key_event(event):
		return Action.NONE
	match state:
		LevelContext.LevelState.NIGHT_EVENT:
			if _is_cancel_pressed(event):
				return Action.CANCEL
			if Keys.pressed(event, &"move_up") or Keys.pressed(event, &"ui_up"):
				return Action.UP
			if Keys.pressed(event, &"move_down") or Keys.pressed(event, &"ui_down"):
				return Action.DOWN
			if Keys.pressed(event, &"ui_confirm") or Keys.pressed(event, &"pickup_drop"):
				return Action.CONFIRM
			return Action.CONSUME
		LevelContext.LevelState.NIGHT_SHOP:
			if _is_cancel_pressed(event):
				return Action.CANCEL
			if forge_pending:
				if Keys.pressed(event, &"ui_navigate_left"):
					return Action.LEFT
				if Keys.pressed(event, &"ui_navigate_right"):
					return Action.RIGHT
				if Keys.pressed(event, &"ui_confirm"):
					return Action.CONFIRM
				return Action.CONSUME
			if Keys.pressed(event, &"order_previous"):
				return Action.PREVIOUS_CATEGORY
			if Keys.pressed(event, &"order_next"):
				return Action.NEXT_CATEGORY
			if Keys.pressed(event, &"ui_navigate_left"):
				return Action.LEFT
			if Keys.pressed(event, &"ui_navigate_right"):
				return Action.RIGHT
			if Keys.pressed(event, &"ui_up") or Keys.pressed(event, &"move_up"):
				return Action.UP
			if Keys.pressed(event, &"ui_down") or Keys.pressed(event, &"move_down"):
				return Action.DOWN
			if Keys.pressed(event, &"ui_confirm"):
				return Action.CONFIRM
			if event is InputEventMouseButton and event.pressed:
				if event.button_index == MOUSE_BUTTON_WHEEL_UP:
					return Action.SCROLL_UP
				if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
					return Action.SCROLL_DOWN
		LevelContext.LevelState.NIGHT_PLANNING, LevelContext.LevelState.ORDER_GROUP_SELECT, LevelContext.LevelState.BLESSING_SELECT, LevelContext.LevelState.GLOBAL_MODIFIER_SELECT:
			if state == LevelContext.LevelState.BLESSING_SELECT and Keys.pressed(event, &"toggle_orders"):
				return Action.TOGGLE_DETAILS
			if _is_cancel_pressed(event) or (state == LevelContext.LevelState.ORDER_GROUP_SELECT and Keys.pressed(event, &"interact")):
				return Action.CANCEL
			if Keys.pressed(event, &"primary_attack"):
				if state == LevelContext.LevelState.ORDER_GROUP_SELECT:
					return Action.TOGGLE_MENU
				if state == LevelContext.LevelState.BLESSING_SELECT:
					return Action.REFRESH
			if Keys.pressed(event, &"ui_navigate_left"):
				return Action.LEFT
			if Keys.pressed(event, &"ui_navigate_right"):
				return Action.RIGHT
			if Keys.pressed(event, &"ui_confirm") or Keys.pressed(event, &"pickup_drop"):
				return Action.CONFIRM
		LevelContext.LevelState.MENU_DISH_SELECT:
			if Keys.pressed(event, &"order_previous"): return Action.PREVIOUS_CATEGORY
			if Keys.pressed(event, &"order_next"): return Action.NEXT_CATEGORY
			if Keys.pressed(event, &"primary_attack"):
				return Action.TOGGLE_MENU if menu_read_only else Action.CONSUME
			if _is_cancel_pressed(event) or Keys.pressed(event, &"interact"):
				return Action.CANCEL
			if Keys.pressed(event, &"ui_navigate_left") or Keys.pressed(event, &"move_left"):
				return Action.LEFT
			if Keys.pressed(event, &"ui_navigate_right") or Keys.pressed(event, &"move_right"):
				return Action.RIGHT
			if Keys.pressed(event, &"ui_up") or Keys.pressed(event, &"move_up"):
				return Action.UP
			if Keys.pressed(event, &"ui_down") or Keys.pressed(event, &"move_down"):
				return Action.DOWN
			if Keys.pressed(event, &"ui_confirm"):
				return Action.CONFIRM
		LevelContext.LevelState.LEVEL_SUCCESS, LevelContext.LevelState.LEVEL_FAILED, LevelContext.LevelState.RECIPE_REWARDS:
			if Keys.pressed(event, &"ui_confirm"):
				return Action.CONFIRM
	return Action.NONE

static func should_suppress_player_interaction(event: InputEvent, state: int) -> bool:
	return not event.is_echo() and not _is_modifier_only_key_event(event) and Keys.pressed(event, &"interact") and state in [
		LevelContext.LevelState.NIGHT_SHOP,
		LevelContext.LevelState.NIGHT_PLANNING,
		LevelContext.LevelState.ORDER_GROUP_SELECT,
		LevelContext.LevelState.MENU_DISH_SELECT,
		LevelContext.LevelState.BLESSING_SELECT,
		LevelContext.LevelState.GLOBAL_MODIFIER_SELECT,
		LevelContext.LevelState.NIGHT_EVENT
	]

static func should_toggle_orders(event: InputEvent) -> bool:
	return event != null and not event.is_echo() and Keys.pressed(event, &"toggle_orders")

static func is_toggle_orders_key_down() -> bool:
	return Input.is_action_pressed("toggle_orders")

static func _is_cancel_pressed(event: InputEvent) -> bool:
	return Keys.cancel(event)

static func _is_modifier_only_key_event(event: InputEvent) -> bool:
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed:
		return false
	return key_event.keycode in [KEY_ALT, KEY_CTRL, KEY_META] or key_event.physical_keycode in [KEY_ALT, KEY_CTRL, KEY_META]
