extends Node3D

const STAR_FILE := "res://data/stars_25pc.json"
const PARSEC_TO_WORLD := 2.0
const STAR_RENDER_SCALE := 1.8
const INITIAL_SCAN_PC := 6.0
const SCAN_RADIUS_PC := 5.0
const CHART_RADIUS_PC := 9.0
const MAX_WARP_PC := 8.0
const MISSION_ENEMIES := 5

var stars := []
var star_positions := []
var star_base_colors := []
var visited_stars := {}
var starbases := []
var enemies := []
var selected_star_index := -1
var current_star_index := -1

var turn_number := 1
var stardate := 2265.0
var mission_complete := false
var mission_failed := false
var evading := false
var ship := {
	"energy": 320,
	"max_energy": 320,
	"shields": 100,
	"max_shields": 100,
	"hull": 100,
	"max_hull": 100,
	"torpedoes": 8,
	"max_torpedoes": 8,
	"supplies": 5,
	"max_supplies": 5,
}
var log_lines := []

var camera: Camera3D
var camera_yaw := -0.8
var camera_pitch := -0.55
var camera_distance := 70.0
var camera_target := Vector3.ZERO
var rotating := false
var panning := false

var star_multimesh: MultiMesh
var selected_marker: MeshInstance3D
var selected_label: Label3D
var hud_label: Label
var selection_label: Label
var log_label: RichTextLabel
var command_buttons := []


func _ready() -> void:
	load_star_data()
	build_scene()
	setup_game()
	refresh_map()
	refresh_ui()
	update_camera()


func load_star_data() -> void:
	var file := FileAccess.open(STAR_FILE, FileAccess.READ)
	if file == null:
		push_error("Missing star data at %s. Run: python main.py import-stars" % STAR_FILE)
		return

	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Star data is not a JSON object.")
		return

	stars = parsed.get("stars", [])
	for index in range(stars.size()):
		var star = stars[index]
		var source_position = star.get("position_pc", {})
		var x_pc := float(source_position.get("x", 0.0))
		var y_pc := float(source_position.get("y", 0.0))
		var z_pc := float(source_position.get("z", 0.0))
		var godot_position = Vector3(x_pc, z_pc, -y_pc) * PARSEC_TO_WORLD
		star_positions.append(godot_position)
		star_base_colors.append(Color.from_string(star.get("color_hex", "#fff4dd"), Color.WHITE))


func build_scene() -> void:
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.005, 0.008, 0.014)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.08, 0.1, 0.14)
	environment.environment = env
	add_child(environment)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, 30, 0)
	light.light_energy = 0.8
	add_child(light)

	camera = Camera3D.new()
	camera.fov = 58.0
	camera.near = 0.05
	camera.far = 600.0
	add_child(camera)

	create_star_multimesh()
	create_sol_marker()
	create_distance_rings()
	create_selection_marker()
	create_ui()


func create_star_multimesh() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 8
	sphere.rings = 4

	star_multimesh = MultiMesh.new()
	star_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	star_multimesh.use_colors = true
	star_multimesh.mesh = sphere
	star_multimesh.instance_count = stars.size()

	var instance := MultiMeshInstance3D.new()
	instance.name = "Stars"
	instance.multimesh = star_multimesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color.WHITE
	instance.material_override = material
	add_child(instance)


func create_sol_marker() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	var sol := MeshInstance3D.new()
	sol.name = "Sol"
	sol.mesh = sphere
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.92, 0.55)
	sol.material_override = material
	add_child(sol)

	var label := Label3D.new()
	label.text = "Sol"
	label.position = Vector3(0, 0.75, 0)
	label.font_size = 24
	label.modulate = Color(1.0, 0.94, 0.55)
	add_child(label)


func create_distance_rings() -> void:
	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.18, 0.28, 0.38, 0.65)
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	for radius_pc in [5, 10, 15, 20, 25]:
		var radius := float(radius_pc) * PARSEC_TO_WORLD
		var previous := Vector3(radius, 0, 0)
		for segment in range(1, 97):
			var angle := TAU * float(segment) / 96.0
			var next := Vector3(cos(angle) * radius, 0, sin(angle) * radius)
			mesh.surface_add_vertex(previous)
			mesh.surface_add_vertex(next)
			previous = next
	mesh.surface_end()

	var rings := MeshInstance3D.new()
	rings.name = "DistanceRings"
	rings.mesh = mesh
	add_child(rings)


