extends Node3D

signal location_changed(location_id: String)
signal hotspot_activated(hotspot_id: String)

const PLAZA := "plaza"
const TAVERN := "tavern"

const GRASS := Color8(56, 86, 52)
const STONE := Color8(130, 119, 98)
const STONE_DARK := Color8(76, 73, 67)
const PLASTER := Color8(198, 172, 132)
const WOOD := Color8(106, 67, 43)
const WOOD_DARK := Color8(67, 43, 31)
const ROOF := Color8(94, 43, 37)
const ROOF_LIGHT := Color8(160, 76, 55)
const BRASS := Color8(196, 151, 69)
const WATER := Color8(52, 116, 142)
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
## radius = ground-disc fallback; half/height = building volume the
## picking ray tests first, so tapping a roof or tower at the closer
## camera still lands on that building (nearest volume wins, which
## keeps the tavern in front of the gate arch behind it).
const HOTSPOTS := [
	{"id": "tavern", "center": Vector3(0.0, 0.0, -8.0), "radius": 4.6, "label_y": 7.9, "half": Vector3(4.35, 3.4, 3.1)},
	{"id": "market", "center": Vector3(-8.0, 0.0, -2.7), "radius": 3.1, "label_y": 4.6, "half": Vector3(2.5, 1.9, 1.5)},
	{"id": "smithy", "center": Vector3(8.0, 0.0, -4.3), "radius": 3.3, "label_y": 6.2, "half": Vector3(3.0, 2.7, 2.6)},
	{"id": "gate", "center": Vector3(0.0, 0.0, -15.0), "radius": 5.2, "label_y": 9.3, "half": Vector3(8.6, 4.4, 1.7)},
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
## Chunk 3 closer frame: sky gradient, stars/moon, warm windows and
## lantern lights that take over at night, a horse-cart crossing the
## foreground and chimney smoke.
var _sky_material: ProceduralSkyMaterial
var _star_root: Node3D
var _moon: MeshInstance3D
var _window_glasses: Array[MeshInstance3D] = []
var _lantern_lights: Array[OmniLight3D] = []
var _lantern_glows: Array[MeshInstance3D] = []
var _cart: Node3D
var _cart_wheels: Array[Node3D] = []
var _cart_horse: Node3D
var _smoke_puffs: Array[MeshInstance3D] = []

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
	for index in _lantern_lights.size():
		if is_instance_valid(_lantern_lights[index]):
			_lantern_lights[index].light_energy = _lantern_base_energy() + sin(_clock * 3.7 + float(index) * 2.1) * 0.12
	if is_instance_valid(_cart):
		# Horse-cart crosses the foreground plaza and turns around.
		var span := 13.5
		var cycle := fposmod(0.3 + _clock * 0.055, 2.0)
		var forward := cycle < 1.0
		var t := cycle if forward else 2.0 - cycle
		_cart.position.x = lerpf(-span, span, t)
		_cart.rotation.y = 0.0 if forward else PI
		if is_instance_valid(_cart_horse):
			_cart_horse.position.y = absf(sin(_clock * 5.2)) * 0.07
			_cart_horse.rotation.z = sin(_clock * 5.2) * 0.03
		for wheel in _cart_wheels:
			if is_instance_valid(wheel):
				wheel.rotation.z -= delta * (2.6 if forward else -2.6)
	for index in _smoke_puffs.size():
		var puff := _smoke_puffs[index]
		if is_instance_valid(puff):
			var rise := fposmod(_clock * 0.14 + float(index) / float(maxi(_smoke_puffs.size(), 1)), 1.0)
			puff.position = Vector3(2.9 + rise * 1.6, 8.15 + rise * 2.6, -9.6)
			var puff_scale := 0.45 + rise * 1.15
			puff.scale = Vector3(puff_scale, puff_scale * 0.72, puff_scale)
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
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_material = ProceduralSkyMaterial.new()
	_sky_material.sky_curve = 0.09
	_sky_material.ground_curve = 0.06
	_sky_material.sun_angle_max = 24.0
	sky.sky_material = _sky_material
	environment.sky = sky
	environment.background_color = Color8(32, 43, 55)
	_build_stars_and_moon()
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
		# Closer, lower frame: the old-stone buildings fill the view,
		# fountain and cart cross the foreground, gate towers peek
		# past the tavern roof.
		_camera.fov = 58.0 if viewport_aspect < 1.1 else 46.0
		_camera.position = Vector3(0.0, 7.3, 13.1) if viewport_aspect >= 1.1 else Vector3(0.0, 11.4, 21.6)
		_camera.look_at(Vector3(0.0, 1.9, -3.6) if viewport_aspect >= 1.1 else Vector3(0.0, 1.3, -2.6), Vector3.UP)

func _build_plaza() -> Node3D:
	var root := Node3D.new()
	root.name = "PlazaScene"
	_add_box(root, "Meadow", Vector3(0.0, -0.2, -8.0), Vector3(72.0, 0.35, 56.0), GRASS)
	_add_horizon(root)
	_add_box(root, "OldStoneRoad", Vector3(0.0, 0.02, 3.0), Vector3(5.2, 0.12, 24.0), Color8(111, 99, 79))
	_add_box(root, "SquarePaving", Vector3(0.0, 0.07, 0.5), Vector3(13.0, 0.16, 10.0), Color8(142, 129, 105))
	_add_box(root, "RoadInlay", Vector3(0.0, 0.11, 3.0), Vector3(0.28, 0.025, 23.0), Color8(174, 151, 112))
	_add_plaza_stones(root)
	_add_fountain(root)
	_add_house(root, "ThreeAxesTavern", Vector3(0.0, 0.0, -8.0), 8.5, 5.0, 6.0, PLASTER, ROOF)
	_add_tavern_sign(root, Vector3(0.0, 3.0, -4.88))
	_add_market_stall(root, Vector3(-8.0, 0.0, -2.7))
	_add_smithy(root, Vector3(8.0, 0.0, -4.3))
	_add_gate(root, Vector3(0.0, 0.0, -15.0))
	_add_lantern(root, Vector3(-5.8, 0.0, 4.0))
	_add_lantern(root, Vector3(5.8, 0.0, 4.0))
	_add_lantern(root, Vector3(-4.4, 0.0, -4.6))
	_add_lantern(root, Vector3(4.4, 0.0, -4.6))
	_add_hooded_statue(root, Vector3(-3.9, 0.0, -1.4))
	_add_bare_tree(root, Vector3(-8.7, 0.0, 5.4), 0.9)
	_add_bare_tree(root, Vector3(8.9, 0.0, 5.0), 0.8)
	_add_bare_tree(root, Vector3(-11.5, 0.0, -6.0), 1.3)
	_add_horse_cart(root)
	_add_chimney_smoke(root)
	_add_tree(root, Vector3(-12.0, 0.0, -8.0), Color8(67, 109, 70))
	_add_tree(root, Vector3(12.0, 0.0, -12.0), Color8(77, 117, 73))
	_add_tree(root, Vector3(-12.0, 0.0, 3.0), Color8(80, 119, 69))
	_add_tree(root, Vector3(12.5, 0.0, 4.0), Color8(58, 104, 67))
	_add_adventurer(root, Vector3(-3.1, 0.0, 1.1), Color8(52, 100, 132), Color8(184, 145, 89), 0.2)
	_add_adventurer(root, Vector3(3.4, 0.0, 0.9), Color8(129, 63, 54), Color8(189, 170, 120), 1.6)
	return root

## Distant hills and a pine line so the sky meets land, not a band.
func _add_horizon(parent: Node3D) -> void:
	for hill_data in [[-19.0, -30.0, 17.0, 5.2], [16.0, -33.0, 21.0, 6.4], [-2.0, -38.0, 26.0, 7.5]]:
		_add_sphere(parent, "DistantHill", Vector3(float(hill_data[0]), -1.2, float(hill_data[1])), Vector3(float(hill_data[2]), float(hill_data[3]), 9.0), Color8(44, 68, 50))
	var rng := RandomNumberGenerator.new()
	rng.seed = 918
	for pine_index in range(26):
		var pine_x := -30.0 + float(pine_index) * 2.45 + rng.randf_range(-0.7, 0.7)
		if absf(pine_x) < 9.5:
			continue
		var pine_z := rng.randf_range(-24.0, -19.0)
		var pine_h := rng.randf_range(3.4, 5.6)
		_add_cylinder(parent, "HorizonPineTrunk", Vector3(pine_x, 0.7, pine_z), 0.16, 1.4, WOOD_DARK, 7)
		_add_cone(parent, "HorizonPine", Vector3(pine_x, 1.2 + pine_h * 0.5, pine_z), pine_h * 0.34, pine_h, Color8(36, 64, 44))

func _add_plaza_stones(parent: Node3D) -> void:
	# Irregular rounded cobbles: jittered grid of flattened spheres
	# in worn greys, denser and chunkier than the old paving slabs.
	var rng := RandomNumberGenerator.new()
	rng.seed = 177
	var shades := [Color8(128, 117, 98), Color8(112, 102, 86), Color8(140, 127, 105), Color8(100, 93, 80), Color8(121, 108, 88)]
	var index := 0
	var row := 0
	var z := -4.4
	while z < 5.6:
		var x := -6.4 + (0.42 if row % 2 == 0 else 0.0)
		while x < 6.6:
			var jitter_x := x + rng.randf_range(-0.14, 0.14)
			var jitter_z := z + rng.randf_range(-0.12, 0.12)
			if Vector2(jitter_x, jitter_z - 0.5).length() > 2.45:
				var cobble := _add_sphere(parent, "Cobble_%03d" % index, Vector3(jitter_x, 0.13, jitter_z), Vector3(rng.randf_range(0.62, 0.95), 0.24, rng.randf_range(0.52, 0.82)), shades[index % shades.size()])
				cobble.rotation.y = rng.randf_range(-0.5, 0.5)
				index += 1
			x += 0.86
		z += 0.74
		row += 1
	# Road cobbles running toward the gate and into the foreground.
	for road_index in 42:
		var road_x := rng.randf_range(-2.3, 2.3)
		var road_z := rng.randf_range(-13.5, -4.8)
		var road_cobble := _add_sphere(parent, "RoadCobble_%02d" % road_index, Vector3(road_x, 0.1, road_z), Vector3(rng.randf_range(0.6, 1.0), 0.22, rng.randf_range(0.5, 0.85)), shades[road_index % shades.size()])
		road_cobble.rotation.y = rng.randf_range(-0.5, 0.5)
	for fore_index in 36:
		var fore_cobble := _add_sphere(parent, "ForeCobble_%02d" % fore_index, Vector3(rng.randf_range(-2.35, 2.35), 0.1, rng.randf_range(5.7, 11.5)), Vector3(rng.randf_range(0.62, 1.05), 0.22, rng.randf_range(0.52, 0.88)), shades[fore_index % shades.size()])
		fore_cobble.rotation.y = rng.randf_range(-0.5, 0.5)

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
	# Chunky old-stone ground floor: big blocks with dark seams.
	_add_stone_courses(parent, house_name + "Stone", Vector3(center.x, 0.0, front_z + 0.03), width - 0.15, 0.42, 3, 1.18)
	_add_box(parent, house_name + "FrontBeam", Vector3(center.x, 2.32, front_z), Vector3(width + 0.06, 0.3, 0.2), WOOD_DARK)
	_add_box(parent, house_name + "TopBeam", Vector3(center.x, height + 0.22, front_z), Vector3(width + 0.06, 0.28, 0.2), WOOD_DARK)
	# Timber studs and diagonal braces on the plaster upper floor.
	for stud in range(-3, 4):
		if stud == 0:
			continue
		_add_box(parent, house_name + "Stud_%d" % stud, Vector3(center.x + float(stud) * width * 0.135, height * 0.68, front_z + 0.02), Vector3(0.17, height * 0.52, 0.16), WOOD)
	for brace_side in [-1.0, 1.0]:
		var brace := _add_box(parent, house_name + "Brace_" + str(brace_side), Vector3(center.x + brace_side * width * 0.36, height * 0.66, front_z + 0.03), Vector3(0.16, height * 0.5, 0.15), WOOD)
		brace.rotation.z = brace_side * 0.62
	_add_box(parent, house_name + "LeftBeam", Vector3(center.x - width * 0.5 + 0.12, height * 0.54, front_z + 0.02), Vector3(0.2, height * 0.82, 0.2), WOOD)
	_add_box(parent, house_name + "RightBeam", Vector3(center.x + width * 0.5 - 0.12, height * 0.54, front_z + 0.02), Vector3(0.2, height * 0.82, 0.2), WOOD)
	# Gable prism fills the triangle under the roof; slopes rise to
	# the ridge (left slope up to the right, right slope mirrored).
	var gable := MeshInstance3D.new()
	gable.name = house_name + "Gable"
	var prism := PrismMesh.new()
	prism.size = Vector3(width - 0.1, 2.05, depth - 0.1)
	gable.mesh = prism
	gable.position = Vector3(center.x, height + 1.32, center.z)
	gable.material_override = _material(wall_color.darkened(0.05), 0.9)
	parent.add_child(gable)
	_add_box(parent, house_name + "RoofLeft", Vector3(center.x - width * 0.25, height + 1.0, center.z), Vector3(width * 0.63, 0.36, depth + 0.8), roof_color, Vector3(0.0, 0.0, 0.58))
	_add_box(parent, house_name + "RoofRight", Vector3(center.x + width * 0.25, height + 1.0, center.z), Vector3(width * 0.63, 0.36, depth + 0.8), roof_color.lightened(0.07), Vector3(0.0, 0.0, -0.58))
	_add_box(parent, house_name + "Ridge", Vector3(center.x, height + 2.42, center.z), Vector3(0.36, 0.36, depth + 0.95), WOOD_DARK)
	# Roof tile rows stepping down both slopes.
	_add_roof_tiles(parent, house_name, center, width, height, depth, roof_color)
	# Stone chimney (smoke puffs animate above the tavern one).
	_add_box(parent, house_name + "Chimney", Vector3(center.x + width * 0.34, height + 1.85, center.z - depth * 0.22), Vector3(0.95, 2.3, 0.95), STONE_DARK)
	_add_box(parent, house_name + "ChimneyCap", Vector3(center.x + width * 0.34, height + 3.05, center.z - depth * 0.22), Vector3(1.25, 0.26, 1.25), STONE)
	_add_box(parent, house_name + "Door", Vector3(center.x, 1.42, front_z + 0.08), Vector3(1.18, 2.38, 0.14), WOOD_DARK)
	_add_box(parent, house_name + "DoorPanel", Vector3(center.x, 1.36, front_z + 0.17), Vector3(0.86, 1.94, 0.06), WOOD)
	_add_sphere(parent, house_name + "DoorKnob", Vector3(center.x + 0.28, 1.36, front_z + 0.23), Vector3(0.09, 0.09, 0.09), BRASS)
	for side in [-1.0, 1.0]:
		var window_x: float = center.x + float(side) * width * 0.3
		_add_box(parent, house_name + "WindowFrame_" + str(side), Vector3(window_x, 2.55, front_z + 0.08), Vector3(1.05, 1.12, 0.14), WOOD_DARK)
		var glass := _add_box(parent, house_name + "WindowGlass_" + str(side), Vector3(window_x, 2.55, front_z + 0.17), Vector3(0.78, 0.82, 0.05), Color8(82, 143, 158), Vector3.ZERO, Color8(24, 56, 72))
		_window_glasses.append(glass)
		_add_box(parent, house_name + "WindowMullion_" + str(side), Vector3(window_x, 2.55, front_z + 0.21), Vector3(0.09, 0.9, 0.06), WOOD)
		_add_box(parent, house_name + "WindowSill_" + str(side), Vector3(window_x, 1.92, front_z + 0.14), Vector3(1.25, 0.14, 0.3), STONE)
		for shutter_side in [-1.0, 1.0]:
			_add_box(parent, house_name + "Shutter_" + str(side) + "_" + str(shutter_side), Vector3(window_x + shutter_side * 0.72, 2.55, front_z + 0.1), Vector3(0.34, 1.05, 0.08), Color8(74, 96, 66))

	# Small gable window, warm at night like the rest.
	_add_box(parent, house_name + "GableFrame", Vector3(center.x, height + 0.95, front_z + 0.05), Vector3(0.72, 0.82, 0.14), WOOD_DARK)
	var gable_glass := _add_box(parent, house_name + "GableGlass", Vector3(center.x, height + 0.95, front_z + 0.14), Vector3(0.5, 0.6, 0.05), Color8(82, 143, 158), Vector3.ZERO, Color8(24, 56, 72))
	_window_glasses.append(gable_glass)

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
	var canopy := _add_box(parent, "MarketCanopy", center + Vector3(0.0, 3.42, -0.25), Vector3(4.6, 0.2, 2.6), Color8(165, 63, 51))
	canopy.rotation.x = 0.16
	for stripe in range(5):
		var stripe_x := -1.75 + float(stripe) * 0.88
		var stripe_box := _add_box(parent, "CanopyStripe_%d" % stripe, center + Vector3(stripe_x, 3.56, -0.25), Vector3(0.3, 0.1, 2.58), Color8(231, 205, 157))
		stripe_box.rotation.x = 0.16
	for offset in [-1.3, 0.0, 1.2]:
		_add_sphere(parent, "MarketProduce_" + str(offset), center + Vector3(offset, 1.46, 0.55), Vector3(0.35, 0.25, 0.3), Color8(193, 119, 45) if offset < 0.0 else Color8(131, 157, 67))
	_add_crate(parent, center + Vector3(-2.5, 0.0, 1.15), 0.85)
	_add_crate(parent, center + Vector3(-2.45, 0.82, 1.1), 0.7)
	_add_barrel(parent, center + Vector3(2.55, 0.0, 1.05))
	_add_sphere(parent, "MarketSack", center + Vector3(1.85, 0.42, 1.35), Vector3(0.72, 0.85, 0.66), Color8(168, 143, 104))
	_add_sphere(parent, "MarketSackTop", center + Vector3(1.85, 0.92, 1.35), Vector3(0.34, 0.3, 0.32), Color8(146, 122, 88))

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
	_add_stone_courses(parent, "SmithyStone", Vector3(center.x, 0.0, center.z + 2.34), 5.0, 0.36, 4, 1.05)
	_add_box(parent, "SmithyFrontBeam", center + Vector3(0.0, 3.32, 2.34), Vector3(5.35, 0.3, 0.2), WOOD_DARK)
	for stud_x in [-2.35, -1.2, 1.2, 2.35]:
		_add_box(parent, "SmithyStud_" + str(stud_x), center + Vector3(stud_x, 2.35, 2.35), Vector3(0.18, 2.0, 0.16), WOOD)
	# Tile rows on the shallow smithy roof.
	for tile_row in range(5):
		var tile_z := -2.1 + float(tile_row) * 1.05
		_add_box(parent, "SmithyTileRow_%d" % tile_row, center + Vector3(0.0, 4.02 - float(tile_row) * 0.045, tile_z), Vector3(5.85, 0.13, 0.62), ROOF.lightened(0.05 * float(tile_row % 2)), Vector3(0.0, 0.0, -0.04))
	# Warm window beside the door.
	_add_box(parent, "SmithyWindowFrame", center + Vector3(-1.75, 2.45, 2.36), Vector3(0.95, 1.0, 0.14), WOOD_DARK)
	var smithy_glass := _add_box(parent, "SmithyWindowGlass", center + Vector3(-1.75, 2.45, 2.45), Vector3(0.7, 0.76, 0.05), Color8(82, 143, 158), Vector3.ZERO, Color8(24, 56, 72))
	_window_glasses.append(smithy_glass)
	# Anvil, quench barrel and crates out front.
	_add_box(parent, "AnvilBase", center + Vector3(-2.15, 0.3, 3.15), Vector3(0.85, 0.6, 0.7), WOOD_DARK)
	_add_box(parent, "AnvilTop", center + Vector3(-2.15, 0.78, 3.15), Vector3(1.25, 0.34, 0.45), Color8(92, 96, 104))
	_add_cone(parent, "AnvilHorn", center + Vector3(-1.35, 0.78, 3.15), 0.2, 0.55, Color8(92, 96, 104), Vector3(0.0, 0.0, -PI * 0.5))
	_add_barrel(parent, center + Vector3(2.7, 0.0, 3.0))
	_add_crate(parent, center + Vector3(-3.15, 0.0, 2.5), 0.8)

func _add_gate(parent: Node3D, center: Vector3) -> void:
	# Tall towers flank the tavern roofline in the closer frame.
	_add_box(parent, "GateLeftTower", center + Vector3(-6.8, 4.1, 0.0), Vector3(3.4, 8.2, 2.8), STONE_DARK)
	_add_box(parent, "GateRightTower", center + Vector3(6.8, 4.1, 0.0), Vector3(3.4, 8.2, 2.8), STONE_DARK)
	for tower_side in [-6.8, 6.8]:
		_add_cone(parent, "GateTowerRoof", center + Vector3(tower_side, 9.15, 0.0), 2.45, 1.9, ROOF)
		_add_box(parent, "GateTowerWindow", center + Vector3(tower_side, 6.7, 1.46), Vector3(0.62, 0.95, 0.12), Color8(40, 44, 52))
		var tower_glass := _add_box(parent, "GateTowerGlass", center + Vector3(tower_side, 6.7, 1.54), Vector3(0.42, 0.72, 0.06), Color8(82, 143, 158), Vector3.ZERO, Color8(24, 56, 72))
		_window_glasses.append(tower_glass)
	_add_box(parent, "GateArch", center + Vector3(0.0, 6.3, 0.0), Vector3(11.0, 1.9, 3.0), STONE)
	_add_box(parent, "GateWallLeft", center + Vector3(-3.6, 2.7, 0.0), Vector3(3.4, 5.4, 2.6), STONE_DARK)
	_add_box(parent, "GateWallRight", center + Vector3(3.6, 2.7, 0.0), Vector3(3.4, 5.4, 2.6), STONE_DARK)
	_add_box(parent, "GateOpening", center + Vector3(0.0, 2.6, 1.36), Vector3(3.9, 5.2, 0.25), Color8(26, 32, 42))
	for index in 5:
		_add_box(parent, "GateBar_%d" % index, center + Vector3(-1.4 + float(index) * 0.7, 2.6, 1.56), Vector3(0.1, 4.6, 0.1), WOOD_DARK)
	# Big tower blocks and a lighter arch band.
	_add_stone_courses(parent, "GateLeftStone", Vector3(center.x - 6.8, 0.0, center.z + 1.44), 3.25, 0.1, 11, 1.55)
	_add_stone_courses(parent, "GateRightStone", Vector3(center.x + 6.8, 0.0, center.z + 1.44), 3.25, 0.1, 11, 1.55)
	for voussoir in range(7):
		var angle := lerpf(-0.95, 0.95, float(voussoir) / 6.0)
		var arch_block := _add_box(parent, "GateVoussoir_%d" % voussoir, center + Vector3(sin(angle) * 2.5, 4.35 + cos(angle) * 1.3, 1.58), Vector3(0.72, 0.95, 0.3), Color8(168, 152, 124))
		arch_block.rotation.z = -angle
	# Torch brackets flanking the arch.
	for torch_side in [-1.0, 1.0]:
		_add_box(parent, "GateTorchBracket_" + str(torch_side), center + Vector3(torch_side * 2.45, 3.1, 1.62), Vector3(0.14, 0.7, 0.14), WOOD_DARK)
		var torch_flame := _add_sphere(parent, "GateTorchFlame_" + str(torch_side), center + Vector3(torch_side * 2.45, 3.65, 1.66), Vector3(0.24, 0.42, 0.24), WARM_LIGHT, Color8(255, 150, 60))
		_flame_meshes.append(torch_flame)
		var torch_light := OmniLight3D.new()
		torch_light.name = "GateTorchLight"
		torch_light.position = center + Vector3(torch_side * 2.45, 3.7, 2.1)
		torch_light.light_color = Color8(255, 160, 80)
		torch_light.light_energy = 1.0
		torch_light.omni_range = 6.0
		parent.add_child(torch_light)
		_flame_lights.append(torch_light)

func _add_lantern(parent: Node3D, position: Vector3) -> void:
	_add_cylinder(parent, "LanternPost", position + Vector3(0.0, 1.45, 0.0), 0.11, 2.9, WOOD_DARK, 8)
	_add_box(parent, "LanternBase", position + Vector3(0.0, 0.22, 0.0), Vector3(0.55, 0.44, 0.55), STONE_DARK)
	_add_box(parent, "LanternArm", position + Vector3(0.42, 2.7, 0.0), Vector3(0.9, 0.12, 0.12), WOOD_DARK)
	_add_box(parent, "LanternHousing", position + Vector3(0.78, 2.35, 0.0), Vector3(0.48, 0.6, 0.48), Color8(61, 48, 35))
	_add_cone(parent, "LanternCap", position + Vector3(0.78, 2.82, 0.0), 0.42, 0.34, WOOD_DARK)
	var glow := _add_sphere(parent, "LanternGlow", position + Vector3(0.78, 2.36, 0.02), Vector3(0.24, 0.32, 0.24), WARM_LIGHT, Color8(255, 177, 82))
	_lantern_glows.append(glow)
	var light := OmniLight3D.new()
	light.name = "PlazaLanternLight"
	light.position = position + Vector3(0.78, 2.4, 0.35)
	light.light_color = Color8(255, 178, 96)
	light.light_energy = 0.4
	light.omni_range = 7.5
	parent.add_child(light)
	_lantern_lights.append(light)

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

## --- Chunk 3 detail helpers (procedural, same node style) ---

func _add_cone(parent: Node3D, node_name: String, position: Vector3, radius: float, height: float, color: Color, rotation: Vector3 = Vector3.ZERO, emission: Color = Color.TRANSPARENT) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = radius
	cone.height = height
	cone.radial_segments = 12
	mesh_instance.mesh = cone
	mesh_instance.position = position
	mesh_instance.rotation = rotation
	mesh_instance.material_override = _material(color, 0.86, emission)
	parent.add_child(mesh_instance)
	return mesh_instance

## Rows of big wall blocks with dark seams (the wall behind shows
## through the gaps), alternating shades and offset joints.
func _add_stone_courses(parent: Node3D, prefix: String, base_center: Vector3, width: float, base_y: float, rows: int, block_width: float) -> void:
	var shades := [Color8(138, 126, 104), Color8(122, 111, 92), Color8(150, 136, 112), Color8(112, 103, 88)]
	var block_height := 0.62
	for row in range(rows):
		var y := base_y + block_height * (float(row) + 0.5)
		var offset := block_width * 0.5 if row % 2 == 1 else 0.0
		var x := -width * 0.5 - offset + block_width * 0.5
		var column := 0
		while x < width * 0.5:
			var clipped_width := minf(block_width - 0.09, width * 0.5 - (x - block_width * 0.5) - 0.04)
			if clipped_width > 0.25:
				_add_box(parent, "%s_%d_%d" % [prefix, row, column], Vector3(base_center.x + x, y, base_center.z), Vector3(clipped_width, block_height - 0.09, 0.15), shades[(row * 3 + column) % shades.size()])
			x += block_width
			column += 1

## Tile rows stepping down both roof slopes of a house, laid on
## the slope surface (offset along its normal).
func _add_roof_tiles(parent: Node3D, house_name: String, center: Vector3, width: float, height: float, depth: float, roof_color: Color) -> void:
	var slope := 0.58
	for side in [-1.0, 1.0]:
		var panel_center := Vector2(center.x + side * width * 0.25, height + 1.0)
		var down_slope := Vector2(side * cos(slope), -sin(slope))
		var normal := Vector2(side * sin(slope), cos(slope))
		for row in range(5):
			var along := lerpf(-2.05, 2.05, float(row) / 4.0)
			var tile_pos := panel_center + down_slope * along + normal * 0.26
			var tile := _add_box(parent, "%sTile_%s_%d" % [house_name, str(side), row], Vector3(tile_pos.x, tile_pos.y, center.z), Vector3(0.98, 0.15, depth + 0.92), roof_color.lightened(0.13 * float(row % 2)).darkened(0.1 * float(1 - row % 2)))
			tile.rotation.z = -side * slope

func _add_crate(parent: Node3D, position: Vector3, size: float) -> void:
	_add_box(parent, "Crate", position + Vector3(0.0, size * 0.5, 0.0), Vector3(size, size, size), Color8(150, 112, 70))
	_add_box(parent, "CrateBand", position + Vector3(0.0, size * 0.5, size * 0.51), Vector3(size * 1.02, size * 0.18, 0.05), WOOD_DARK)
	_add_box(parent, "CrateBandTop", position + Vector3(0.0, size * 0.92, size * 0.51), Vector3(size * 1.02, size * 0.14, 0.05), WOOD_DARK)

func _add_barrel(parent: Node3D, position: Vector3) -> void:
	_add_cylinder(parent, "Barrel", position + Vector3(0.0, 0.52, 0.0), 0.42, 1.04, Color8(124, 88, 55), 12)
	_add_cylinder(parent, "BarrelBelly", position + Vector3(0.0, 0.52, 0.0), 0.47, 0.5, Color8(134, 96, 60), 12)
	for band_y in [0.18, 0.86]:
		_add_cylinder(parent, "BarrelBand", position + Vector3(0.0, band_y, 0.0), 0.45, 0.09, Color8(70, 66, 62), 12)

## Hooded stone figure on a plinth by the fountain.
func _add_hooded_statue(parent: Node3D, position: Vector3) -> void:
	var statue := Node3D.new()
	statue.name = "HoodedStatue"
	statue.position = position
	parent.add_child(statue)
	_add_box(statue, "StatuePlinthLow", Vector3(0.0, 0.28, 0.0), Vector3(1.7, 0.56, 1.7), STONE_DARK)
	_add_box(statue, "StatuePlinth", Vector3(0.0, 0.85, 0.0), Vector3(1.25, 0.62, 1.25), STONE)
	var cloak := _add_cone(statue, "StatueCloak", Vector3(0.0, 2.3, 0.0), 0.82, 2.45, Color8(96, 94, 88))
	cloak.scale.z = 0.82
	_add_sphere(statue, "StatueShoulders", Vector3(0.0, 3.38, 0.0), Vector3(1.08, 0.58, 0.8), Color8(102, 100, 94))
	var hood := _add_cone(statue, "StatueHood", Vector3(0.0, 3.95, -0.08), 0.46, 0.95, Color8(88, 86, 80))
	hood.rotation.x = 0.22
	_add_sphere(statue, "StatueFaceShadow", Vector3(0.0, 3.82, 0.2), Vector3(0.36, 0.46, 0.3), Color8(34, 32, 30))
	_add_box(statue, "StatueArm", Vector3(0.52, 2.85, 0.28), Vector3(0.3, 1.05, 0.3), Color8(96, 94, 88), Vector3(0.35, 0.0, -0.25))
	_add_box(statue, "StatueArmLeft", Vector3(-0.5, 2.8, 0.3), Vector3(0.3, 1.0, 0.3), Color8(96, 94, 88), Vector3(0.5, 0.0, 0.3))
	_add_box(statue, "StatueBook", Vector3(-0.42, 2.42, 0.52), Vector3(0.52, 0.68, 0.16), Color8(84, 80, 74), Vector3(-0.3, 0.2, 0.0))
	_add_cylinder(statue, "StatueBelt", Vector3(0.0, 2.62, 0.0), 0.52, 0.16, Color8(78, 76, 70), 14)
	var staff := _add_cylinder(statue, "StatueStaff", Vector3(0.78, 2.35, 0.42), 0.055, 3.1, Color8(88, 84, 78), 8)
	staff.rotation.z = 0.06
	_add_sphere(statue, "StatueStaffOrb", Vector3(0.69, 3.98, 0.42), Vector3(0.2, 0.2, 0.2), Color8(150, 142, 124))

## Bare winter tree: tapered trunk and angled branch cylinders.
func _add_bare_tree(parent: Node3D, position: Vector3, tree_scale: float) -> void:
	var tree := Node3D.new()
	tree.name = "BareTree"
	tree.position = position
	tree.scale = Vector3.ONE * tree_scale
	parent.add_child(tree)
	var bark := Color8(74, 58, 46)
	var trunk := _add_cone(tree, "BareTrunk", Vector3(0.0, 1.55, 0.0), 0.42, 3.1, bark)
	trunk.scale.z = 0.9
	var branches := [
		[Vector3(-0.85, 3.6, 0.0), 0.85, 2.3],
		[Vector3(0.9, 3.85, 0.15), -0.95, 2.5],
		[Vector3(0.15, 4.35, -0.3), -0.25, 2.2],
		[Vector3(-0.55, 4.5, 0.35), 0.55, 1.8],
		[Vector3(0.65, 4.75, -0.2), -0.5, 1.7],
	]
	for branch_data in branches:
		var branch_pos: Vector3 = branch_data[0]
		var branch := _add_cone(tree, "BareBranch", branch_pos, 0.1, float(branch_data[2]), bark)
		branch.rotation.z = float(branch_data[1])
		var twig := _add_cone(tree, "BareTwig", branch_pos + Vector3(-sin(float(branch_data[1])) * 1.15, 1.05, 0.12), 0.045, 1.25, bark)
		twig.rotation.z = float(branch_data[1]) * 1.7

## Horse and cart crossing the foreground (animated in _process).
func _add_horse_cart(parent: Node3D) -> void:
	_cart = Node3D.new()
	_cart.name = "HorseCart"
	_cart.position = Vector3(-13.5, 0.0, 5.5)
	_cart.scale = Vector3.ONE * 0.86
	parent.add_child(_cart)
	# Cart bed, rails, sacks and barrels.
	_add_box(_cart, "CartBed", Vector3(-0.9, 1.05, 0.0), Vector3(2.6, 0.22, 1.55), WOOD)
	for rail_side in [-0.72, 0.72]:
		_add_box(_cart, "CartRail", Vector3(-0.9, 1.62, rail_side), Vector3(2.6, 0.14, 0.1), WOOD_DARK)
		for post_x in [-2.05, -0.9, 0.25]:
			_add_box(_cart, "CartRailPost", Vector3(post_x, 1.35, rail_side), Vector3(0.11, 0.62, 0.11), WOOD_DARK)
	_add_sphere(_cart, "CartSackA", Vector3(-1.55, 1.5, -0.3), Vector3(0.85, 0.72, 0.8), Color8(172, 148, 108))
	_add_sphere(_cart, "CartSackB", Vector3(-0.75, 1.48, 0.35), Vector3(0.78, 0.68, 0.74), Color8(154, 130, 94))
	_add_barrel(_cart, Vector3(0.05, 1.16, -0.32))
	for wheel_side in [-0.85, 0.85]:
		var wheel_pivot := Node3D.new()
		wheel_pivot.name = "CartWheelPivot"
		wheel_pivot.position = Vector3(-1.15, 0.78, wheel_side)
		_cart.add_child(wheel_pivot)
		var wheel := _add_cylinder(wheel_pivot, "CartWheel", Vector3.ZERO, 0.78, 0.14, WOOD_DARK, 14)
		wheel.rotation.x = PI * 0.5
		for spoke_angle in [0.0, PI * 0.5]:
			var spoke := _add_box(wheel_pivot, "CartWheelSpoke", Vector3.ZERO, Vector3(1.42, 0.13, 0.17), WOOD)
			spoke.rotation.z = spoke_angle
		_cart_wheels.append(wheel_pivot)
		var hub := _add_cylinder(_cart, "CartHub", Vector3(-1.15, 0.78, wheel_side * 1.04), 0.2, 0.16, BRASS, 10)
		hub.rotation.x = PI * 0.5
	# Shafts to the horse.
	for shaft_side in [-0.42, 0.42]:
		var shaft := _add_cylinder(_cart, "CartShaft", Vector3(1.15, 1.0, shaft_side), 0.055, 2.1, WOOD_DARK, 8)
		shaft.rotation.z = PI * 0.5
	# Horse.
	_cart_horse = Node3D.new()
	_cart_horse.name = "CartHorse"
	_cart_horse.position = Vector3(2.75, 0.0, 0.0)
	_cart.add_child(_cart_horse)
	var coat := Color8(112, 76, 52)
	_add_sphere(_cart_horse, "HorseBody", Vector3(0.0, 1.55, 0.0), Vector3(2.05, 1.05, 0.92), coat)
	var neck := _add_box(_cart_horse, "HorseNeck", Vector3(1.05, 1.95, 0.0), Vector3(0.95, 0.55, 0.5), coat)
	neck.rotation.z = -0.62
	var head := _add_box(_cart_horse, "HorseHead", Vector3(1.62, 2.28, 0.0), Vector3(0.95, 0.42, 0.44), coat.lightened(0.06))
	head.rotation.z = 0.38
	_add_cone(_cart_horse, "HorseEarA", Vector3(1.32, 2.62, -0.14), 0.09, 0.34, coat)
	_add_cone(_cart_horse, "HorseEarB", Vector3(1.32, 2.62, 0.14), 0.09, 0.34, coat)
	_add_box(_cart_horse, "HorseMane", Vector3(0.82, 2.18, 0.0), Vector3(1.0, 0.62, 0.16), Color8(58, 40, 30), Vector3(0.0, 0.0, -0.62))
	var tail := _add_cone(_cart_horse, "HorseTail", Vector3(-1.12, 1.5, 0.0), 0.2, 1.15, Color8(58, 40, 30))
	tail.rotation.z = PI - 0.35
	for leg_x in [-0.72, 0.72]:
		for leg_z in [-0.3, 0.3]:
			var leg := _add_cylinder(_cart_horse, "HorseLeg", Vector3(leg_x, 0.58, leg_z), 0.13, 1.16, coat.darkened(0.08), 8)
			leg.rotation.z = 0.16 if leg_x > 0.0 else -0.16
	_add_box(_cart_horse, "HorseHarness", Vector3(0.62, 1.6, 0.0), Vector3(0.22, 1.05, 0.98), WOOD_DARK)
	_add_box(_cart_horse, "HorseBlanket", Vector3(-0.25, 2.02, 0.0), Vector3(1.0, 0.18, 0.95), Color8(140, 62, 52))

func _add_chimney_smoke(parent: Node3D) -> void:
	for index in range(6):
		var puff := _add_sphere(parent, "ChimneySmoke_%d" % index, Vector3(2.9, 8.2 + float(index) * 0.45, -9.6), Vector3(0.5, 0.36, 0.5), Color(0.82, 0.84, 0.86, 0.4))
		var smoke_material := puff.material_override as StandardMaterial3D
		smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_smoke_puffs.append(puff)

## Stars (one MultiMesh of small emissive quads on the far dome)
## and a moon; both only show at evening/night.
func _build_stars_and_moon() -> void:
	_star_root = Node3D.new()
	_star_root.name = "NightSky"
	_star_root.visible = false
	add_child(_star_root)
	var star_mesh := QuadMesh.new()
	star_mesh.size = Vector2(0.32, 0.32)
	var star_material := StandardMaterial3D.new()
	star_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_material.albedo_color = Color8(235, 240, 255)
	star_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	star_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	star_mesh.material = star_material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = star_mesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var star_count := 260
	multimesh.instance_count = star_count
	for index in range(star_count):
		var star_pos := Vector3(rng.randf_range(-52.0, 52.0), rng.randf_range(9.0, 42.0), rng.randf_range(-62.0, -44.0))
		var star_scale := rng.randf_range(0.5, 1.7)
		multimesh.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * star_scale), star_pos))
	var stars := MultiMeshInstance3D.new()
	stars.name = "Stars"
	stars.multimesh = multimesh
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_star_root.add_child(stars)
	_moon = _add_sphere(_star_root, "Moon", Vector3(-13.0, 11.6, -46.0), Vector3(2.6, 2.6, 0.6), Color8(232, 236, 242), Color8(200, 208, 226))
	var halo := _add_sphere(_star_root, "MoonHalo", Vector3(-13.0, 11.6, -46.6), Vector3(4.6, 4.6, 0.4), Color(0.75, 0.82, 0.95, 0.16))
	var halo_material := halo.material_override as StandardMaterial3D
	halo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

