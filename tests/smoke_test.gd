extends Node
## Headless checks: rules, damage, settings, attachments, hardcore, ragdoll, killstreaks and bot matches.
## godot --headless --path . --fixed-fps 60 res://tests/smoke_test.tscn

var _failures := 0


func _ready() -> void:
	Game.save_enabled = false
	Settings.save_enabled = false
	Settings.reset_defaults()
	seed(12345)
	_test_settings_and_attachments()
	_test_old1st_settings()
	_test_agent_and_inventory()
	_test_map_import()
	await _test_bsp_map()
	await _test_rules()
	await _test_fixes()
	await _test_hit_feel()
	for mode in Game.MODE_NAMES.size():
		await _test_mode(mode as Game.Mode)
	print("RESULT: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(1 if _failures else 0)


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["ok  " if condition else "FAIL", text])
	if not condition:
		_failures += 1


func _start(mode: Game.Mode, bots: int) -> MatchController:
	Game.mode = mode
	Game.bot_count = bots
	var controller: MatchController = load(Game.MATCH_SCENE).instantiate()
	add_child(controller)
	return controller


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _test_settings_and_attachments() -> void:
	print("settings & attachments")
	Settings.apply_crosshair_preset(3)
	_check(Settings.crosshair_t_style, "crosshair T-style preset applies")
	Settings.apply_graphics_preset(4)
	_check(Settings.max_fps == 240 and not Settings.shadows_enabled, "240 FPS preset configures budget")
	Settings.apply_graphics_preset(2)
	_check(Settings.max_fps == 0 and not Settings.vsync, "graphics preset clears the fps cap")
	Settings.crosshair_custom_color = Color(1.0, 0.0, 1.0)
	Settings.set_value(&"crosshair_color_index", -1)
	_check(Settings.crosshair_color().is_equal_approx(Color(1.0, 0.0, 1.0, Settings.crosshair_alpha)), "custom crosshair colour applies")
	Settings.set_value(&"grenade_preview_distance", 999.0)
	_check(Settings.grenade_preview_distance == Settings.GRENADE_PREVIEW_MAX, "preview distance clamps to the maximum")
	Settings.set_value(&"grenade_preview_distance", 2.0)
	_check(Settings.grenade_preview_distance == Settings.GRENADE_PREVIEW_MIN, "preview distance clamps to the minimum")
	Settings.set_value(&"grenade_preview_distance", 33.0)
	_check(is_equal_approx(Settings.grenade_preview_distance, 33.0), "preview distance accepts a custom value")
	Settings.reset_keys([&"grenade_preview_distance"])
	_check(is_equal_approx(Settings.grenade_preview_distance, Settings.GRENADE_PREVIEW_DEFAULT), "per-key reset restores the default")
	Settings.set_value(&"hud_opacity", 0.05)
	_check(is_equal_approx(Settings.hud_opacity, 0.35), "HUD opacity clamps to the minimum")
	Settings.reset_keys([&"hud_opacity"])
	Settings.set_value(&"hit_stop", 999)
	_check(Settings.hit_stop == 100, "hit-stop clamps to 100")
	Settings.set_value(&"hit_stop", -20)
	_check(Settings.hit_stop == 0, "hit-stop clamps to 0")
	Settings.set_value(&"hit_stop", 45)
	Settings.reset_keys([&"hit_stop"])
	_check(Settings.hit_stop == 100, "per-key reset restores hit-stop")
	Settings.set_value(&"vibrate_strength", 9.0)
	_check(is_equal_approx(Settings.vibrate_strength, 1.0) and Settings.vibrate, "vibration strength clamps and defaults on")
	Settings.reset_keys([&"vibrate_strength"])
	Settings.set_value(&"vibrate", false)
	_check(Settings.vibrate == false, "haptics can be turned off from settings")
	Settings.reset_keys([&"vibrate"])
	_check(Settings.vibrate, "per-key reset restores haptics")
	Settings.set_value(&"low_health_heartbeat", false)
	_check(Settings.low_health_heartbeat == false, "low-health heartbeat can be turned off")
	Settings.reset_keys([&"low_health_heartbeat"])
	_check(Settings.low_health_heartbeat, "per-key reset restores heartbeat")
	Settings.set_value(&"hit_feedback", 9.0)
	_check(is_equal_approx(Settings.hit_feedback, 1.0), "hit feedback clamps to 1.0")
	Settings.set_value(&"hit_feedback", -3.0)
	_check(is_equal_approx(Settings.hit_feedback, 0.0), "hit feedback clamps to 0.0")
	Settings.set_value(&"hit_feedback", 0.4)
	Settings.reset_keys([&"hit_feedback"])
	_check(is_equal_approx(Settings.hit_feedback, 1.0), "per-key reset restores hit feedback")
	Settings.reset_defaults()
	var state := WeaponState.new(Game.weapon(&"ranger"), {"optic": &"acog", "barrel": &"muzzle_brake", "rail": &"laser_green", "camo": &"camo_default"}, true)
	_check(state.max_magazine() > 30 and state.effective_recoil() < Game.weapon(&"ranger").recoil, "extended mag and muzzle brake modify weapon state")
	_check(Game.weapon(&"sidekick").model_scale >= 1.3 and Game.weapon(&"marshal").model_scale >= 1.3, "pistols use the CS2-style enlarged viewmodel scale")
	# Shared attachment materials: two gun instances with the same optic reuse one resource.
	var attach_set := {"optic": &"coyote", "barrel": &"suppressor", "rail": &"laser_green", "camo": &"camo_slate"}
	var gun_a := WeaponModel.build(Game.weapon(&"ranger"), attach_set)
	var gun_b := WeaponModel.build(Game.weapon(&"ranger"), attach_set)
	var optic_a := gun_a.optic_socket.get_child(0) as MeshInstance3D
	var optic_b := gun_b.optic_socket.get_child(0) as MeshInstance3D
	var box_a: BoxMesh = null
	var box_b: BoxMesh = null
	if optic_a != null:
		box_a = optic_a.mesh as BoxMesh
	if optic_b != null:
		box_b = optic_b.mesh as BoxMesh
	_check(box_a != null and box_b != null and box_a.material != null and box_a.material == box_b.material, "attachment materials are shared between gun instances")
	gun_a.free()
	gun_b.free()