func create_selection_marker() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.34
	sphere.height = 0.68
	selected_marker = MeshInstance3D.new()
	selected_marker.name = "SelectedStarMarker"
	selected_marker.mesh = sphere
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.1, 0.9, 1.0, 0.75)
	selected_marker.material_override = material
	selected_marker.visible = false
	add_child(selected_marker)

	selected_label = Label3D.new()
	selected_label.font_size = 18
	selected_label.modulate = Color(0.65, 0.95, 1.0)
	selected_label.visible = false
	add_child(selected_label)


func create_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	var root := Control.new()
	root.name = "UiRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(root)

	var top_panel := PanelContainer.new()
	top_panel.anchor_left = 0.0
	top_panel.anchor_top = 0.0
	top_panel.anchor_right = 0.0
	top_panel.anchor_bottom = 0.0
	top_panel.offset_left = 14.0
	top_panel.offset_top = 14.0
	top_panel.offset_right = 430.0
	top_panel.offset_bottom = 250.0
	root.add_child(top_panel)

	var top_box := VBoxContainer.new()
	top_box.add_theme_constant_override("separation", 8)
	top_panel.add_child(top_box)

	hud_label = Label.new()
	hud_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_box.add_child(hud_label)

	selection_label = Label.new()
	selection_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_box.add_child(selection_label)

	var log_panel := PanelContainer.new()
	log_panel.anchor_left = 1.0
	log_panel.anchor_top = 0.0
	log_panel.anchor_right = 1.0
	log_panel.anchor_bottom = 0.0
	log_panel.offset_left = -520.0
	log_panel.offset_top = 14.0
	log_panel.offset_right = -14.0
	log_panel.offset_bottom = 270.0
	root.add_child(log_panel)

	log_label = RichTextLabel.new()
	log_label.fit_content = false
	log_label.scroll_following = true
	log_panel.add_child(log_label)

	var command_panel := PanelContainer.new()
	command_panel.anchor_left = 0.0
	command_panel.anchor_top = 1.0
	command_panel.anchor_right = 1.0
	command_panel.anchor_bottom = 1.0
	command_panel.offset_left = 14.0
	command_panel.offset_top = -94.0
	command_panel.offset_right = -14.0
	command_panel.offset_bottom = -14.0
	root.add_child(command_panel)

	var commands := HBoxContainer.new()
	commands.alignment = BoxContainer.ALIGNMENT_CENTER
	commands.add_theme_constant_override("separation", 8)
	command_panel.add_child(commands)

	add_command_button(commands, "Scan", "_on_scan_pressed")
	add_command_button(commands, "Chart", "_on_chart_pressed")
	add_command_button(commands, "Warp", "_on_warp_pressed")
	add_command_button(commands, "Phasers", "_on_phasers_pressed")
	add_command_button(commands, "Torpedo", "_on_torpedo_pressed")
	add_command_button(commands, "Evade", "_on_evade_pressed")
	add_command_button(commands, "Retreat", "_on_retreat_pressed")
	add_command_button(commands, "Repair", "_on_repair_pressed")
	add_command_button(commands, "Resupply", "_on_resupply_pressed")
	add_command_button(commands, "Status", "_on_status_pressed")


func add_command_button(container: Container, text: String, method: String) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(112, 46)
	button.pressed.connect(Callable(self, method))
	container.add_child(button)
	command_buttons.append(button)


func setup_game() -> void:
	log_lines.clear()
	add_log("Mission loaded: 25 pc catalog online; neutralize %d hostile contacts." % MISSION_ENEMIES)
	select_default_starbases()
	spawn_enemies()
	add_log("Astronomical database loaded %d stars. Scans detect hostile contacts, not stars." % stars.size())


