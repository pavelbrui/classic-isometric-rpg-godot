extends Node3D

signal location_changed(location_id: String)
signal hotspot_activated(hotspot_id: String)

const PLAZA := "plaza"
const TAVERN := "tavern"

const GRASS := Color8(43, 66, 48)
const STONE := Color8(130, 119, 98)
const STONE_DARK := Color8(76, 73, 67)
const PLASTER := Color8(198, 172, 132)
const WOOD := Color8(106, 67, 43)
const WOOD_DARK := Color8(67, 43, 31)
const ROOF := Color8(105, 48, 42)
const ROOF_LIGHT := Color8(160, 76, 55)
const BRASS := Color8(196, 151, 69)
const WATER := Color8(58, 128, 152)
const WARM_LIGHT := Color8(255, 176, 85)

var current_location: String = PLAZA
var viewport_aspect: float = 1.7
var _camera: Camera3D
var _tavern_sign: Label3D
var _plaza_root: Node3D
var _tavern_root: Node3D
var _fountain_water: MeshInstance3D
var _flame_meshes: Array[MeshInstance3D] = []
var _flame_lights: Array[OmniLight3D] = []
var _bobbing_nodes: Array[Dictionary] = []
var _clock: float = 0.0
## Living town (web package F idea, Godot-native): buildings are the
## hotspots (golden ground glow + name on hover, click opens), and a
## morning/day/evening/night cycle drives sun, sky and torch light.
const HOTSPOTS := [
	{"id": "tavern", "center": Vector3(0.0, 0.0, -8.0), "radius": 4.6, "label_y": 7.6},
	{"id": "market", "center": Vector3(-8.0, 0.0, -2.7), "radius": 3.1, "label_y": 4.6},
	{"id": "smithy", "center": Vector3(8.0, 0.0, -4.3), "radius": 3.3, "label_y": 6.2},
	{"id": "gate", "center": Vector3(0.0, 0.0, -16.0), "radius": 5.2, "label_y": 6.4},
]
const DAY_PHASES := ["morning", "day", "evening", "night"]
const PHASE_SECONDS := 45.0
var _sun: DirectionalLight3D
var _environment: Environment
var _phase_index: int = 1
var _phase_clock: float = 0.0
var _hover_hotspot: String = ""
var _hover_ring: MeshInstance3D
var _hover_label: Label3D
var _door_glow: MeshInstance3D

func _ready() -> void:
	_build_lighting()
	_plaza_root = _build_plaza()
	add_child(_plaza_root)
	_tavern_root = _build_tavern()
	add_child(_tavern_root)
	_create_camera()
	_build_hotspot_visuals()
	apply_time_of_day(DAY_PHASES[_phase_index])
	set_location(PLAZA)

func set_viewport_aspect(value: float) -> void:
	viewport_aspect = maxf(value, 0.45)
	_update_camera()

func get_location_id() -> String:
	return current_location

func refresh_localized() -> void:
	if is_instance_valid(_tavern_sign):
		_tavern_sign.text = tr("ui.town.tavern_sign")

func set_location(location_id: String) -> void:
	var next_location := TAVERN if location_id == TAVERN else PLAZA
	if current_location == next_location and _plaza_root != null and _tavern_root != null:
		_update_camera()
		return
	current_location = next_location
	if _plaza_root != null:
		_plaza_root.visible = current_location == PLAZA
	if _tavern_root != null:
		_tavern_root.visible = current_location == TAVERN
	_update_camera()
	location_changed.emit(current_location)

func _process(delta: float) -> void:
	_clock += delta
	_phase_clock += delta
	if _phase_clock >= PHASE_SECONDS:
		_phase_clock = 0.0
		_phase_index = (_phase_index + 1) % DAY_PHASES.size()
		apply_time_of_day(DAY_PHASES[_phase_index])
	if is_instance_valid(_fountain_water):
		_fountain_water.rotation.y = fposmod(_clock * 0.18, TAU)
	for index in _flame_meshes.size():
		var flame := _flame_meshes[index]
		if is_instance_valid(flame):
			var pulse := 1.0 + sin(_clock * 5.3 + float(index) * 1.7) * 0.1
			flame.scale = Vector3(1.0, pulse, 1.0)
		if index < _flame_lights.size() and is_instance_valid(_flame_lights[index]):
			_flame_lights[index].light_energy = _flame_base_energy() + sin(_clock * 4.2 + float(index)) * 0.18
	for record in _bobbing_nodes:
		var node: Node3D = record.get("node") as Node3D
		if is_instance_valid(node):
			var base_y := float(record.get("base_y", 0.0))
			var phase := float(record.get("phase", 0.0))
			node.position.y = base_y + sin(_clock * 1.7 + phase) * 0.045