## Gameplay tuning carried over from the preserved old1st project.
func _test_old1st_settings() -> void:
	print("old1st settings")
	Settings.reset_defaults()
	_check(is_equal_approx(Player.WALK_SPEED, 5.0) and is_equal_approx(Player.SPRINT_SPEED, 7.6) and
		is_equal_approx(Player.CROUCH_SPEED, 2.6) and is_equal_approx(Player.SLIDE_SPEED, 10.5),
		"old1st movement speeds (walk 5.0, sprint 7.6, crouch 2.6, slide 10.5)")
	_check(is_equal_approx(Player.JUMP_VELOCITY, 7.0) and is_equal_approx(Player.GROUND_ACCEL, 55.0) and
		is_equal_approx(Player.AIR_ACCEL, 14.0) and is_equal_approx(Combatant.GRAVITY, 20.0),
		"old1st jump and acceleration tuning (jump 7.0, gravity 20, air 14)")
	_check(ViewModel.HIP_PISTOL.is_equal_approx(Vector3(0.08, -0.165, -0.36)), "old1st pistol arm hold")
	_check(is_equal_approx(Game.weapon(&"sidekick").aim_distance, 0.4) and
		is_equal_approx(Game.weapon(&"marshal").aim_distance, 0.4), "old1st pistol aim distance (0.4 m)")
	_check(is_equal_approx(Settings.ads_sensitivity, 1.0) and is_equal_approx(Settings.master_volume, 0.8),
		"old1st ADS sensitivity and master volume defaults")
	_check(not Settings.auto_reload, "old1st manual reload default (auto reload off)")


