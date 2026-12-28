extends GutTest

const MapGeneratorScript = preload("res://content/map_generator.gd")
const ItemGeneratorScript = preload("res://simulation/item_generator.gd")
const GridStateScript = preload("res://simulation/grid_state.gd")

func test_map_generator_deterministic_and_connected() -> void:
	var a := MapGeneratorScript.generate(1337)
	var b := MapGeneratorScript.generate(1337)
	assert_eq(a.props.size(), b.props.size(), "same seed same map")
	assert_gt(a.props.size(), 30, "map has props")
	var grid = GridStateScript.new()
	grid.configure(a.width, a.height, a.blocked)
	var spawn: Array = a.spawn
	var path: Array[Vector2i] = grid.find_path(Vector2i(spawn[0], spawn[1]), Vector2i(a.width - 5, a.bridge_y), "hero")
	assert_false(path.is_empty(), "bridge connects west to east")

func test_item_generator_deterministic() -> void:
	var a := ItemGeneratorScript.generate(42, 2)
	var b := ItemGeneratorScript.generate(42, 2)
	assert_eq(a.id, b.id, "same seed same item")
	assert_gt(int(a.price), 0, "item priced")
	assert_true(str(a.equip_slot) in ["weapon", "armor", "shield", "helm", "boots", "charm"], "valid slot")