func _lantern_base_energy() -> float:
	match DAY_PHASES[_phase_index]:
		"night":
			return 2.7
		"evening":
			return 1.6
		"morning":
			return 0.7
		_:
			return 0.35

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
	return 2.7 if DAY_PHASES[_phase_index] == "night" else 1.9 if DAY_PHASES[_phase_index] == "evening" else 1.05

## Morning/day/evening/night: sun angle+color, gradient sky, ambient;
## lanterns, torches and warm windows take over at night under a
## much darker sky with stars. Day is light and pleasant, evening
## muted. Tavern interior keeps its warm light in every phase.
func apply_time_of_day(phase: String) -> void:
	var index := DAY_PHASES.find(phase)
	if index < 0:
		return
	_phase_index = index
	if _sun == null or _environment == null:
		return
	match phase:
		"morning":
			_sun.rotation_degrees = Vector3(-30.0, -56.0, 0.0)
			_sun.light_color = Color8(255, 214, 170)
			_sun.light_energy = 1.05
			_set_sky(Color8(104, 148, 196), Color8(238, 210, 172), Color8(74, 82, 66))
			_environment.ambient_light_color = Color8(182, 186, 176)
			_environment.ambient_light_energy = 0.66
		"day":
			_sun.rotation_degrees = Vector3(-54.0, -24.0, 0.0)
			_sun.light_color = Color8(255, 243, 216)
			_sun.light_energy = 1.28
			_set_sky(Color8(84, 140, 208), Color8(196, 224, 238), Color8(88, 96, 74))
			_environment.ambient_light_color = Color8(196, 210, 218)
			_environment.ambient_light_energy = 0.7
		"evening":
			_sun.rotation_degrees = Vector3(-22.0, 44.0, 0.0)
			_sun.light_color = Color8(255, 172, 104)
			_sun.light_energy = 0.8
			_set_sky(Color8(66, 70, 104), Color8(202, 138, 96), Color8(52, 48, 48))
			_environment.ambient_light_color = Color8(152, 130, 120)
			_environment.ambient_light_energy = 0.5
		"night":
			_sun.rotation_degrees = Vector3(-42.0, 20.0, 0.0)
			_sun.light_color = Color8(126, 150, 198)
			_sun.light_energy = 0.22
			# Deep blue-grey: near-black zenith, slate horizon band.
			_set_sky(Color8(4, 7, 17), Color8(26, 34, 50), Color8(10, 12, 16))
			_environment.ambient_light_color = Color8(72, 84, 112)
			_environment.ambient_light_energy = 0.3
	if is_instance_valid(_star_root):
		_star_root.visible = phase in ["evening", "night"]
	_update_window_glass(phase)
	for light in _lantern_lights:
		if is_instance_valid(light):
			light.light_energy = _lantern_base_energy()
	for glow in _lantern_glows:
		if is_instance_valid(glow):
			var glow_scale := 1.45 if phase == "night" else 1.2 if phase == "evening" else 0.85
			glow.scale = Vector3(0.24, 0.32, 0.24) * glow_scale

