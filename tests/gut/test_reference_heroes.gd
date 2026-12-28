extends GutTest

## Reference heroes: eight-way heading for the cloak figure seen
## from above-and-behind, attack lunge toward the target.

const OriginalActorScript = preload("res://presentation/original_actor.gd")

func test_heading_snaps_to_eight_directions() -> void:
	var actor = OriginalActorScript.new()
	add_child_autofree(actor)
	# Default heading is north: back and long cloak to the camera.
	assert_eq(actor.move_dir, Vector2(0, -1))
	actor.set_pose_dir(Vector2(1, 0.2), 0.5)
	assert_almost_eq(actor.move_dir.x, 1.0, 0.01)
	assert_almost_eq(actor.move_dir.y, 0.0, 0.01)
	assert_eq(actor.facing, 1.0)
	actor.set_pose_dir(Vector2(-1, -1), 0.5)
	assert_almost_eq(actor.move_dir.x, -0.7071, 0.01)
	assert_almost_eq(actor.move_dir.y, -0.7071, 0.01)
	assert_eq(actor.facing, -1.0)
	# Pure north/south keep the last horizontal facing.
	actor.set_pose_dir(Vector2(0, 1), -1.0)
	assert_almost_eq(actor.move_dir.y, 1.0, 0.01)
	assert_eq(actor.facing, -1.0)
	assert_eq(actor.walk_phase, -1.0)

func test_attack_turns_to_target_and_lunges() -> void:
	var actor = OriginalActorScript.new()
	add_child_autofree(actor)
	actor.play_attack(Vector2(-2, 1))
	assert_lt(actor.move_dir.x, -0.7)
	assert_eq(actor.facing, -1.0)
	assert_eq(actor.attack_phase, 0.0)
	actor._process(0.19)
	assert_gt(actor._attack_curve(), 0.9)
	actor._process(0.3)
	assert_eq(actor.attack_phase, -1.0)
	assert_eq(actor._attack_curve(), 0.0)

func test_hero_cloak_colors_match_reference() -> void:
	var actor = OriginalActorScript.new()
	add_child_autofree(actor)
	actor.unit_id = "hero_bram"
	var bram_cloak: Color = actor._palette()["cloak"]
	assert_gt(bram_cloak.r, 0.6, "Bram cloak is orange-red")
	assert_lt(bram_cloak.b, 0.25)
	actor.unit_id = "hero_lyra"
	var lyra_cloak: Color = actor._palette()["cloak"]
	assert_gt(lyra_cloak.b, lyra_cloak.r, "Lyra cloak is blue")