func _test_agent_and_inventory() -> void:
	print("agents & inventory")
	var first_agent := Game.selected_agent()
	_check(Game.AGENTS.size() >= 6 and first_agent.id == Game.agent_id and first_agent.callsign != "", "default agent selected (%s)" % first_agent.callsign)
	Game.set_agent(&"sentinel")
	_check(Game.selected_agent().callsign == "Sentinel", "agent selection updates the operator")
	Game.set_agent(&"unknown_agent")
	_check(Game.selected_agent().id == &"sentinel", "unknown agent id is ignored")
	Game.set_agent(first_agent.id)

	var original_kit := Game.active_loadout
	var original_primary := Game.primary
	var original_secondary := Game.secondary
	var original_perk := Game.perk
	var kit1: Dictionary = Game.loadouts[1]
	var kit1_primary: StringName = kit1["primary"] as StringName
	var kit1_secondary: StringName = kit1["secondary"] as StringName
	var kit1_perk: int = int(kit1["perk"])
	Game.apply_loadout(1)
	_check(Game.active_loadout == 1 and Game.primary == kit1_primary and Game.secondary == kit1_secondary, "loadout preset applies to the spawn kit")
	_check(Game.primary != (Game.loadouts[0]["primary"] as StringName) or Game.secondary != (Game.loadouts[0]["secondary"] as StringName), "presets hold different kits")
	# Edits stay in the active preset when switching away and back.
	Game.primary = &"wasp"
	Game.sync_active_loadout()
	Game.apply_loadout(0)
	Game.apply_loadout(1)
	_check(Game.primary == &"wasp", "preset keeps edited weapons")
	# Restore preset 1 and the original spawn kit.
	Game.apply_loadout(1)
	Game.primary = kit1_primary
	Game.secondary = kit1_secondary
	Game.perk = kit1_perk as Game.Perk
	Game.sync_active_loadout()
	Game.apply_loadout(original_kit)
	Game.primary = original_primary
	Game.secondary = original_secondary
	Game.perk = original_perk
	Game.sync_active_loadout()
	Game.apply_loadout(original_kit)
	_check(Game.active_loadout == original_kit and Game.primary == original_primary, "loadout restore works")


func _test_map_import() -> void:
	print("map import")
	var source_bytes := FileAccess.get_file_as_bytes("res://assets/maps/css_killhouse.bsp")
	_check(source_bytes.size() > 1036, "bundled bsp readable for import test")
	var temp_src := "user://_smoke_map_pick.tmp"
	var bad_src := "user://_smoke_map_bad.tmp"
	var dest := "user://maps/_smoke_map_pick.bsp"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dest))
	var src_file := FileAccess.open(temp_src, FileAccess.WRITE)
	if src_file != null:
		src_file.store_buffer(source_bytes)
		src_file.close()
	# A file:// style selection from outside the library is copied into user://maps.
	var result := Game.import_bsp("file://" + ProjectSettings.globalize_path(temp_src))
	_check(result.get("ok", false) and str(result.get("id", "")) == dest and FileAccess.file_exists(dest), "picked bsp is copied into the map library")
	_check(Game.list_maps().any(func(m: Dictionary) -> bool: return (m.id as String) == dest), "imported map appears in Game.list_maps()")
	var again := Game.import_bsp(temp_src)
	_check(again.get("ok", false) and again.get("replaced", false) and str(again.get("id", "")) == dest, "re-importing replaces the same library file")
	var self_import := Game.import_bsp(dest)
	_check(self_import.get("ok", false) and self_import.get("already", false), "map already in the library is recognised")
	var bad_file := FileAccess.open(bad_src, FileAccess.WRITE)
	if bad_file != null:
		var junk := PackedByteArray()
		junk.resize(2048)
		bad_file.store_buffer(junk)
		bad_file.close()
	var bad := Game.import_bsp(bad_src)
	_check(not (bad.get("ok", true) as bool) and str(bad.get("error", "")).contains("VBSP"), "non-VBSP file is rejected (%s)" % str(bad.get("error", "")))
	_check(not FileAccess.file_exists("user://maps/_smoke_map_bad.bsp"), "rejected file leaves no map behind")
	var missing := Game.import_bsp("user://does_not_exist_12345.bsp")
	_check(not (missing.get("ok", true) as bool) and not str(missing.get("error", "")).is_empty(), "missing file reports an error")
	for path in [temp_src, bad_src, dest]:
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)
	_check(not Game.list_maps().any(func(m: Dictionary) -> bool: return (m.id as String) == dest), "removed map disappears from the list")