func select_default_starbases() -> void:
	starbases.clear()
	if stars.is_empty():
		return
	var distances := [8.0, 14.0, 20.0]
	for target_pc in distances:
		var best_index := -1
		var best_delta := INF
		for index in range(stars.size()):
			var distance_pc := float(stars[index].get("distance_pc", 0.0))
			var delta = abs(distance_pc - target_pc)
			if delta < best_delta and not starbases.has(index):
				best_delta = delta
				best_index = index
		if best_index >= 0:
			starbases.append(best_index)
			visited_stars[best_index] = true


func spawn_enemies() -> void:
	enemies.clear()
	if stars.is_empty():
		return

	var candidates := []
	for index in range(stars.size()):
		var distance_pc := float(stars[index].get("distance_pc", 0.0))
		if distance_pc >= 7.0 and not starbases.has(index) and has_nearby_warp_leg(index):
			candidates.append(index)

	var enemy_count = min(MISSION_ENEMIES, candidates.size())
	for enemy_number in range(enemy_count):
		var pick := int(round(float(enemy_number + 1) * float(candidates.size()) / float(enemy_count + 1)))
		pick = clamp(pick, 0, candidates.size() - 1)
		enemies.append(
			{
				"name": "Klingon Patrol %d" % (enemy_number + 1),
				"star_index": candidates[pick],
				"hull": 70 + enemy_number * 8,
				"shields": 35,
				"revealed": false,
				"destroyed": false,
			}
		)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			camera_distance = max(8.0, camera_distance * 0.9)
			update_camera()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			camera_distance = min(180.0, camera_distance * 1.1)
			update_camera()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			rotating = event.pressed
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			panning = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			select_star_at(event.position)
	elif event is InputEventMouseMotion:
		if rotating:
			camera_yaw -= event.relative.x * 0.006
			camera_pitch = clamp(camera_pitch - event.relative.y * 0.006, -1.35, 1.15)
			update_camera()
		elif panning:
			var right := camera.global_transform.basis.x
			var up := camera.global_transform.basis.y
			camera_target += (-right * event.relative.x + up * event.relative.y) * camera_distance * 0.0012
			update_camera()


func update_camera() -> void:
	if camera == null:
		return
	var direction := Vector3(
		sin(camera_yaw) * cos(camera_pitch),
		sin(camera_pitch),
		cos(camera_yaw) * cos(camera_pitch)
	)
	camera.global_position = camera_target + direction * camera_distance
	camera.look_at(camera_target, Vector3.UP)


func select_star_at(screen_position: Vector2) -> void:
	var best_index := -1
	var best_distance := 22.0
	for index in range(star_positions.size()):
		var world_position: Vector3 = star_positions[index]
		if camera.is_position_behind(world_position):
			continue
		var projected := camera.unproject_position(world_position)
		var distance := projected.distance_to(screen_position)
		if distance < best_distance:
			best_distance = distance
			best_index = index

	selected_star_index = best_index
	if best_index >= 0:
		camera_target = star_positions[best_index]
		add_log("Selected %s." % star_display_name(best_index))
	update_selection_marker()
	refresh_map()
	refresh_ui()
	update_camera()


func _on_scan_pressed() -> void:
	if is_game_over():
		return
	reveal_enemies_near(location_world_position(), SCAN_RADIUS_PC)
	advance_turn("Short-range scan swept %.1f pc for hostile contacts." % SCAN_RADIUS_PC)


func _on_chart_pressed() -> void:
	if is_game_over():
		return
	reveal_enemies_near(location_world_position(), CHART_RADIUS_PC)
	advance_turn("Long-range chart swept %.1f pc for hostile contacts." % CHART_RADIUS_PC)


func _on_warp_pressed() -> void:
	if is_game_over():
		return
	if selected_star_index < 0:
		add_log("Select a destination star first.")
		refresh_ui()
		return
	var distance_pc := location_world_position().distance_to(star_positions[selected_star_index]) / PARSEC_TO_WORLD
	if distance_pc > MAX_WARP_PC:
		add_log("Destination is %.2f pc away; max safe warp leg is %.1f pc." % [distance_pc, MAX_WARP_PC])
		refresh_ui()
		return
	var energy_cost := int(ceil(distance_pc * 11.0))
	if ship["energy"] < energy_cost:
		add_log("Insufficient energy for warp. Need %d." % energy_cost)
		refresh_ui()
		return

	ship["energy"] -= energy_cost
	current_star_index = selected_star_index
	visited_stars[current_star_index] = true
	camera_target = star_positions[current_star_index]
	reveal_enemies_near(location_world_position(), SCAN_RADIUS_PC)
	advance_turn("Warped %.2f pc to %s." % [distance_pc, star_display_name(current_star_index)])
	update_camera()


