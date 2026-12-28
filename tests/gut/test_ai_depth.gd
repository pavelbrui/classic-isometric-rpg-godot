extends GutTest

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const EnemyAIScript = preload("res://simulation/enemy_ai.gd")
const TacticalSimulationScript = preload("res://simulation/tactical_simulation.gd")

func _mission_one() -> Variant:
	var loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.data), [], "mission 1 configures")
	return state

func _teleport(state: Variant, unit: Variant, cell: Vector2i) -> void:
	state.grid.remove_unit(unit.id, unit.cell)
	unit.cell = cell
	state.grid.place_unit(unit.id, unit.cell)

func test_target_hysteresis_keeps_current_target() -> void:
	var state = _mission_one()
	var ai = EnemyAIScript.new()
	var enemy = null
	for unit in state.all_units_sorted():
		if unit.kind == "enemy":
			enemy = unit
			break
	var lyra = state.units_by_id["hero_lyra"]
	var bram = state.units_by_id["hero_bram"]
	_teleport(state, enemy, Vector2i(20, 20))
	_teleport(state, lyra, Vector2i(23, 20))
	_teleport(state, bram, Vector2i(22, 20))
	enemy.current_target_id = lyra.id
	var picked = ai._nearest_living_hero(state, enemy)
	assert_eq(picked.id, lyra.id, "keeps target when rival only 1 cell closer")
	_teleport(state, lyra, Vector2i(25, 20))
	_teleport(state, bram, Vector2i(20, 21))
	picked = ai._nearest_living_hero(state, enemy)
	assert_eq(picked.id, bram.id, "switches when rival clearly closer")

func test_boss_phases_raise_damage_once() -> void:
	var state = _mission_one()
	var boss = null
	for unit in state.all_units_sorted():
		if unit.kind == "enemy":
			boss = unit
			break
	boss.is_boss = true
	boss.alerted = true
	var hero = state.units_by_id["hero_lyra"]
	_teleport(state, boss, hero.cell + Vector2i(6, 0))
	var sim = TacticalSimulationScript.new(state)
	sim.autocast_mode = "off"
	var ai = EnemyAIScript.new()
	var damage_before: int = boss.damage
	boss.hp = int(boss.max_hp * 0.5)
	ai.advance(sim)
	assert_eq(boss.boss_phase, 1)
	assert_gt(boss.damage, damage_before, "phase 1 raises damage")
	var damage_phase1: int = boss.damage
	ai.advance(sim)
	assert_eq(boss.damage, damage_phase1, "phase does not re-trigger")
	boss.hp = int(boss.max_hp * 0.2)
	ai.advance(sim)
	assert_eq(boss.boss_phase, 2)
	assert_gt(boss.damage, damage_phase1, "phase 2 raises damage again")

func test_ranged_caster_kites_instead_of_melee() -> void:
	var loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_06.json")
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.data), [], "mission 6 configures")
	var caster = state.units_by_id["enemy_reed_sage"]
	caster.alerted = true
	caster.resource_points = 0 # cannot cast: must kite, not melee
	var hero = state.units_by_id["hero_lyra"]
	_teleport(state, caster, Vector2i(20, 20))
	_teleport(state, hero, Vector2i(21, 20))
	var sim = TacticalSimulationScript.new(state)
	sim.autocast_mode = "off"
	var ai = EnemyAIScript.new()
	var distance_before := absi(caster.cell.x - hero.cell.x) + absi(caster.cell.y - hero.cell.y)
	ai.advance(sim)
	var distance_after := absi(caster.cell.x - hero.cell.x) + absi(caster.cell.y - hero.cell.y)
	assert_gt(distance_after, distance_before, "caster steps away from adjacent hero")