func _test_bsp_map() -> void:
	print("cs:source bsp map")
	var maps := Game.list_maps()
	_check(maps.any(func(m: Dictionary) -> bool: return (m.id as String).ends_with("css_killhouse.bsp")), "css_killhouse.bsp discovered by Game.list_maps()")
	Game.map_id = "res://assets/maps/css_killhouse.bsp"
	var controller := _start(Game.Mode.TEAM_DEATHMATCH, 5)
	await _frames(10)
	var info := controller.arena.bsp_info
	_check(info.get("ok", false) and int(info.get("version", 0)) == 20, "VBSP v20 loaded (faces=%s)" % str(info.get("faces", 0)))
	_check(int(info.get("displacements", 0)) >= 1, "displacement surface built (%s)" % str(info.get("displacements", 0)))
	_check(int(info.get("vtf_count", 0)) >= 1, "embedded PAK VTF texture decoded (%s)" % str(info.get("vtf_count", 0)))
	_check(controller.arena.spawns[0].size() >= 4 and controller.arena.spawns[1].size() >= 4, "CT and T spawns extracted")
	_check(controller.arena.conquest_points.size() == 3 and not controller.arena.footprints.is_empty(), "bomb sites & minimap footprints built")
	_check(controller.player.is_on_floor(), "player stands solidly on BSP floor")
	var nav_map := controller.get_world_3d().navigation_map
	var ct0 := (controller.arena.spawns[0][0] as Transform3D).origin
	var t0 := (controller.arena.spawns[1][0] as Transform3D).origin
	var cross_path := NavigationServer3D.map_get_path(nav_map, ct0, t0, true)
	_check(not cross_path.is_empty() and cross_path[-1].distance_to(t0) < 1.5, "NavMesh connects CT and T spawns across BSP map")
	await _frames(60 * 12)
	var moved := controller.combatants[1].global_position.distance_to(t0)
	_check(moved > 2.0 and controller.arena.map_bounds.grow(2.0).has_point(controller.player.global_position), "bots navigate and stay inside BSP bounds")
	controller.free()
	await _frames(2)
	Game.map_id = "depot"


