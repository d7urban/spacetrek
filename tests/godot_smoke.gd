extends SceneTree

var main_scene: Node
var checked := false


func _initialize() -> void:
	var packed_scene := load("res://scenes/main.tscn")
	if packed_scene == null:
		fail("Could not load main scene.")
		return

	main_scene = packed_scene.instantiate()
	root.add_child(main_scene)


func _process(_delta: float) -> bool:
	if checked:
		return true
	checked = true

	if main_scene.stars.size() < 1000:
		fail("Expected real 25 pc star data to be loaded.")
		return true
	if main_scene.visited_stars.is_empty():
		fail("Expected starbases to seed visited tactical locations.")
		return true
	if main_scene.map_color_for_star(0).is_equal_approx(Color(0.055, 0.065, 0.08)):
		fail("Expected catalog stars to be visible without fog-of-war.")
		return true
	if main_scene.active_enemy_count() <= 0:
		fail("Expected mission hostiles to be spawned.")
		return true
	var ui_root := main_scene.find_child("UiRoot", true, false)
	if ui_root == null or ui_root.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		fail("Expected transparent UI root to ignore mouse input.")
		return true

	var starting_turn: int = main_scene.turn_number
	main_scene._on_scan_pressed()
	if main_scene.turn_number != starting_turn + 1:
		fail("Scan command did not advance the turn.")
		return true

	print("Godot smoke test passed: %d stars loaded." % main_scene.stars.size())
	quit(0)
	return true


func fail(message: String) -> void:
	push_error(message)
	quit(1)
