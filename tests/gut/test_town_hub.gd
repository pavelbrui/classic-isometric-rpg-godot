extends GutTest

const TownHubWorldScript = preload("res://presentation/town_hub_world.gd")
const PrivateOriginalUIScript = preload("res://presentation/private_local_original_ui.gd")
const MainAppScript = preload("res://app/main.gd")

func test_procedural_world_switches_between_plaza_and_tavern() -> void:
	var world: Node3D = TownHubWorldScript.new()
	get_tree().root.add_child(world)
	await get_tree().process_frame
	assert_eq(world.call("get_location_id"), "plaza", "the hub opens in the town square")
	assert_true(world.has_node("PlazaScene/ThreeAxesTavernWalls"), "the town square includes its own procedural tavern exterior")
	assert_true(world.has_node("PlazaScene/FountainWater"), "the plaza includes a central fountain")
	assert_true(world.has_node("TavernInterior/BackBar"), "the tavern is a distinct interior, not a second copy of the plaza")
	var plaza_root: Node3D = world.get_node("PlazaScene") as Node3D
	var tavern_root: Node3D = world.get_node("TavernInterior") as Node3D
	world.call("set_viewport_aspect", 0.55)
	world.call("set_location", "tavern")
	assert_eq(world.call("get_location_id"), "tavern", "the tavern control changes the current 3D location")
	assert_false(plaza_root.visible, "the exterior is hidden inside the tavern")
	assert_true(tavern_root.visible, "the tavern interior is shown")
	world.call("set_location", "plaza")
	assert_true(plaza_root.visible, "the return control restores the plaza")
	assert_false(tavern_root.visible, "the interior is hidden when returning outside")
	world.queue_free()
	await get_tree().process_frame

func test_existing_town_page_keeps_routes_and_sizes_desktop_and_mobile_layouts() -> void:
	var ui: Variant = PrivateOriginalUIScript.new()
	ui.call("setup", Theme.new())
	get_tree().root.add_child(ui)
	await get_tree().process_frame
	ui.call("layout", Vector2(390.0, 844.0), true)
	ui.call("set_menu_open", true)
	ui.call("show_page", "town")
	await get_tree().process_frame
	await get_tree().process_frame

	var world: Node = ui.get("town_world")
	var viewport: SubViewportContainer = ui.get("town_viewport_container")
	var town_viewport: SubViewport = ui.get("town_viewport")
	var pages: Dictionary = ui.get("pages")
	var town_page: Control = pages.get("town") as Control
	var back_button: Button = ui.get("page_back_buttons").get("town")
	var legacy_dock: Control = ui.get("original_ui_dock")
	assert_true(viewport != null and town_viewport != null, "the existing town page owns the separate 3D viewport")
	assert_eq(world.call("get_location_id"), "plaza", "the town page starts at the plaza")
	assert_true(town_page.visible, "the existing Town page opens rather than duplicating navigation")
	assert_true(town_viewport.size.x > 0 and town_viewport.size.y > 0, "the mobile page sizes its 3D viewport")
	assert_eq(float(viewport.custom_minimum_size.y), 300.0, "portrait phones keep the plaza as a header so places/services stay reachable")
	assert_eq(town_viewport.size, Vector2i(roundi(viewport.size.x), roundi(viewport.size.y)), "portrait-phone viewport matches its available container size")
	assert_true(back_button.custom_minimum_size.y >= 48.0, "the Town back control remains touch-sized in portrait")

	var tavern_button: Button = ui.get("town_tavern_button")
	var market_button: Button = ui.get("town_market_button")
	var forge_button: Button = ui.get("town_forge_button")
	var return_button: Button = ui.get("town_return_button")
	var requested_pages: Array[String] = []
	var close_events := {"count": 0}
	ui.open_page_requested.connect(func(page: String): requested_pages.append(page))
	ui.close_requested.connect(func(): close_events["count"] += 1)
	for button in [tavern_button, market_button, forge_button, return_button]:
		assert_true(button.custom_minimum_size.y >= 52.0, "%s scales to a comfortable portrait-phone touch target" % button.name)

	tavern_button.pressed.emit()
	assert_eq(world.call("get_location_id"), "tavern", "the touch action opens the tavern")
	tavern_button.pressed.emit()
	assert_eq(world.call("get_location_id"), "plaza", "the same action returns to the square")
	market_button.pressed.emit()
	forge_button.pressed.emit()
	assert_eq(requested_pages, ["trade", "equipment"], "market and blacksmith still route to the existing game pages")
	return_button.pressed.emit()
	assert_eq(int(close_events["count"]), 1, "Return to expedition uses the existing close route")

	ui.call("layout", Vector2(844.0, 390.0), true)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(float(viewport.custom_minimum_size.y), 180.0, "the landscape-phone viewport compacts to preserve room for controls")
	assert_eq(float(town_page.size.x), 828.0, "the landscape-phone Town page uses the available width")
	assert_eq(town_viewport.size, Vector2i(roundi(viewport.size.x), roundi(viewport.size.y)), "landscape-phone viewport matches its available container size")
	assert_true(back_button.custom_minimum_size.y >= 48.0, "the Town back control remains touch-sized in landscape")
	for button in [tavern_button, market_button, forge_button, return_button]:
		assert_true(button.custom_minimum_size.y >= 52.0, "landscape controls scale to a comfortable phone touch target")

	ui.call("layout", Vector2(1280.0, 720.0), false)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(float(viewport.custom_minimum_size.y), 260.0, "desktop plaza view leaves room for quest giver and services")
	assert_eq(town_viewport.size, Vector2i(roundi(viewport.size.x), roundi(viewport.size.y)), "desktop viewport matches its available container size")
	assert_true(back_button.custom_minimum_size.y >= 48.0, "the Town back control remains usable on desktop")
	assert_false(legacy_dock.visible, "the legacy spellbook dock does not overlap the Town hub")
	for button in [tavern_button, market_button, forge_button, return_button]:
		assert_true(button.custom_minimum_size.y >= 48.0, "desktop controls remain comfortable to select")
	ui.call("set_menu_open", false)
	assert_true(legacy_dock.visible, "closing Town restores the legacy spellbook dock")
	assert_false(world.is_processing(), "the Town renderer stops updating after the user returns to the expedition")
	ui.queue_free()
	await get_tree().process_frame

