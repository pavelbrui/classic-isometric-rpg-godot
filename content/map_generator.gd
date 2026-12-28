class_name MapGenerator
extends RefCounted

## Deterministic procedural mission map (web parity seed scheme):
## forest border, river with bridge, road, ruin clearing, prop clusters.
## Output matches the fixture map schema consumed by MissionState.

static func generate(seed_value: int, width: int = 36, height: int = 30) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var terrain: Dictionary = {}
	var blocked: Array = []
	var props: Array = []
	for y in range(height):
		for x in range(width):
			var cell := Vector2i(x, y)
			if x < 2 or y < 2 or x >= width - 2 or y >= height - 2:
				terrain[cell] = "rock"
				blocked.append([x, y])
				if rng.randf() < 0.55:
					props.append({"cell": [x, y], "kind": "pine"})
	var river_x := width / 2 + rng.randi_range(-3, 3)
	var bridge_y := height / 2 + rng.randi_range(-2, 2)
	for y in range(2, height - 2):
		var x := river_x + int(round(sin(float(y) * 0.45) * 1.5))
		for dx in range(2):
			var cell := Vector2i(x + dx, y)
			if absi(y - bridge_y) <= 1:
				terrain[cell] = "bridge"
			else:
				terrain[cell] = "water"
				blocked.append([cell.x, cell.y])
	for x in range(2, width - 2):
		terrain[Vector2i(x, bridge_y)] = "path" if terrain.get(Vector2i(x, bridge_y), "") != "bridge" else "bridge"
	for i in range(90):
		var cell := Vector2i(rng.randi_range(3, width - 4), rng.randi_range(3, height - 4))
		if terrain.has(cell) or absi(cell.y - bridge_y) <= 1:
			continue
		var roll := rng.randf()
		if roll < 0.62:
			props.append({"cell": [cell.x, cell.y], "kind": ["oak", "pine", "willow", "autumn"][rng.randi_range(0, 3)]})
			blocked.append([cell.x, cell.y])
		elif roll < 0.78:
			props.append({"cell": [cell.x, cell.y], "kind": "bush"})
		elif roll < 0.88:
			props.append({"cell": [cell.x, cell.y], "kind": "rock"})
			blocked.append([cell.x, cell.y])
		else:
			terrain[cell] = "moss" if rng.randf() < 0.5 else "dark_grass"
	var terrain_list: Array = []
	for cell in terrain.keys():
		terrain_list.append({"cell": [cell.x, cell.y], "kind": terrain[cell]})
	return {
		"width": width, "height": height,
		"terrain": terrain_list, "blocked": blocked, "props": props,
		"spawn": [4, bridge_y], "bridge_y": bridge_y, "river_x": river_x,
	}