func _on_phasers_pressed() -> void:
	if is_game_over():
		return
	var enemy_index := enemy_at_current_location()
	if enemy_index < 0:
		add_log("No hostile contact at current location.")
		refresh_ui()
		return
	if ship["energy"] < 28:
		add_log("Phasers require 28 energy.")
		refresh_ui()
		return
	ship["energy"] -= 28
	apply_damage_to_enemy(enemy_index, 34 + int(ship["shields"] / 10), "Phaser volley")
	advance_turn("Phasers fired.")


func _on_torpedo_pressed() -> void:
	if is_game_over():
		return
	var enemy_index := enemy_at_current_location()
	if enemy_index < 0:
		add_log("No hostile contact at current location.")
		refresh_ui()
		return
	if ship["torpedoes"] <= 0:
		add_log("No photon torpedoes remain.")
		refresh_ui()
		return
	ship["torpedoes"] -= 1
	apply_damage_to_enemy(enemy_index, 56, "Photon torpedo")
	advance_turn("Photon torpedo launched.")


func _on_evade_pressed() -> void:
	if is_game_over():
		return
	evading = true
	ship["energy"] = max(0, ship["energy"] - 12)
	advance_turn("Evasive pattern committed.")


func _on_retreat_pressed() -> void:
	if is_game_over():
		return
	var destination := find_retreat_destination()
	if destination["star_index"] == -999:
		add_log("No visited safe retreat destination is within warp range.")
		refresh_ui()
		return

	var energy_cost := int(ceil(destination["distance_pc"] * 9.0)) + 8
	if ship["energy"] < energy_cost:
		add_log("Retreat requires %d energy." % energy_cost)
		refresh_ui()
		return

	ship["energy"] -= energy_cost
	current_star_index = destination["star_index"]
	selected_star_index = current_star_index
	if current_star_index != -1:
		visited_stars[current_star_index] = true
	camera_target = location_world_position()
	evading = true
	reveal_enemies_near(location_world_position(), SCAN_RADIUS_PC)
	advance_turn("Retreated %.2f pc to %s." % [destination["distance_pc"], location_name()])
	update_camera()


func _on_repair_pressed() -> void:
	if is_game_over():
		return
	if ship["supplies"] <= 0:
		add_log("No repair supplies remain.")
		refresh_ui()
		return
	if enemy_at_current_location() >= 0:
		add_log("Repairs cannot begin while under direct attack.")
		refresh_ui()
		return
	ship["supplies"] -= 1
	ship["hull"] = min(ship["max_hull"], ship["hull"] + 18)
	ship["shields"] = min(ship["max_shields"], ship["shields"] + 12)
	advance_turn("Damage-control parties restored hull and shields.")


func _on_resupply_pressed() -> void:
	if is_game_over():
		return
	if current_star_index != -1 and not starbases.has(current_star_index):
		add_log("No starbase at current location.")
		refresh_ui()
		return
	ship["energy"] = ship["max_energy"]
	ship["shields"] = ship["max_shields"]
	ship["torpedoes"] = ship["max_torpedoes"]
	ship["supplies"] = ship["max_supplies"]
	advance_turn("Resupplied and refit at starbase facilities.")


func _on_status_pressed() -> void:
	var active := active_enemy_count()
	add_log("Status: %d hostiles active, %d stars cataloged, %d starbases known." % [active, stars.size(), starbases.size()])
	refresh_ui()


