extends GutTest

const GridMathScript := preload("res://simulation/grid_math.gd")

func test_square_texture_transform_aligns_cell_centers() -> void:
	# 40x30 map decoded as 1280x960 square crop (32px per cell).
	var transform: Transform2D = GridMathScript.square_texture_transform(Vector2(1280, 960), 40, 30)
	for cell in [Vector2i(0, 0), Vector2i(5, 3), Vector2i(39, 29), Vector2i(10, 20)]:
		var pixel_center := Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5) * 32.0
		var mapped: Vector2 = transform * pixel_center
		assert_almost_eq(mapped.x, GridMathScript.cell_to_local(cell).x, 0.01)
		assert_almost_eq(mapped.y, GridMathScript.cell_to_local(cell).y, 0.01)
	assert_eq(GridMathScript.square_texture_transform(Vector2.ZERO, 40, 30), Transform2D.IDENTITY)