func _test_rules() -> void:
	print("rules")
	var controller := _start(Game.Mode.TEAM_DEATHMATCH, 1)
	await _frames(5)
	var player := controller.player
	var bot := controller.combatants[1] as Bot
	bot.set_physics_process(false)
	bot.perk = Game.Perk.NONE
	_check(not controller.is_live(), "countdown blocks play")
	await _frames(200)
	_check(controller.is_live(), "match goes live")
	_check(player.is_on_floor(), "player stands on the floor")
	_check(bot.team == 1 and player.is_enemy(bot), "teams are opposed")
	# Clear lane: the slide check must not depend on where the random spawn put the player.
	player.global_transform = Transform3D(Basis.IDENTITY, Vector3(-8, 0.05, -24.5))
	bot.global_transform = Transform3D(Basis.IDENTITY, Vector3(8, 0.05, 8.0))
	await _frames(3)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(30)
	Input.action_press("crouch")
	await _frames(6)
	Input.action_release("crouch")
	var slide := Vector2(player.velocity.x, player.velocity.z).length()
	_check(player.crouching and slide > Player.SPRINT_SPEED, "sprint + crouch slides (%.1f m/s)" % slide)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await _frames(50)
	player.set_crouching(false)
	# Clear line of fire: a long empty lane in front of the south wall.
	player.global_transform = Transform3D(Basis.IDENTITY, Vector3(-8, 0.05, -24.5))
	bot.global_transform = Transform3D(Basis.IDENTITY, Vector3(-8, 0.05, -28.5))
	bot.protected_until = 0.0
	await _frames(3)
	var body_dir := (bot.chest_position() - player.eye_position()).normalized()
	player._fire_ray(player.eye_position(), body_dir, Game.weapon(&"ranger"), false)
	_check(is_equal_approx(bot.health, 76.0), "body shot deals 24 (health %.1f)" % bot.health)
	_check(bot.is_bleeding() and not bot.is_regenerating(), "wounded soldier actively bleeds before regen")
	bot.last_hurt_at = bot.clock - (bot.current_regen_delay() + 0.2)
	_check(not bot.is_bleeding() and bot.is_regenerating(), "bleeding stops once health regeneration begins")
	var head_dir := (bot.global_position + Vector3.UP * 1.65 - player.eye_position()).normalized()
	player._fire_ray(player.eye_position(), head_dir, Game.weapon(&"ranger"), false)
	_check(absf(bot.health - (76.0 - 38.4)) < 0.1, "headshot deals 38.4 (health %.1f)" % bot.health)
	var state := player.weapon()
	state.refill()
	_check(player.try_fire(player.eye_position(), Vector3.UP, false) and state.ammo == state.max_magazine() - 1, "firing uses ammo")
	_check(not player.try_fire(player.eye_position(), Vector3.UP, false), "fire rate is limited")
	player.reload()
	await _frames(int(state.data.reload_time * 60) + 5)
	_check(state.ammo == state.max_magazine() and state.reserve == state.data.reserve - 1, "reload moves one round")
	player.switch_weapon()
	_check(player.weapon().data.id == Game.secondary, "weapon switch")
	bot.health = 10.0
	player._fire_ray(player.eye_position(), body_dir, Game.weapon(&"ranger"), false)
	_check(not bot.alive and player.kills == 1 and controller.team_scores[0] == 1.0, "kill is scored")
	await _frames(200)
	_check(bot.alive and is_equal_approx(bot.health, bot.max_health()), "bot respawns")
	bot.global_position = player.global_position + Vector3(0, 0, -3)
	bot.protected_until = 0.0
	await _frames(2)
	Grenade.explode(controller.effects, bot.global_position + Vector3(2.5, 0.3, 0), 6.5, 130.0, player, "Grenade")
	_check(bot.alive and bot.health < 60.0, "explosion hurts (health %.1f)" % bot.health)
	player.streak = MatchController.STREAK_UAV - 1
	player.health = 100.0
	bot.health = 1.0
	bot.take_damage(50.0, player, false, "Test", Vector3.ZERO)
	_check(controller.pending_streaks == [&"uav"], "4th kill in a row grants UAV")
	controller.use_killstreak(player)
	_check(controller.uav_left > 0.0, "UAV activates")
	player.streak = MatchController.STREAK_COUNTER_UAV - 1
	bot.alive = true
	bot.health = 1.0
	bot.take_damage(50.0, player, false, "Test", Vector3.ZERO)
	_check(controller.pending_streaks.has(&"counter_uav"), "5th kill grants Counter-UAV")
	var map := controller.get_world_3d().navigation_map
	var unreachable := 0
	for side: Array in controller.arena.spawns:
		for spawn: Transform3D in side:
			for point in Arena.CONQUEST_POINTS:
				var path := NavigationServer3D.map_get_path(map, spawn.origin, point, true)
				if path.is_empty() or path[-1].distance_to(point) > 1.2:
					unreachable += 1
					print("    no path %s -> %s" % [spawn.origin, point])
	_check(unreachable == 0, "every spawn reaches every point")
	var top := NavigationServer3D.map_get_path(map, Vector3(0, 0, -26), Vector3(20, 2, -18), true)
	_check(not top.is_empty() and top[-1].distance_to(Vector3(20, 2, -18)) < 1.2, "ramp leads onto the platform")
	controller.free()


