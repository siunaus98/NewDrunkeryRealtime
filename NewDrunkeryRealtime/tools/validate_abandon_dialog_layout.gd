extends SceneTree

var failures: Array[String] = []
func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func settle() -> void:
	for frame in range(5): await process_frame

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	set_meta("run_setup", {"tutorial": true})
	var main: Node = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await settle()
	main._show_pause_menu()
	main.pause_menu.buttons.back().pressed.emit()
	await settle()
	var dialog: Node = main.abandon_confirmation
	var label: Label = dialog.get_label()
	check(dialog.visible and paused, "Opening confirmation retains paused run")
	check(not main.pause_menu.visible, "Confirmation hides underlying pause controls")
	check(label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and label.vertical_alignment == VERTICAL_ALIGNMENT_CENTER, "Question centers its text in both directions")
	check(absf(label.get_global_rect().get_center().x - dialog.panel.get_global_rect().get_center().x) < 3, "Question's label is centered in the dialog")
	check(label.size.y >= 70, "Question has breathing room above the buttons")
	var yes: Rect2 = dialog.get_ok_button().get_rect()
	var no: Rect2 = dialog.get_cancel_button().get_rect()
	check(yes.size.y >= 48 and no.size.y >= 48, "Confirmation buttons retain comfortable hit areas")
	check(absf(yes.get_center().x - no.get_center().x) >= 156, "Confirmation buttons are separated")
	if DisplayServer.get_name() != "headless":
		RenderingServer.force_draw(false)
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../_artifact_work/tutorial_layout_revision"))
		root.get_texture().get_image().save_png("res://../_artifact_work/tutorial_layout_revision/abandon.png")
	dialog.hide()
	dialog.canceled.emit()
	check(not main.pause_menu.input_blocked and main.pause_menu.visible and current_scene == main, "Cancel returns control to the same paused run")
	main.pause_menu.buttons.back().pressed.emit()
	var confirm := InputEventKey.new()
	confirm.keycode = KEY_J
	confirm.pressed = true
	dialog._input(confirm)
	check(dialog.visible and current_scene == main, "Opening input cannot immediately confirm abandonment")
	await settle()
	root.push_input(confirm)
	await settle()
	check(not dialog.visible and current_scene == main and not main.pause_menu.input_blocked, "J defaults to continuing the paused run")
	main._hide_pause_menu()
	check(not paused, "Cancel then resume unpauses normally")
	print("ABANDON DIALOG LAYOUT: ", failures.size(), " failures")
	main.free()
	quit(0 if failures.is_empty() else 1)