func _set_sky(top: Color, horizon: Color, ground: Color) -> void:
	_environment.background_color = horizon
	if _sky_material == null:
		return
	_sky_material.sky_top_color = top
	_sky_material.sky_horizon_color = horizon
	_sky_material.ground_bottom_color = ground
	_sky_material.ground_horizon_color = horizon

## Window glass: pale blue by day, warm lamplight after dark.
func _update_window_glass(phase: String) -> void:
	var glass_color := Color8(96, 152, 170)
	var emission := Color8(20, 48, 62)
	var energy := 0.5
	match phase:
		"evening":
			glass_color = Color8(255, 186, 104)
			emission = Color8(255, 150, 64)
			energy = 1.15
		"night":
			glass_color = Color8(255, 196, 110)
			emission = Color8(255, 164, 72)
			energy = 1.9
		"morning":
			glass_color = Color8(150, 176, 186)
			emission = Color8(60, 80, 92)
			energy = 0.5
	for glass in _window_glasses:
		if is_instance_valid(glass):
			var material := _material(glass_color, 0.4, emission)
			material.emission_energy_multiplier = energy
			glass.material_override = material

func _build_hotspot_visuals() -> void:
	_hover_ring = MeshInstance3D.new()
	_hover_ring.name = "HotspotGlow"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.9
	ring_mesh.outer_radius = 1.0
	ring_mesh.rings = 48
	ring_mesh.ring_segments = 8
	_hover_ring.mesh = ring_mesh
	var ring_material := _material(Color(0.98, 0.78, 0.3, 0.85), 0.4, Color8(255, 196, 64))
	ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_material.emission_energy_multiplier = 1.6
	_hover_ring.material_override = ring_material
	add_child(_hover_ring)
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

