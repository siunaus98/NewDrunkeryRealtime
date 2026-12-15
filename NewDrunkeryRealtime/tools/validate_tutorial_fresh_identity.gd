extends SceneTree

var failures: Array[String] = []
var checks := 0
var main: Node
var tutorial: Node

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures.append(text)
		push_error(text)

func run() -> void:
	set_meta("run_setup", {"tutorial": true, "tutorial_step": 0})
	main = load("res://Scenes/Main/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for frame in range(8): await process_frame
	paused = false
	tutorial = main.get_node("TutorialController")
	var flow: Node = main.get_node("LevelFlowController")
	check(flow.progression_state.level == 1 and flow.magic_max == 10 and flow.get_owned_blessing_ids().is_empty(), "Fresh identity has baseline progression")
	for step in range(tutorial.TITLES.size()):
		tutorial.step = step
		tutorial._reset_practice()
		for frame in range(2): await process_frame
		var text := String(tutorial.lesson_body.text)
		check(text.length() < 190, "Lesson %d keeps one concise instruction" % (step + 1))
		match step:
			0: check(not text.contains("魔力") and not text.contains("BOSS") and not text.contains("商店"), "Cooking starts without unexplained systems")
			1: check(text.contains("时钟") or text.contains("营业"), "Guest lesson introduces the clock before later pressure")
			4: check(text.contains("甜品") and not text.contains("祝福"), "Dessert lesson does not rely on later night systems")
			tutorial.COMBAT: check(text.contains("魔力") and text.contains("15秒") and text.contains("10%"), "Combat introduces mana before skill lesson and explains revival")
			tutorial.SKILLS: check(text.contains("魔力") or text.contains("技能"), "Skill lesson follows the mana explanation")
			tutorial.NIGHT: check(text.contains("夜间") or text.contains("营业结束"), "Night lesson introduces its own phase")
			tutorial.BOSS: check(text.contains("BOSS") or text.contains("幻影"), "Final lesson introduces the boss finale")
	tutorial._leave()
	print("FRESH TUTORIAL IDENTITY: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