func test_main_temporarily_hides_combat_canvas_items_for_town_and_restores_visibility() -> void:
	var main: Node2D = MainAppScript.new()
	var battlefield := Node2D.new()
	var mission_panel := PanelContainer.new()
	var party_panel := PanelContainer.new()
	var spellbook_panel := PanelContainer.new()
	party_panel.visible = false
	main.set("mission_view", battlefield)
	main.set("mission_panel", mission_panel)
	main.set("party_panel", party_panel)
	main.set("spellbook_panel", spellbook_panel)

	main.call("_set_town_hub_active", true)
	assert_true(bool(main.get("town_hub_active")), "entering the separate 3D hub records its presentation state")
	for item in [battlefield, mission_panel, party_panel, spellbook_panel]:
		assert_false(item.visible, "combat view and HUD are hidden while the 3D hub is active")

	main.call("_set_town_hub_active", false)
	assert_false(bool(main.get("town_hub_active")), "leaving the 3D hub clears its presentation state")
	assert_true(battlefield.visible, "the 2D battlefield is restored on return")
	assert_true(mission_panel.visible, "the mission controls are restored on return")
	assert_false(party_panel.visible, "the previous HUD visibility is restored exactly")
	assert_true(spellbook_panel.visible, "the spellbook HUD is restored on return")
	main.free()
	battlefield.free()
	mission_panel.free()
	party_panel.free()
	spellbook_panel.free()

func test_living_town_hotspots_and_time_of_day() -> void:
	assert_eq(TownHubWorldScript.hotspot_at(Vector3(0, 0, -8)), "tavern")
	assert_eq(TownHubWorldScript.hotspot_at(Vector3(-8, 0, -2.7)), "market")
	assert_eq(TownHubWorldScript.hotspot_at(Vector3(8, 0, -4.3)), "smithy")
	assert_eq(TownHubWorldScript.hotspot_at(Vector3(0, 0, 6)), "", "open plaza is no hotspot")
	var world: Node3D = TownHubWorldScript.new()
	get_tree().root.add_child(world)
	await get_tree().process_frame
	for phase in ["morning", "day", "evening", "night"]:
		world.call("apply_time_of_day", phase)
		assert_eq(world.call("get_time_of_day"), phase)
	world.call("set_hover_hotspot", "tavern")
	assert_true(world.get_node("HotspotGlow").visible, "golden glow on hover")
	assert_true(world.get_node("TavernDoorGlow").visible, "door light spills on tavern hover")
	assert_eq(world.get_node("HotspotLabel").text, tr("ui.town.hotspot.tavern"))
	world.call("set_hover_hotspot", "")
	assert_false(world.get_node("HotspotGlow").visible)
	world.queue_free()
	await get_tree().process_frame