func _build_lighting() -> void:
	var world_environment := WorldEnvironment.new()
	world_environment.name = "TownEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color8(32, 43, 55)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color8(151, 163, 170)
	environment.ambient_light_energy = 0.68
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_environment.environment = environment
	_environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.name = "SoftEveningSun"
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_color = Color8(255, 218, 173)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 38.0
	_sun = sun
	add_child(sun)

func _create_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "TownCamera"
	_camera.current = true
	_camera.fov = 48.0
	add_child(_camera)
	_update_camera()

func _update_camera() -> void:
	if not is_instance_valid(_camera):
		return
	if current_location == TAVERN:
		_camera.fov = 49.0 if viewport_aspect < 1.1 else 45.0
		_camera.position = Vector3(0.0, 7.5, 12.5) if viewport_aspect >= 1.1 else Vector3(0.0, 9.5, 16.0)
		_camera.look_at(Vector3(0.0, 1.45, -0.25), Vector3.UP)
	else:
		_camera.fov = 50.0 if viewport_aspect < 1.1 else 44.0
		_camera.position = Vector3(0.0, 9.2, 15.5) if viewport_aspect >= 1.1 else Vector3(0.0, 12.0, 21.0)
		_camera.look_at(Vector3(0.0, 1.1, -2.0), Vector3.UP)

func _build_plaza() -> Node3D:
	var root := Node3D.new()
	root.name = "PlazaScene"
	_add_box(root, "Meadow", Vector3(0.0, -0.2, -2.0), Vector3(30.0, 0.35, 30.0), GRASS)
	_add_box(root, "OldStoneRoad", Vector3(0.0, 0.02, 3.0), Vector3(5.2, 0.12, 24.0), Color8(111, 99, 79))
	_add_box(root, "SquarePaving", Vector3(0.0, 0.07, 0.5), Vector3(13.0, 0.16, 10.0), Color8(142, 129, 105))
	_add_box(root, "RoadInlay", Vector3(0.0, 0.11, 3.0), Vector3(0.28, 0.025, 23.0), Color8(174, 151, 112))
	_add_plaza_stones(root)
	_add_fountain(root)
	_add_house(root, "ThreeAxesTavern", Vector3(0.0, 0.0, -8.0), 8.5, 5.0, 6.0, PLASTER, ROOF)
	_add_tavern_sign(root, Vector3(0.0, 3.0, -4.88))
	_add_market_stall(root, Vector3(-8.0, 0.0, -2.7))
	_add_smithy(root, Vector3(8.0, 0.0, -4.3))
	_add_gate(root, Vector3(0.0, 0.0, -16.0))
	_add_lantern(root, Vector3(-5.8, 0.0, 4.0))
	_add_lantern(root, Vector3(5.8, 0.0, 4.0))
	_add_tree(root, Vector3(-12.0, 0.0, -8.0), Color8(67, 109, 70))
	_add_tree(root, Vector3(12.0, 0.0, -12.0), Color8(77, 117, 73))
	_add_tree(root, Vector3(-12.0, 0.0, 3.0), Color8(80, 119, 69))
	_add_tree(root, Vector3(12.5, 0.0, 4.0), Color8(58, 104, 67))
	_add_adventurer(root, Vector3(-3.0, 0.0, 2.2), Color8(52, 100, 132), Color8(184, 145, 89), 0.2)
	_add_adventurer(root, Vector3(3.3, 0.0, 1.9), Color8(129, 63, 54), Color8(189, 170, 120), 1.6)
	return root