func _test_mode(mode: Game.Mode) -> void:
	print(Game.MODE_NAMES[mode])
	var controller := _start(mode, 9)
	controller.time_limits[mode] = 90.0
	controller.time_left = 90.0
	var result := []
	controller.finished.connect(func(won: bool, headline: String) -> void: result.append_array([won, headline]))
	var travelled := 0.0
	var last := controller.combatants[1].global_position
	for i in 60 * 95:
		await get_tree().physics_frame
		travelled += minf(controller.combatants[1].global_position.distance_to(last), 1.0)
		last = controller.combatants[1].global_position
		if not result.is_empty():
			break
	var kills := 0
	var deaths := 0
	for combatant in controller.combatants:
		kills += combatant.kills
		deaths += combatant.deaths
	_check(not result.is_empty(), "match ends: %s" % str(result))
	_check(travelled > 40.0, "bots move (%.0f m)" % travelled)
	_check(kills >= 5 and deaths >= kills, "bots fight (%d kills, %d deaths)" % [kills, deaths])
	if mode == Game.Mode.CONQUEST:
		_check(controller.team_scores[0] + controller.team_scores[1] > 20.0, "points score %s" % str(controller.team_scores))
	if mode == Game.Mode.GUN_GAME:
		_check(controller.standings()[0].gun_level >= 2, "gun ladder advances")
	var out := controller.combatants.filter(func(c: Combatant) -> bool: return c.global_position.y < -1.0 or absf(c.global_position.x) > 30.0 or absf(c.global_position.z) > 30.0)
	_check(out.is_empty(), "nobody left the map")
	controller.free()
	await _frames(2)


## Regression checks for the fixes of the 18 December round.
func _test_fixes() -> void:
	print("fixes")
	var controller := _start(Game.Mode.TEAM_DEATHMATCH, 1)
	await _frames(200)
	var player := controller.player
	var bot := controller.combatants[1] as Bot
	bot.set_physics_process(false)
	bot.perk = Game.Perk.NONE

	# The pushed recoil yaw is given back.
	var yaw_before := player.rotation.y
	player._on_shot_fired(Game.weapon(&"ranger"))
	await _frames(180)
	_check(absf(player.rotation.y - yaw_before) < 0.02, "recoil yaw unwinds (%.4f rad)" % absf(player.rotation.y - yaw_before))

	# A shot above the skull is not a headshot.
	if is_instance_valid(bot.rig):
		var head := bot.rig.global_position + Vector3.UP * 1.7
		var zone := bot.rig.hit_zone_for_point(head + Vector3.UP * 0.7)
		_check(zone != &"head", "a shot above the skull is not a headshot (%s)" % zone)

	# Scavenger doubles the reserve once, also for a picked up weapon.
	player.perk = Game.Perk.SCAVENGER
	player.set_loadout(Game.weapons_in_slot(WeaponData.Slot.PRIMARY))
	var carried := player.weapon()
	_check(carried.reserve == carried.data.reserve * 2 and carried.reserve_bonus, "scavenger doubles the reserve")
	var reserve_before := carried.reserve
	var pickup := DroppedWeapon.create(carried, Transform3D.IDENTITY, Vector3.ZERO)
	player.equip_dropped_weapon(pickup)
	_check(player.weapon().reserve == reserve_before, "a picked up weapon keeps the reserve bonus (%d)" % player.weapon().reserve)
	player.perk = Game.Perk.NONE

	# Payback fires when the same victim is taken down again.
	var rewards: Array[String] = []
	controller.reward.connect(func(text: String, _points: int) -> void: rewards.append(text))
	bot.protected_until = 0.0
	bot.health = 1.0
	bot.take_damage(50.0, player, false, "Test", Vector3.ZERO)
	await _frames(200)
	bot.protected_until = 0.0
	bot.health = 1.0
	bot.take_damage(50.0, player, false, "Test", Vector3.ZERO)
	_check(rewards.has("PAYBACK"), "payback for the same victim twice %s" % str(rewards))

	# Auto reload starts when the last round leaves the magazine.
	var auto_state := player.weapon()
	auto_state.refill()
	auto_state.ammo = 1
	auto_state.cooldown = 0.0
	Settings.auto_reload = true
	_check(player.try_fire(player.eye_position(), Vector3.UP, false) and auto_state.ammo == 0 and auto_state.is_reloading(), "auto reload starts when the magazine runs dry")
	auto_state.cancel_reload()
	player.view_model.cancel_reload()

	# Grenade preview simulation: the full arc lands, the distance limit cuts it.
	var space := player.get_world_3d().direct_space_state
	var sim_origin := player.eye_position() + Vector3.UP * 6.0
	var throw_dir := Vector3(0.0, 0.25, -1.0).normalized()
	var full := Grenade.simulate(space, sim_origin, Grenade.launch(throw_dir, Vector3.ZERO, false), 200.0)
	var full_pts: PackedVector3Array = full.points
	_check(not (full.limited as bool) and full_pts.size() > 2, "grenade preview simulates the full arc (%d points)" % full_pts.size())
	var short := Grenade.simulate(space, sim_origin, Grenade.launch(throw_dir, Vector3.ZERO, false), 4.0)
	var short_pts: PackedVector3Array = short.points
	_check(short.limited and short_pts.size() < full_pts.size() and short_pts[short_pts.size() - 1].distance_to(sim_origin) <= 4.1, "preview distance cuts the arc at the limit")
	_check(Grenade.launch(throw_dir, Vector3.ZERO, true).length() < Grenade.launch(throw_dir, Vector3.ZERO, false).length(), "lob throw is shorter than the full throw")

	# Hold-to-preview: the grenade leaves only when the button is released.
	player.grenades = 2
	player.weapon().cancel_reload()
	Input.action_press("grenade")
	await _frames(3)
	_check(player.holding_grenade and player.grenades == 2, "holding the grenade button previews without throwing")
	Input.action_release("grenade")
	await _frames(3)
	_check(not player.holding_grenade and player.grenades == 1, "releasing throws the grenade (%d left)" % player.grenades)
	controller.free()
	await _frames(2)


