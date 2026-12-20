extends SceneTree

## Verify the checked-in resource set, including catalogs loaded by formatted paths.
const Items = preload("res://Scripts/Kitchen/ItemDefinitions.gd")
const Catalog = preload("res://Scripts/Facilities/FacilityCatalog.gd")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func inspect_directory(directory: String) -> void:
	for file: String in DirAccess.get_files_at(directory):
		if file.get_extension() in ["svg", "png", "wav", "tscn", "gdshader"]:
			var resource_path := directory.path_join(file)
			check(ResourceLoader.load(resource_path) != null, "Resource loads: " + resource_path)
	for child: String in DirAccess.get_directories_at(directory):
		inspect_directory(directory.path_join(child))

func run() -> void:
	for directory: String in ["res://ArtResource", "res://Audio", "res://Scenes"]:
		inspect_directory(directory)
	for id: StringName in Items.INGREDIENT_IDS + Items.get_all_dish_ids() + [Items.PLATE_ID, Items.DIRTY_PLATE_ID, Items.SEASONING_BOX_ID, Items.TRASH_ID, &"ice_water", &"magic_net", &"bear_trap"]:
		check(Items.get_item_texture(id) != null, "Item catalog texture exists: " + String(id))
	for entry: Dictionary in Catalog.ENTRIES:
		var facility: Node = Catalog.create(entry.id)
		check(facility != null, "Dynamic facility script exists: " + String(entry.id))
		if facility != null: facility.free()
	var audio: Node = root.get_node("AudioManager")
	check(audio.music_streams.size() == audio.MUSIC_IDS.size(), "All dynamic music streams load")
	check(audio.sfx_streams.size() == audio.SFX_IDS.size(), "All dynamic effects load")
	print("RESOURCE AUDIT: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