func _add_plaza_stones(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 177
	for index in 30:
		var x := rng.randf_range(-5.8, 5.8)
		var z := rng.randf_range(-3.6, 4.2)
		if absf(x) < 2.0 and absf(z - 0.5) < 2.0:
			continue
		var stone := _add_box(parent, "PavingStone_%02d" % index, Vector3(x, 0.17, z), Vector3(rng.randf_range(0.35, 0.8), 0.035, rng.randf_range(0.3, 0.68)), Color8(156, 143, 119))
		stone.rotation.y = rng.randf_range(-0.12, 0.12)

func _add_fountain(parent: Node3D) -> void:
	_add_cylinder(parent, "FountainBasin", Vector3(0.0, 0.45, 0.5), 2.05, 0.55, STONE_DARK, 20)
	_add_cylinder(parent, "FountainLip", Vector3(0.0, 0.75, 0.5), 2.18, 0.16, Color8(173, 158, 128), 20)
	_fountain_water = _add_cylinder(parent, "FountainWater", Vector3(0.0, 0.83, 0.5), 1.72, 0.08, WATER, 24)
	_add_cylinder(parent, "FountainStem", Vector3(0.0, 1.3, 0.5), 0.45, 0.9, STONE, 16)
	_add_cylinder(parent, "FountainUpperBowl", Vector3(0.0, 1.82, 0.5), 0.95, 0.2, Color8(177, 163, 133), 18)
	_add_cylinder(parent, "FountainFinial", Vector3(0.0, 2.18, 0.5), 0.3, 0.55, STONE, 14)
	_add_sphere(parent, "FountainSpray", Vector3(0.0, 2.56, 0.5), Vector3(0.24, 0.42, 0.24), Color8(141, 215, 230), Color8(70, 148, 183))

func _add_house(parent: Node3D, house_name: String, center: Vector3, width: float, height: float, depth: float, wall_color: Color, roof_color: Color) -> void:
	var front_z := center.z + depth * 0.5 + 0.055
	_add_box(parent, house_name + "Foundation", Vector3(center.x, 0.22, center.z), Vector3(width + 0.5, 0.44, depth + 0.42), STONE_DARK)
	_add_box(parent, house_name + "Walls", Vector3(center.x, height * 0.5 + 0.38, center.z), Vector3(width, height, depth), wall_color)
	_add_box(parent, house_name + "FrontBeam", Vector3(center.x, 0.78, front_z), Vector3(width + 0.06, 0.3, 0.18), WOOD_DARK)
	_add_box(parent, house_name + "LeftBeam", Vector3(center.x - width * 0.5 + 0.12, height * 0.54, front_z + 0.02), Vector3(0.2, height * 0.82, 0.2), WOOD)
	_add_box(parent, house_name + "RightBeam", Vector3(center.x + width * 0.5 - 0.12, height * 0.54, front_z + 0.02), Vector3(0.2, height * 0.82, 0.2), WOOD)
	_add_box(parent, house_name + "RoofLeft", Vector3(center.x - width * 0.25, height + 1.0, center.z), Vector3(width * 0.63, 0.36, depth + 0.8), roof_color, Vector3(0.0, 0.0, -0.58))
	_add_box(parent, house_name + "RoofRight", Vector3(center.x + width * 0.25, height + 1.0, center.z), Vector3(width * 0.63, 0.36, depth + 0.8), roof_color.lightened(0.07), Vector3(0.0, 0.0, 0.58))
	_add_box(parent, house_name + "Ridge", Vector3(center.x, height + 2.05, center.z), Vector3(0.34, 0.34, depth + 0.95), WOOD_DARK)
	_add_box(parent, house_name + "Door", Vector3(center.x, 1.42, front_z + 0.08), Vector3(1.18, 2.38, 0.14), WOOD_DARK)
	_add_box(parent, house_name + "DoorPanel", Vector3(center.x, 1.36, front_z + 0.17), Vector3(0.86, 1.94, 0.06), WOOD)
	_add_sphere(parent, house_name + "DoorKnob", Vector3(center.x + 0.28, 1.36, front_z + 0.23), Vector3(0.09, 0.09, 0.09), BRASS)
	for side in [-1.0, 1.0]:
		var window_x: float = center.x + float(side) * width * 0.3
		_add_box(parent, house_name + "WindowFrame_" + str(side), Vector3(window_x, 2.55, front_z + 0.08), Vector3(1.05, 1.12, 0.14), WOOD_DARK)
		_add_box(parent, house_name + "WindowGlass_" + str(side), Vector3(window_x, 2.55, front_z + 0.17), Vector3(0.78, 0.82, 0.05), Color8(82, 143, 158), Vector3.ZERO, Color8(24, 56, 72))
		_add_box(parent, house_name + "WindowMullion_" + str(side), Vector3(window_x, 2.55, front_z + 0.21), Vector3(0.09, 0.9, 0.06), WOOD)

func _add_tavern_sign(parent: Node3D, position: Vector3) -> void:
	_add_box(parent, "TavernSignBoard", position, Vector3(3.6, 0.78, 0.18), WOOD_DARK)
	_add_box(parent, "TavernSignInlay", position + Vector3(0.0, 0.0, 0.12), Vector3(3.2, 0.56, 0.04), Color8(147, 91, 49))
	var sign := Label3D.new()
	sign.name = "TavernSignText"
	sign.text = tr("ui.town.tavern_sign")
	sign.position = position + Vector3(0.0, -0.1, 0.19)
	sign.font_size = 56
	sign.pixel_size = 0.009
	sign.outline_size = 7
	sign.modulate = Color8(255, 226, 172)
	sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sign.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tavern_sign = sign
	parent.add_child(sign)

func _add_market_stall(parent: Node3D, center: Vector3) -> void:
	_add_box(parent, "MarketCounter", center + Vector3(0.0, 0.82, 0.0), Vector3(4.2, 0.65, 1.5), WOOD)
	_add_box(parent, "MarketCounterTop", center + Vector3(0.0, 1.2, 0.0), Vector3(4.45, 0.16, 1.7), Color8(170, 126, 77))
	for x_offset in [-1.8, 1.8]:
		_add_box(parent, "MarketPost_" + str(x_offset), center + Vector3(x_offset, 2.35, -0.25), Vector3(0.16, 2.3, 0.16), WOOD_DARK)
	_add_box(parent, "MarketCanopy", center + Vector3(0.0, 3.42, -0.25), Vector3(4.6, 0.25, 2.5), Color8(165, 63, 51))
	for stripe in range(5):
		var stripe_x := -1.75 + float(stripe) * 0.88
		_add_box(parent, "CanopyStripe_%d" % stripe, center + Vector3(stripe_x, 3.28, -0.25), Vector3(0.22, 0.18, 2.48), Color8(231, 205, 157))
	for offset in [-1.3, 0.0, 1.2]:
		_add_sphere(parent, "MarketProduce_" + str(offset), center + Vector3(offset, 1.46, 0.55), Vector3(0.35, 0.25, 0.3), Color8(193, 119, 45) if offset < 0.0 else Color8(131, 157, 67))

func _add_smithy(parent: Node3D, center: Vector3) -> void:
	_add_box(parent, "SmithyFoundation", center + Vector3(0.0, 0.18, 0.0), Vector3(5.6, 0.36, 5.0), STONE_DARK)
	_add_box(parent, "SmithyWalls", center + Vector3(0.0, 1.9, 0.0), Vector3(5.2, 3.4, 4.6), Color8(170, 143, 105))
	_add_box(parent, "SmithyRoof", center + Vector3(0.0, 3.8, 0.0), Vector3(5.7, 0.32, 5.1), Color8(81, 68, 59), Vector3(0.0, 0.0, -0.04))
	_add_box(parent, "SmithyDoor", center + Vector3(0.0, 1.2, 2.37), Vector3(1.3, 2.35, 0.12), WOOD_DARK)
	_add_box(parent, "ForgeOpening", center + Vector3(1.75, 1.0, 2.38), Vector3(1.1, 1.3, 0.16), Color8(51, 35, 28))
	var forge_flame := _add_sphere(parent, "SmithyForgeGlow", center + Vector3(1.75, 1.05, 2.5), Vector3(0.42, 0.55, 0.18), WARM_LIGHT, Color8(255, 107, 40))
	_flame_meshes.append(forge_flame)
	var forge_light := OmniLight3D.new()
	forge_light.name = "SmithyForgeLight"
	forge_light.position = center + Vector3(1.7, 1.2, 2.8)
	forge_light.light_color = Color8(255, 132, 61)
	forge_light.light_energy = 1.25
	forge_light.omni_range = 5.0
	parent.add_child(forge_light)
	_flame_lights.append(forge_light)
	_add_box(parent, "SmithyChimney", center + Vector3(-1.75, 4.0, -1.25), Vector3(1.2, 2.5, 1.2), STONE_DARK)
	_add_box(parent, "SmithyChimneyCap", center + Vector3(-1.75, 5.3, -1.25), Vector3(1.55, 0.28, 1.5), STONE)

func _add_gate(parent: Node3D, center: Vector3) -> void:
	_add_box(parent, "GateLeftTower", center + Vector3(-5.5, 2.6, 0.0), Vector3(3.0, 5.2, 2.6), STONE_DARK)
	_add_box(parent, "GateRightTower", center + Vector3(5.5, 2.6, 0.0), Vector3(3.0, 5.2, 2.6), STONE_DARK)
	_add_box(parent, "GateArch", center + Vector3(0.0, 4.6, 0.0), Vector3(9.5, 1.6, 2.8), STONE)
	_add_box(parent, "GateOpening", center + Vector3(0.0, 2.4, 1.48), Vector3(4.4, 4.3, 0.25), Color8(32, 43, 55))
	_add_box(parent, "GatePortcullis", center + Vector3(0.0, 2.4, 1.65), Vector3(0.16, 3.6, 0.1), WOOD_DARK)
	for index in 5:
		_add_box(parent, "GateBar_%d" % index, center + Vector3(-1.6 + float(index) * 0.8, 2.4, 1.66), Vector3(0.09, 3.6, 0.1), WOOD_DARK)

func _add_lantern(parent: Node3D, position: Vector3) -> void:
	_add_cylinder(parent, "LanternPost", position + Vector3(0.0, 1.45, 0.0), 0.1, 2.9, WOOD_DARK, 8)
	_add_box(parent, "LanternArm", position + Vector3(0.42, 2.7, 0.0), Vector3(0.9, 0.12, 0.12), WOOD_DARK)
	_add_box(parent, "LanternHousing", position + Vector3(0.78, 2.35, 0.0), Vector3(0.44, 0.55, 0.44), Color8(61, 48, 35))
	_add_sphere(parent, "LanternGlow", position + Vector3(0.78, 2.36, 0.02), Vector3(0.2, 0.26, 0.2), WARM_LIGHT, Color8(255, 177, 82))

func _add_tree(parent: Node3D, position: Vector3, leaf_color: Color) -> void:
	_add_cylinder(parent, "TownTreeTrunk", position + Vector3(0.0, 1.4, 0.0), 0.35, 2.8, WOOD, 9)
	_add_sphere(parent, "TownTreeCanopyLow", position + Vector3(0.0, 3.1, 0.0), Vector3(2.0, 1.7, 1.9), leaf_color)
	_add_sphere(parent, "TownTreeCanopyHigh", position + Vector3(0.25, 4.4, 0.0), Vector3(1.45, 1.65, 1.5), leaf_color.lightened(0.08))

func _add_adventurer(parent: Node3D, position: Vector3, tunic: Color, cape: Color, phase: float) -> void:
	var body := Node3D.new()
	body.name = "PlazaAdventurer"
	body.position = position
	parent.add_child(body)
	_add_cylinder(body, "Boots", Vector3(0.0, 0.18, 0.0), 0.28, 0.36, WOOD_DARK, 8)
	_add_box(body, "Tunic", Vector3(0.0, 0.95, 0.0), Vector3(0.72, 1.2, 0.48), tunic)
	_add_box(body, "Cape", Vector3(0.0, 0.95, -0.31), Vector3(0.75, 1.12, 0.12), cape)
	_add_sphere(body, "Head", Vector3(0.0, 1.75, 0.0), Vector3(0.43, 0.48, 0.4), Color8(214, 177, 138))
	_add_cylinder(body, "Hair", Vector3(0.0, 2.06, 0.0), 0.43, 0.2, WOOD_DARK, 10)
	_add_box(body, "LeftArm", Vector3(-0.48, 0.98, 0.0), Vector3(0.22, 0.86, 0.25), tunic)
	_add_box(body, "RightArm", Vector3(0.48, 0.98, 0.0), Vector3(0.22, 0.86, 0.25), tunic)
	_bobbing_nodes.append({"node": body, "base_y": position.y, "phase": phase})

func _build_tavern() -> Node3D:
	var root := Node3D.new()
	root.name = "TavernInterior"
	root.visible = false
	_add_box(root, "TavernTimberFloor", Vector3(0.0, -0.16, 0.0), Vector3(12.0, 0.3, 11.0), Color8(107, 71, 47))
	_add_box(root, "TavernBackWall", Vector3(0.0, 2.6, -5.35), Vector3(12.0, 5.4, 0.3), Color8(125, 83, 55))
	_add_box(root, "TavernLeftWall", Vector3(-5.85, 2.6, 0.0), Vector3(0.3, 5.4, 10.5), Color8(141, 98, 65))
	_add_box(root, "TavernRightWall", Vector3(5.85, 2.6, 0.0), Vector3(0.3, 5.4, 10.5), Color8(141, 98, 65))
	_add_box(root, "TavernCeilingBeam", Vector3(0.0, 5.1, 0.0), Vector3(12.0, 0.3, 0.38), WOOD_DARK)
	_add_box(root, "TavernCeilingBeamLeft", Vector3(-3.8, 5.1, 0.0), Vector3(0.3, 0.3, 10.4), WOOD_DARK)
	_add_box(root, "TavernCeilingBeamRight", Vector3(3.8, 5.1, 0.0), Vector3(0.3, 0.3, 10.4), WOOD_DARK)
	_add_box(root, "FrontDoorLeft", Vector3(-4.25, 1.3, 5.25), Vector3(3.2, 2.7, 0.25), WOOD_DARK)
	_add_box(root, "FrontDoorRight", Vector3(4.25, 1.3, 5.25), Vector3(3.2, 2.7, 0.25), WOOD_DARK)
	_add_box(root, "FrontLintel", Vector3(0.0, 2.75, 5.25), Vector3(5.4, 0.42, 0.28), WOOD)
	_add_box(root, "TavernDoor", Vector3(0.0, 1.26, 5.25), Vector3(2.1, 2.5, 0.2), Color8(80, 51, 35))
	_add_box(root, "TavernDoorInset", Vector3(0.0, 1.3, 5.38), Vector3(1.55, 1.8, 0.08), WOOD)
	_add_sphere(root, "TavernDoorHandle", Vector3(0.58, 1.36, 5.48), Vector3(0.11, 0.11, 0.11), BRASS)
	_add_box(root, "BackBar", Vector3(0.0, 0.68, -2.5), Vector3(7.5, 1.15, 1.35), WOOD_DARK)
	_add_box(root, "BackBarTop", Vector3(0.0, 1.32, -2.5), Vector3(7.9, 0.18, 1.6), Color8(172, 119, 67))
	_add_box(root, "BackBarShelf", Vector3(0.0, 3.15, -5.02), Vector3(5.2, 0.24, 0.42), WOOD_DARK)
	_add_box(root, "BackBarShelfUpper", Vector3(0.0, 4.05, -5.02), Vector3(5.2, 0.22, 0.42), WOOD_DARK)
	for bottle_index in 7:
		var bottle_x := -2.25 + float(bottle_index) * 0.75
		var bottle_color := Color8(68, 126, 84) if bottle_index % 2 == 0 else Color8(137, 65, 47)
		_add_cylinder(root, "Bottle_%d" % bottle_index, Vector3(bottle_x, 3.52, -4.88), 0.18, 0.58, bottle_color, 8)
		_add_cylinder(root, "BottleNeck_%d" % bottle_index, Vector3(bottle_x, 3.9, -4.88), 0.08, 0.22, bottle_color, 8)
	_add_table(root, Vector3(-3.0, 0.0, 1.3), 0)
	_add_table(root, Vector3(3.05, 0.0, 1.5), 1)
	_add_table(root, Vector3(0.0, 0.0, 3.3), 2)
	_add_fireplace(root, Vector3(4.55, 0.0, -3.45))
	_add_innkeeper(root, Vector3(0.0, 0.0, -3.9))
	_add_adventurer(root, Vector3(-1.25, 0.0, 0.05), Color8(75, 104, 131), Color8(151, 81, 54), 2.2)
	_add_tavern_lantern(root, Vector3(-3.2, 4.25, -0.2))
	_add_tavern_lantern(root, Vector3(3.0, 4.25, -0.2))
	return root

func _add_table(parent: Node3D, center: Vector3, index: int) -> void:
	_add_box(parent, "TavernTable_%d" % index, center + Vector3(0.0, 0.94, 0.0), Vector3(2.5, 0.22, 1.5), Color8(148, 99, 57))
	for x_offset in [-0.95, 0.95]:
		for z_offset in [-0.5, 0.5]:
			_add_box(parent, "TavernTableLeg_%d" % index, center + Vector3(x_offset, 0.43, z_offset), Vector3(0.16, 0.95, 0.16), WOOD_DARK)
	_add_box(parent, "TavernBench_%d" % index, center + Vector3(0.0, 0.48, 1.3), Vector3(2.2, 0.22, 0.42), WOOD_DARK)
	_add_box(parent, "TavernBenchLeg_%d" % index, center + Vector3(0.0, 0.22, 1.3), Vector3(1.8, 0.48, 0.12), WOOD)
	_add_cylinder(parent, "AleMug_%d" % index, center + Vector3(-0.45, 1.25, 0.0), 0.18, 0.32, Color8(191, 147, 72), 8)

func _add_fireplace(parent: Node3D, center: Vector3) -> void:
	_add_box(parent, "HearthStone", center + Vector3(0.0, 1.2, 0.0), Vector3(2.5, 2.4, 1.0), STONE_DARK)
	_add_box(parent, "HearthOpening", center + Vector3(0.0, 0.85, 0.55), Vector3(1.35, 1.35, 0.12), Color8(35, 28, 25))
	var flame := _add_sphere(parent, "TavernHearthFlame", center + Vector3(0.0, 0.95, 0.72), Vector3(0.58, 0.72, 0.24), WARM_LIGHT, Color8(255, 103, 38))
	_flame_meshes.append(flame)
	var light := OmniLight3D.new()
	light.name = "TavernHearthLight"
	light.position = center + Vector3(0.0, 1.45, 1.2)
	light.light_color = Color8(255, 143, 71)
	light.light_energy = 1.35
	light.omni_range = 7.0
	parent.add_child(light)
	_flame_lights.append(light)
	_add_box(parent, "HearthMantle", center + Vector3(0.0, 2.55, 0.08), Vector3(3.0, 0.3, 1.35), Color8(175, 136, 91))

func _add_innkeeper(parent: Node3D, position: Vector3) -> void:
	var body := Node3D.new()
	body.name = "Innkeeper"
	body.position = position
	parent.add_child(body)
	_add_box(body, "InnkeeperTunic", Vector3(0.0, 0.95, 0.0), Vector3(0.78, 1.2, 0.56), Color8(113, 83, 59))
	_add_sphere(body, "InnkeeperHead", Vector3(0.0, 1.78, 0.0), Vector3(0.44, 0.48, 0.42), Color8(216, 180, 144))
	_add_cylinder(body, "InnkeeperHair", Vector3(0.0, 2.05, 0.0), 0.42, 0.2, Color8(90, 55, 39), 10)
	_add_box(body, "InnkeeperApron", Vector3(0.0, 0.86, 0.31), Vector3(0.62, 0.78, 0.12), Color8(211, 185, 137))
	_add_box(body, "InnkeeperLeftArm", Vector3(-0.48, 1.0, 0.08), Vector3(0.2, 0.84, 0.24), Color8(113, 83, 59))
	_add_box(body, "InnkeeperRightArm", Vector3(0.48, 1.0, 0.08), Vector3(0.2, 0.84, 0.24), Color8(113, 83, 59))

func _add_tavern_lantern(parent: Node3D, position: Vector3) -> void:
	_add_box(parent, "TavernLanternFrame", position, Vector3(0.52, 0.48, 0.5), WOOD_DARK)
	_add_sphere(parent, "TavernLanternGlow", position, Vector3(0.2, 0.25, 0.2), WARM_LIGHT, Color8(255, 172, 79))
	var light := OmniLight3D.new()
	light.name = "TavernLanternLight"
	light.position = position
	light.light_color = Color8(255, 183, 105)
	light.light_energy = 0.48
	light.omni_range = 5.0
	parent.add_child(light)

func _add_box(parent: Node3D, node_name: String, position: Vector3, dimensions: Vector3, color: Color, rotation: Vector3 = Vector3.ZERO, emission: Color = Color.TRANSPARENT) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var box := BoxMesh.new()
	box.size = dimensions
	mesh_instance.mesh = box
	mesh_instance.position = position
	mesh_instance.rotation = rotation
	mesh_instance.material_override = _material(color, 0.88, emission)
	parent.add_child(mesh_instance)
	return mesh_instance

func _add_cylinder(parent: Node3D, node_name: String, position: Vector3, radius: float, height: float, color: Color, radial_segments: int = 12, emission: Color = Color.TRANSPARENT) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = radial_segments
	mesh_instance.mesh = cylinder
	mesh_instance.position = position
	mesh_instance.material_override = _material(color, 0.78, emission)
	parent.add_child(mesh_instance)
	return mesh_instance

func _add_sphere(parent: Node3D, node_name: String, position: Vector3, dimensions: Vector3, color: Color, emission: Color = Color.TRANSPARENT) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 12
	sphere.rings = 8
	mesh_instance.mesh = sphere
	mesh_instance.position = position
	mesh_instance.scale = dimensions
	mesh_instance.material_override = _material(color, 0.86, emission)
	parent.add_child(mesh_instance)
	return mesh_instance

func _material(color: Color, roughness: float = 0.86, emission: Color = Color.TRANSPARENT) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	if emission.a > 0.0:
		material.emission_enabled = true
		material.emission = emission
		material.emission_energy_multiplier = 1.25
	return material

func get_time_of_day() -> String:
	return DAY_PHASES[_phase_index]

func _flame_base_energy() -> float:
	return 2.1 if DAY_PHASES[_phase_index] == "night" else 1.55 if DAY_PHASES[_phase_index] == "evening" else 1.0

## Morning/day/evening/night: sun angle+color, sky, ambient; torches
## and lanterns take over at night. Tavern interior keeps warm light.
func apply_time_of_day(phase: String) -> void:
	var index := DAY_PHASES.find(phase)
	if index < 0:
		return
	_phase_index = index
	if _sun == null or _environment == null:
		return
	match phase:
		"morning":
			_sun.rotation_degrees = Vector3(-32.0, -58.0, 0.0)
			_sun.light_color = Color8(255, 205, 160)
			_sun.light_energy = 0.95
			_environment.background_color = Color8(96, 116, 132)
			_environment.ambient_light_color = Color8(168, 172, 164)
			_environment.ambient_light_energy = 0.62
		"day":
			_sun.rotation_degrees = Vector3(-56.0, -24.0, 0.0)
			_sun.light_color = Color8(255, 240, 214)
			_sun.light_energy = 1.25
			_environment.background_color = Color8(92, 128, 152)
			_environment.ambient_light_color = Color8(178, 188, 190)
			_environment.ambient_light_energy = 0.78
		"evening":
			_sun.rotation_degrees = Vector3(-24.0, 42.0, 0.0)
			_sun.light_color = Color8(255, 168, 96)
			_sun.light_energy = 0.85
			_environment.background_color = Color8(74, 62, 78)
			_environment.ambient_light_color = Color8(150, 128, 118)
			_environment.ambient_light_energy = 0.52
		"night":
			_sun.rotation_degrees = Vector3(-44.0, 18.0, 0.0)
			_sun.light_color = Color8(140, 164, 210)
			_sun.light_energy = 0.32
			_environment.background_color = Color8(16, 22, 38)
			_environment.ambient_light_color = Color8(92, 104, 132)
			_environment.ambient_light_energy = 0.34

func _build_hotspot_visuals() -> void:
	_hover_ring = _add_cylinder(self, "HotspotGlow", Vector3.ZERO, 1.0, 0.06, Color(0.95, 0.76, 0.28, 0.35), 40, Color8(255, 196, 64))
	_hover_ring.visible = false
	_hover_label = Label3D.new()
	_hover_label.name = "HotspotLabel"
	_hover_label.font_size = 64
	_hover_label.pixel_size = 0.011
	_hover_label.outline_size = 10
	_hover_label.modulate = Color8(255, 224, 150)
	_hover_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hover_label.visible = false
	add_child(_hover_label)
	# Tavern door ajar with warm light spilling out on hover.
	_door_glow = _add_box(self, "TavernDoorGlow", Vector3(0.0, 1.42, -4.78), Vector3(1.05, 2.3, 0.06), WARM_LIGHT, Vector3.ZERO, Color8(255, 176, 85))
	_door_glow.visible = false

## Nearest building hotspot under a ground point (pure, testable).
static func hotspot_at(ground_point: Vector3) -> String:
	var best := ""
	var best_distance := INF
	for hotspot in HOTSPOTS:
		var center: Vector3 = hotspot.center
		var distance := Vector2(ground_point.x - center.x, ground_point.z - center.z).length()
		if distance <= float(hotspot.radius) and distance < best_distance:
			best = str(hotspot.id)
			best_distance = distance
	return best

func set_hover_hotspot(hotspot_id: String) -> void:
	_hover_hotspot = hotspot_id
	if _hover_ring == null:
		return
	_hover_ring.visible = not hotspot_id.is_empty() and current_location == PLAZA
	_hover_label.visible = _hover_ring.visible
	_door_glow.visible = hotspot_id == "tavern" and current_location == PLAZA
	if hotspot_id.is_empty():
		return
	for hotspot in HOTSPOTS:
		if str(hotspot.id) == hotspot_id:
			var center: Vector3 = hotspot.center
			_hover_ring.position = Vector3(center.x, 0.16, center.z)
			var ring_scale := float(hotspot.radius)
			_hover_ring.scale = Vector3(ring_scale, 1.0, ring_scale)
			_hover_label.position = Vector3(center.x, float(hotspot.label_y), center.z)
			_hover_label.text = tr({"tavern": "ui.town.hotspot.tavern", "market": "ui.town.hotspot.market", "smithy": "ui.town.hotspot.smithy", "gate": "ui.town.hotspot.gate"}.get(hotspot_id, "ui.town.hotspot.tavern"))

func _unhandled_input(event: InputEvent) -> void:
	if current_location != PLAZA or not is_inside_tree() or _camera == null:
		return
	var screen_position := Vector2.ZERO
	var clicked := false
	if event is InputEventMouseMotion:
		screen_position = (event as InputEventMouseMotion).position
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		screen_position = (event as InputEventMouseButton).position
		clicked = true
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		screen_position = (event as InputEventScreenTouch).position
		clicked = true
	else:
		return
	var from := _camera.project_ray_origin(screen_position)
	var direction := _camera.project_ray_normal(screen_position)
	if absf(direction.y) < 0.0001:
		return
	var ground := from + direction * (-from.y / direction.y)
	var hotspot_id := hotspot_at(ground)
	set_hover_hotspot(hotspot_id)
	if clicked and not hotspot_id.is_empty():
		hotspot_activated.emit(hotspot_id)