func reveal_enemies_near(center: Vector3, radius_pc: float) -> void:
	var radius_world := radius_pc * PARSEC_TO_WORLD
	for enemy in enemies:
		if enemy["destroyed"]:
			continue
		var enemy_position: Vector3 = star_positions[enemy["star_index"]]
		if enemy_position.distance_to(center) <= radius_world:
			if not enemy["revealed"]:
				add_log("Hostile contact detected near %s." % star_display_name(enemy["star_index"]))
			enemy["revealed"] = true


func advance_turn(summary: String) -> void:
	add_log(summary)
	turn_number += 1
	stardate += 0.35
	resolve_enemy_turn()
	evading = false
	check_mission_state()
	refresh_map()
	refresh_ui()


func resolve_enemy_turn() -> void:
	var enemy_index := enemy_at_current_location()
	if enemy_index < 0:
		return
	var enemy = enemies[enemy_index]
	if enemy["destroyed"]:
		return
	var base_damage := 12 + int(enemy["hull"] / 12)
	if evading:
		base_damage = int(base_damage * 0.45)
	var shield_damage = min(ship["shields"], base_damage)
	ship["shields"] -= shield_damage
	var hull_damage = max(0, base_damage - shield_damage)
	ship["hull"] -= hull_damage
	add_log("%s returns fire: %d shield, %d hull damage." % [enemy["name"], shield_damage, hull_damage])


func apply_damage_to_enemy(enemy_index: int, damage: int, source: String) -> void:
	var enemy = enemies[enemy_index]
	enemy["revealed"] = true
	var shield_damage = min(enemy["shields"], int(round(damage * 0.55)))
	enemy["shields"] -= shield_damage
	var hull_damage = damage - shield_damage
	enemy["hull"] -= hull_damage
	add_log("%s hits %s for %d shield and %d hull damage." % [source, enemy["name"], shield_damage, hull_damage])
	if enemy["hull"] <= 0:
		enemy["destroyed"] = true
		add_log("%s destroyed." % enemy["name"])


func check_mission_state() -> void:
	if ship["hull"] <= 0:
		mission_failed = true
		add_log("Mission failed: Enterprise hull integrity lost.")
	if ship["energy"] <= 0 and current_star_index != -1:
		mission_failed = true
		add_log("Mission failed: energy exhausted away from base.")
	if active_enemy_count() == 0:
		mission_complete = true
		add_log("Mission complete: all hostile contacts neutralized.")


func refresh_map() -> void:
	if star_multimesh == null:
		return
	for index in range(star_positions.size()):
		var scale := float(stars[index].get("render_radius", 0.07)) * STAR_RENDER_SCALE
		if current_star_index == index:
			scale *= 2.4
		elif selected_star_index == index:
			scale *= 2.0
		elif revealed_enemy_at_star(index):
			scale *= 2.2
		elif starbases.has(index):
			scale *= 1.6

		var basis := Basis().scaled(Vector3.ONE * scale)
		star_multimesh.set_instance_transform(index, Transform3D(basis, star_positions[index]))
		star_multimesh.set_instance_color(index, map_color_for_star(index))
	update_selection_marker()


func update_selection_marker() -> void:
	if selected_marker == null:
		return
	var has_selection := selected_star_index >= 0
	selected_marker.visible = has_selection
	selected_label.visible = has_selection
	if has_selection:
		selected_marker.position = star_positions[selected_star_index]
		selected_label.position = star_positions[selected_star_index] + Vector3(0, 0.8, 0)
		selected_label.text = star_display_name(selected_star_index)