## Nearest building volume hit by a picking ray; falls back to the
## ground disc when the ray only crosses the plaza in front of a
## building. Pure and testable.
static func hotspot_for_ray(origin: Vector3, direction: Vector3) -> String:
	var best := ""
	var best_distance := INF
	for hotspot in HOTSPOTS:
		var center: Vector3 = hotspot.center
		var half: Vector3 = hotspot.half
		var box_min := Vector3(center.x - half.x, 0.0, center.z - half.z)
		var box_max := Vector3(center.x + half.x, half.y * 2.0, center.z + half.z)
		var t_min := 0.0
		var t_max := INF
		var hit := true
		for axis in range(3):
			var o: float = origin[axis]
			var d: float = direction[axis]
			if absf(d) < 0.00001:
				if o < box_min[axis] or o > box_max[axis]:
					hit = false
					break
			else:
				var t1 := (box_min[axis] - o) / d
				var t2 := (box_max[axis] - o) / d
				t_min = maxf(t_min, minf(t1, t2))
				t_max = minf(t_max, maxf(t1, t2))
				if t_min > t_max:
					hit = false
					break
		if hit and t_min < best_distance:
			best_distance = t_min
			best = str(hotspot.id)
	if not best.is_empty():
		return best
	if absf(direction.y) < 0.0001:
		return ""
	var ground := origin + direction * (-origin.y / direction.y)
	return hotspot_at(ground)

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
			_hover_ring.position = Vector3(center.x, 0.36, center.z)
			var ring_scale := float(hotspot.radius)
			_hover_ring.scale = Vector3(ring_scale, 0.35, ring_scale)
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
	var hotspot_id := hotspot_for_ray(from, direction)
	set_hover_hotspot(hotspot_id)
	if clicked and not hotspot_id.is_empty():
		hotspot_activated.emit(hotspot_id)
