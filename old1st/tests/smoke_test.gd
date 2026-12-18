extends Node
## Headless checks: rules, damage, navigation, and a bot match in every mode.
## godot --headless --path . --fixed-fps 60 res://tests/smoke_test.tscn

var _failures := 0


func _ready() -> void:
	Game.save_enabled = false
	seed(12345)
	await _test_rules()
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


func _test_rules() -> void:
	print("rules")
	var controller := _start(Game.Mode.TEAM_DEATHMATCH, 1)
	await _frames(5)
	var player := controller.player
	var bot := controller.combatants[1] as Bot
	bot.set_physics_process(false)
	bot.perk = Game.Perk.NONE  # bots get a random perk; Kevlar would change the damage
	_check(not controller.is_live(), "countdown blocks play")
	await _frames(200)
	_check(controller.is_live(), "match goes live")
	_check(player.is_on_floor(), "player stands on the floor")
	_check(bot.team == 1 and player.is_enemy(bot), "teams are opposed")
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
	var head_dir := (bot.global_position + Vector3.UP * 1.65 - player.eye_position()).normalized()
	player._fire_ray(player.eye_position(), head_dir, Game.weapon(&"ranger"), false)
	_check(absf(bot.health - (76.0 - 38.4)) < 0.1, "headshot deals 38.4 (health %.1f)" % bot.health)
	var state := player.weapon()
	state.refill()
	_check(player.try_fire(player.eye_position(), Vector3.UP, false) and state.ammo == 29, "firing uses ammo")
	_check(not player.try_fire(player.eye_position(), Vector3.UP, false), "fire rate is limited")
	player.reload()
	await _frames(int(state.data.reload_time * 60) + 5)
	_check(state.ammo == 30 and state.reserve == 119, "reload moves one round")
	player.switch_weapon()
	_check(player.weapon().data.id == Game.secondary, "weapon switch")
	bot.health = 10.0
	player._fire_ray(player.eye_position(), body_dir, Game.weapon(&"ranger"), false)
	_check(not bot.alive and player.kills == 1 and controller.team_scores[0] == 1.0, "kill is scored")
	await _frames(200)
	_check(bot.alive and bot.health == Combatant.MAX_HEALTH, "bot respawns")
	bot.global_position = player.global_position + Vector3(0, 0, -3)
	bot.protected_until = 0.0
	await _frames(2)
	Grenade.explode(controller.effects, bot.global_position + Vector3(2.5, 0.3, 0), 6.5, 130.0, player, "Grenade")
	_check(bot.alive and bot.health < 60.0, "explosion hurts (health %.1f)" % bot.health)
	player.streak = 2
	player.health = 100.0
	bot.health = 1.0
	bot.take_damage(50.0, player, false, "Test", Vector3.ZERO)
	_check(controller.pending_streaks == [&"uav"], "third kill in a row grants UAV")
	controller.use_killstreak(player)
	_check(controller.uav_left > 0.0, "UAV activates")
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