func refresh_ui() -> void:
	var mission := "Active"
	if mission_complete:
		mission = "Complete"
	elif mission_failed:
		mission = "Failed"

	hud_label.text = (
		"Star Trek: 25 Parsecs\n"
		+ ("Turn %d   Stardate %.2f   Mission: %s\n" % [turn_number, stardate, mission])
		+ ("Location: %s\n" % location_name())
		+ (
			"Energy %d/%d   Shields %d/%d   Hull %d/%d\n"
			% [ship["energy"], ship["max_energy"], ship["shields"], ship["max_shields"], ship["hull"], ship["max_hull"]]
		)
		+ (
			"Torpedoes %d/%d   Supplies %d/%d   Active Hostiles %d"
			% [ship["torpedoes"], ship["max_torpedoes"], ship["supplies"], ship["max_supplies"], active_enemy_count()]
		)
	)

	if selected_star_index >= 0:
		var star = stars[selected_star_index]
		var visit_text := "visited" if visited_stars.has(selected_star_index) else "cataloged"
		var distance_from_ship := location_world_position().distance_to(star_positions[selected_star_index]) / PARSEC_TO_WORLD
		selection_label.text = (
			("Selected: %s (%s)\n" % [star_display_name(selected_star_index), visit_text])
			+ ("Distance from ship: %.2f pc   Sol distance: %.2f pc\n" % [distance_from_ship, float(star.get("distance_pc", 0.0))])
			+ ("G mag: %s   BP-RP: %s" % [str(star.get("g_mag", "n/a")), str(star.get("bp_rp", "n/a"))])
		)
	else:
		selection_label.text = "Selected: none. Left-click a star; right-drag orbits, middle-drag pans, wheel zooms."

	var log_text := ""
	for line in log_lines:
		log_text += line + "\n"
	log_label.text = log_text

	for button in command_buttons:
		button.disabled = mission_complete or mission_failed


func map_color_for_star(index: int) -> Color:
	if current_star_index == index:
		return Color(1.0, 0.86, 0.12)
	if selected_star_index == index:
		return Color(0.1, 0.9, 1.0)
	if revealed_enemy_at_star(index):
		return Color(1.0, 0.12, 0.08)
	if starbases.has(index):
		return Color(0.25, 1.0, 0.48)
	return star_base_colors[index]


func location_world_position() -> Vector3:
	if current_star_index < 0:
		return Vector3.ZERO
	return star_positions[current_star_index]


func location_name() -> String:
	if current_star_index < 0:
		return "Sol starbase"
	var base_suffix := " starbase" if starbases.has(current_star_index) else ""
	return "%s%s" % [star_display_name(current_star_index), base_suffix]


func star_display_name(index: int) -> String:
	if index < 0 or index >= stars.size():
		return "Sol"
	return str(stars[index].get("name", "Unknown star"))


func enemy_at_current_location() -> int:
	if current_star_index < 0:
		return -1
	for index in range(enemies.size()):
		var enemy = enemies[index]
		if not enemy["destroyed"] and enemy["star_index"] == current_star_index:
			enemy["revealed"] = true
			return index
	return -1


func revealed_enemy_at_star(star_index: int) -> bool:
	for enemy in enemies:
		if not enemy["destroyed"] and enemy["revealed"] and enemy["star_index"] == star_index:
			return true
	return false


func find_retreat_destination() -> Dictionary:
	var best := {"star_index": -999, "distance_pc": INF}
	var origin := location_world_position()
	if current_star_index != -1:
		var sol_distance := origin.distance_to(Vector3.ZERO) / PARSEC_TO_WORLD
		if sol_distance <= MAX_WARP_PC:
			best = {"star_index": -1, "distance_pc": sol_distance}

	for key in visited_stars.keys():
		var index := int(key)
		if index == current_star_index or revealed_enemy_at_star(index):
			continue
		var distance_pc := origin.distance_to(star_positions[index]) / PARSEC_TO_WORLD
		if distance_pc <= MAX_WARP_PC and distance_pc < best["distance_pc"]:
			best = {"star_index": index, "distance_pc": distance_pc}
	return best


func has_nearby_warp_leg(star_index: int) -> bool:
	var position: Vector3 = star_positions[star_index]
	if position.length() / PARSEC_TO_WORLD <= MAX_WARP_PC:
		return true
	for base_index in starbases:
		var base_position: Vector3 = star_positions[base_index]
		if position.distance_to(base_position) / PARSEC_TO_WORLD <= MAX_WARP_PC:
			return true
	return false


func active_enemy_count() -> int:
	var count := 0
	for enemy in enemies:
		if not enemy["destroyed"]:
			count += 1
	return count


func add_log(message: String) -> void:
	log_lines.append("T%02d %.2f  %s" % [turn_number, stardate, message])
	while log_lines.size() > 9:
		log_lines.pop_front()


func is_game_over() -> bool:
	return mission_complete or mission_failed