## Hit-feel checks: FOV kick, hitmarker states, shotgun popup aggregation and hit-stop guard.
func _test_hit_feel() -> void:
	print("hit feel")
	Settings.reset_defaults()
	var controller := _start(Game.Mode.TEAM_DEATHMATCH, 1)
	await _frames(200)
	var player := controller.player
	var bot := controller.combatants[1] as Bot
	bot.set_physics_process(false)
	bot.perk = Game.Perk.NONE
	player.global_transform = Transform3D(Basis.IDENTITY, Vector3(-8, 0.05, -24.5))
	bot.global_transform = Transform3D(Basis.IDENTITY, Vector3(-8, 0.05, -27.2))
	bot.protected_until = 0.0
	await _frames(4)
	if is_instance_valid(bot.rig):
		var wound := bot.rig.wound_position(&"chest")
		_check(wound.distance_to(bot.global_position) < 3.0, "wound position resolves near the bot (%.2f m)" % wound.distance_to(bot.global_position))

	# Firing punches the camera FOV, then it settles back.
	var kick_before := player._fov_kick
	player._on_shot_fired(Game.weapon(&"ranger"))
	_check(player._fov_kick > kick_before + 0.1, "firing kicks the camera FOV (%.2f)" % player._fov_kick)
	await _frames(50)
	_check(absf(player._fov_kick) < 0.05, "FOV kick settles back (%.3f)" % player._fov_kick)
	# Hit feedback intensity 0 removes the camera kick.
	Settings.hit_feedback = 0.0
	player._fov_kick = 0.0
	player._on_shot_fired(Game.weapon(&"ranger"))
	_check(is_zero_approx(player._fov_kick), "zero hit feedback disables the FOV kick")
	Settings.hit_feedback = 1.0
	player._fov_kick = 0.0

	# Inspect pose: key is mapped, the action starts the pose, firing cancels it.
	_check(InputMap.has_action("inspect"), "inspect key is mapped")
	Input.action_press("inspect")
	await _frames(2)
	Input.action_release("inspect")
	_check(player.view_model._inspect_left > 0.0, "inspect action starts the weapon pose")
	player.view_model._inspect_left = 0.0

	# Hitmarker states: body short, headshot diamond, kill ring and linger.
	Settings.hardcore_mode = false
	Settings.show_hitmarker = true
	var overlay := HudOverlay.new()
	overlay.show_hitmarker(false, false)
	_check(is_equal_approx(overlay._hit_left, 0.22) and not overlay._hit_is_kill and not overlay._hit_is_headshot, "body hitmarker is short")
	overlay.show_hitmarker(true, false)
	_check(is_equal_approx(overlay._hit_left, 0.28) and overlay._hit_is_headshot and not overlay._hit_is_kill, "headshot hitmarker shows the diamond flag")
	overlay.show_hitmarker(true, true)
	_check(is_equal_approx(overlay._hit_left, 0.55) and is_equal_approx(overlay._hit_ring_left, 0.45) and overlay._hit_is_kill, "kill hitmarker arms the ring and linger")
	overlay.show_blast(0.8)
	_check(is_equal_approx(overlay._blast_flash, 0.8), "blast feedback arms the screen flash")
	overlay.show_score_popup("ENEMY DOWN", 100)
	overlay.show_score_popup("NO POINTS", 0)
	_check(overlay._score_pops.size() == 1 and (overlay._score_pops[0]["text"] as String).begins_with("+100"), "score popup queues positive rewards only")
	overlay.free()
	player.blast_feedback(0.5)
	_check(Sfx._lowpass_idx >= 0 and Sfx._ring_left > 0.0, "explosion tinnitus low-pass engages")

	# Low-health heartbeat: starts under 30 HP, stops when the setting is off.
	_check(Sfx._streams.has(&"heartbeat"), "heartbeat audio stream built")
	Settings.low_health_heartbeat = true
	player.health = 20.0
	player._heartbeat_left = 0.0
	player._update_heartbeat(0.05)
	_check(player._heartbeat_left > 0.7, "low-health heartbeat timer starts under 30 HP")
	Settings.low_health_heartbeat = false
	player._update_heartbeat(0.05)
	_check(player._heartbeat_left == 0.0, "heartbeat stops when disabled in settings")
	Settings.low_health_heartbeat = true
	player.health = 100.0

	# Multi-pellet weapons emit a single combined damage popup.
	var popups: Array = []
	var collect := func(amount: float, _pos: Vector3, headshot: bool, killed: bool) -> void:
		popups.append({"amount": amount, "headshot": headshot, "killed": killed})
	var kill_events: Array = []
	controller.player_killed.connect(func(_victim: Combatant, _headshot: bool, weapon_name: String) -> void:
		kill_events.append(weapon_name))
	player.damage_dealt.connect(collect)
	player.set_loadout([Game.weapon(&"breacher")])
	player.weapon().refill()
	bot.alive = true
	bot.health = 100.0
	bot.protected_until = 0.0
	var aim_dir := (bot.chest_position() - player.eye_position()).normalized()
	var fired := player.try_fire(player.eye_position(), aim_dir, true)
	await _frames(2)
	_check(fired and popups.size() == 1 and float(popups[0]["amount"]) > 0.0, "shotgun pellets aggregate into one damage popup %s" % str(popups))
	_check(kill_events.size() == 1 and str(kill_events[0]) == Game.weapon(&"breacher").display_name, "kill banner event carries the weapon name %s" % str(kill_events))
	var smoke_pool: Array = controller.effects._pools.get(&"muzzle_smoke", []) as Array
	_check(not smoke_pool.is_empty() and smoke_pool.any(func(b: CPUParticles3D) -> bool: return b.emitting), "unsuppressed shot emits pooled muzzle smoke")
	player.damage_dealt.disconnect(collect)

	# Headless runs must never slow the simulation down.
	controller._trigger_hit_stop(80)
	_check(controller._hit_stop_until_ms == 0 and is_equal_approx(Engine.time_scale, 1.0), "headless hit-stop keeps time scale at 1")
	controller.free()
	await _frames(2)
