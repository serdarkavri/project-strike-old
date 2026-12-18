class_name MatchController
extends Node3D
## Runs one match: spawning, scoring, objectives, killstreaks and the result.

signal player_killed(victim: Combatant, headshot: bool)
signal kill_logged(killer: Combatant, victim: Combatant, weapon_name: String, headshot: bool)
signal reward(text: String, points: int)
signal finished(player_won: bool, headline: String)

enum Phase { COUNTDOWN, LIVE, OVER }

const COUNTDOWN := 3.0
const RESPAWN_DELAY := 3.0
const KILL_POINTS := 100
const ASSIST_POINTS := 50
const HEADSHOT_POINTS := 25
const CAPTURE_POINTS := 150
const MULTIKILL_WINDOW := 4.0
const CAPTURE_RADIUS := 4.5
const CAPTURE_SPEED := 0.25
const UAV_SECONDS := 15.0
const STREAK_UAV := 3
const STREAK_AIRSTRIKE := 6
const TEAM_NAMES: Array[String] = ["BLUE", "RED"]
const TEAM_COLORS: Array[Color] = [Color(0.2, 0.42, 0.75), Color(0.75, 0.22, 0.18)]
## Uniform cloth, darker than the HUD colours so soldiers sit in the scene.
const UNIFORM_COLORS: Array[Color] = [Color(0.3, 0.42, 0.62), Color(0.62, 0.3, 0.25)]
const BOT_NAMES: Array[String] = ["Viper", "Atlas", "Nomad", "Echo", "Rook", "Sable", "Kestrel", "Onyx", "Drift", "Cobalt", "Flint"]
const PLAYER_SCENE := preload("res://scenes/player.tscn")
const BOT_SCENE := preload("res://scenes/bot.tscn")

## Seconds per match and score to win, indexed by Game.Mode.
@export var time_limits: Array[float] = [300.0, 360.0, 420.0, 420.0]
@export var score_limits: Array[int] = [25, 50, 200, 8]

var phase: Phase = Phase.COUNTDOWN
var countdown_left := COUNTDOWN
var time_left := 0.0
var combatants: Array[Combatant] = []
var player: Player
var team_scores: Array[float] = [0.0, 0.0]
## Conquest state per point: -1 = red, 0 = neutral, 1 = blue.
var capture: Array[float] = [0.0, 0.0, 0.0]
var point_owner: Array[int] = [-1, -1, -1]
## Time left on the player's radar sweep.
var uav_left := 0.0
var pending_streaks: Array[StringName] = []

var _respawns: Dictionary[Combatant, float] = {}
var _multikill: Dictionary[Combatant, Vector2] = {}  # x = count, y = last kill time
var _clock := 0.0
var _point_views: Array[StandardMaterial3D] = []

@onready var arena: Arena = $Arena
@onready var actors: Node3D = $Actors
@onready var effects: Effects = $Effects


func _ready() -> void:
	time_left = time_limits[Game.mode]
	_create_combatants()
	if Game.mode == Game.Mode.CONQUEST:
		_create_point_markers()
	for combatant in combatants:
		_spawn(combatant)


func is_live() -> bool:
	return phase == Phase.LIVE


func score_limit() -> int:
	return Game.GUN_GAME_LADDER.size() if Game.mode == Game.Mode.GUN_GAME else score_limits[Game.mode]


func standings() -> Array[Combatant]:
	var order := combatants.duplicate()
	order.sort_custom(func(a: Combatant, b: Combatant) -> bool:
		if Game.mode == Game.Mode.GUN_GAME and a.gun_level != b.gun_level:
			return a.gun_level > b.gun_level
		if Game.mode == Game.Mode.FREE_FOR_ALL and a.kills != b.kills:
			return a.kills > b.kills
		return a.score > b.score)
	return order


func respawn_time(combatant: Combatant) -> float:
	return _respawns.get(combatant, 0.0)


## Where a bot should go, or Vector3.INF when the mode has no objective for it.
func objective_for(bot: Combatant) -> Vector3:
	if Game.mode != Game.Mode.CONQUEST:
		return Vector3.INF
	var best := Vector3.INF
	var best_cost := INF
	for i in Arena.CONQUEST_POINTS.size():
		if point_owner[i] == bot.team:
			continue
		# Stable per-bot bias spreads the team over several points.
		var bias := float((bot.get_index() * 7 + i * 13) % 5) * 7.0
		var cost := bot.global_position.distance_to(Arena.CONQUEST_POINTS[i]) + bias
		if cost < best_cost:
			best_cost = cost
			best = Arena.CONQUEST_POINTS[i]
	return best


func use_killstreak(user: Combatant) -> void:
	if user != player or pending_streaks.is_empty() or not is_live():
		return
	match pending_streaks.pop_back():
		&"uav":
			uav_left = UAV_SECONDS
			reward.emit("UAV ONLINE", 0)
		&"airstrike":
			reward.emit("AIRSTRIKE INBOUND", 0)
			_airstrike(user)


func _physics_process(delta: float) -> void:
	_clock += delta
	match phase:
		Phase.COUNTDOWN:
			countdown_left -= delta
			if countdown_left <= 0.0:
				phase = Phase.LIVE
		Phase.LIVE:
			time_left = maxf(time_left - delta, 0.0)
			uav_left = maxf(uav_left - delta, 0.0)
			_tick_respawns(delta)
			if Game.mode == Game.Mode.CONQUEST:
				_tick_conquest(delta)
			_check_end()


func _create_combatants() -> void:
	player = PLAYER_SCENE.instantiate()
	player.display_name = "You"
	player.perk = Game.perk
	_register(player, 0 if Game.is_team_mode() else -1)
	for i in Game.bot_count:
		var bot: Bot = BOT_SCENE.instantiate()
		bot.display_name = BOT_NAMES[i % BOT_NAMES.size()]
		bot.perk = (randi() % Game.PERK_NAMES.size()) as Game.Perk
		_register(bot, (i + 1) % 2 if Game.is_team_mode() else -1)
		bot.set_body_color(UNIFORM_COLORS[bot.team] if bot.team >= 0 else Color.from_hsv(float(i) / 11.0, 0.42, 0.62))


func _register(combatant: Combatant, team: int) -> void:
	combatant.team = team
	combatant.controller = self
	actors.add_child(combatant)
	combatant.died.connect(_on_died)
	combatants.append(combatant)


func _spawn(combatant: Combatant) -> void:
	combatant.spawn_at(_pick_spawn(combatant), _loadout_for(combatant))


func _loadout_for(combatant: Combatant) -> Array[WeaponData]:
	if Game.mode == Game.Mode.GUN_GAME:
		return [Game.weapon(Game.GUN_GAME_LADDER[combatant.gun_level])]
	if combatant == player:
		return [Game.weapon(Game.primary), Game.weapon(Game.secondary)]
	return [Game.weapons_in_slot(WeaponData.Slot.PRIMARY).pick_random(),
		Game.weapons_in_slot(WeaponData.Slot.SECONDARY).pick_random()]


## Picks the spawn furthest from living enemies, and not on top of anyone.
func _pick_spawn(combatant: Combatant) -> Transform3D:
	var options: Array = []
	if combatant.team >= 0:
		options = arena.spawns[combatant.team]
	else:
		options = arena.spawns[0] + arena.spawns[1]
	var best: Transform3D = options[0]
	var best_score := -INF
	for option: Transform3D in options:
		var nearest := 40.0
		var penalty := randf() * 4.0
		for other in combatants:
			if not other.alive or other == combatant:
				continue
			var distance := other.global_position.distance_to(option.origin)
			if distance < 1.5:
				penalty += 100.0
			if combatant.is_enemy(other):
				nearest = minf(nearest, distance)
		if nearest - penalty > best_score:
			best_score = nearest - penalty
			best = option
	return best


func _tick_respawns(delta: float) -> void:
	for combatant: Combatant in _respawns.keys():
		_respawns[combatant] -= delta
		if _respawns[combatant] <= 0.0:
			_respawns.erase(combatant)
			_spawn(combatant)


func _on_died(victim: Combatant, killer: Combatant, headshot: bool, weapon_name: String) -> void:
	victim.deaths += 1
	_respawns[victim] = RESPAWN_DELAY
	if victim == player:
		pending_streaks.clear()
	for helper in victim.damage_log:
		if helper != killer and is_instance_valid(helper) and victim.damage_log[helper] >= 30.0:
			helper.assists += 1
			_award(helper, "ASSIST", ASSIST_POINTS)
	if killer != null and killer != victim:
		_credit_kill(killer, victim, headshot)
	elif Game.mode == Game.Mode.GUN_GAME:
		victim.gun_level = maxi(victim.gun_level - 1, 0)
	kill_logged.emit(killer, victim, weapon_name, headshot)
	if is_live():
		_check_end()


func _credit_kill(killer: Combatant, victim: Combatant, headshot: bool) -> void:
	killer.kills += 1
	killer.streak += 1
	_award(killer, "ENEMY DOWN", KILL_POINTS)
	if headshot:
		_award(killer, "HEADSHOT", HEADSHOT_POINTS)
	var chain: Vector2 = _multikill.get(killer, Vector2(0, -100))
	chain = Vector2(chain.x + 1 if _clock - chain.y <= MULTIKILL_WINDOW else 1.0, _clock)
	_multikill[killer] = chain
	if chain.x >= 2:
		_award(killer, ["DOUBLE KILL", "TRIPLE KILL", "MULTI KILL"][mini(int(chain.x) - 2, 2)], 25 * int(chain.x))
	if Game.mode == Game.Mode.TEAM_DEATHMATCH:
		team_scores[killer.team] += 1
	if Game.mode == Game.Mode.GUN_GAME:
		killer.gun_level += 1
		if killer.gun_level < Game.GUN_GAME_LADDER.size() and killer.alive:
			killer.set_loadout(_loadout_for(killer))
	if killer == player:
		player_killed.emit(victim, headshot)
		if killer.streak == STREAK_UAV:
			pending_streaks.append(&"uav")
			reward.emit("UAV READY", 0)
		elif killer.streak == STREAK_AIRSTRIKE:
			pending_streaks.append(&"airstrike")
			reward.emit("AIRSTRIKE READY", 0)


func _award(combatant: Combatant, text: String, points: int) -> void:
	combatant.score += points
	if combatant == player:
		reward.emit(text, points)


func _airstrike(user: Combatant) -> void:
	var targets: Array[Vector3] = []
	for other in combatants:
		if other.alive and user.is_enemy(other):
			targets.append(other.global_position)
	targets.shuffle()
	for i in mini(targets.size(), 4):
		await get_tree().create_timer(0.8, false, true).timeout
		if not is_inside_tree() or not is_live():
			return
		Grenade.explode(effects, targets[i] + Vector3.UP * 0.4, 8.0, 180.0, user, "Airstrike")


func _tick_conquest(delta: float) -> void:
	for i in capture.size():
		var presence := [0, 0]
		var occupants: Array[Combatant] = []
		for combatant in combatants:
			var offset := combatant.global_position - Arena.CONQUEST_POINTS[i]
			if combatant.alive and absf(offset.y) < 2.5 and Vector2(offset.x, offset.z).length() < CAPTURE_RADIUS:
				presence[combatant.team] += 1
				occupants.append(combatant)
		var push := signi(presence[0] - presence[1])
		capture[i] = clampf(capture[i] + push * CAPTURE_SPEED * delta, -1.0, 1.0)
		var owner_before := point_owner[i]
		if capture[i] >= 1.0:
			point_owner[i] = 0
		elif capture[i] <= -1.0:
			point_owner[i] = 1
		elif (point_owner[i] == 0 and capture[i] <= 0.0) or (point_owner[i] == 1 and capture[i] >= 0.0):
			point_owner[i] = -1
		if point_owner[i] != owner_before and point_owner[i] >= 0:
			for combatant in occupants:
				if combatant.team == point_owner[i]:
					_award(combatant, "POINT %s CAPTURED" % "ABC"[i], CAPTURE_POINTS)
		if point_owner[i] >= 0:
			team_scores[point_owner[i]] += delta
		var color := TEAM_COLORS[point_owner[i]] if point_owner[i] >= 0 else Color(0.8, 0.8, 0.8)
		_point_views[i].albedo_color = Color(color, 0.35)


func _create_point_markers() -> void:
	for point in Arena.CONQUEST_POINTS:
		var mesh := CylinderMesh.new()
		mesh.top_radius = CAPTURE_RADIUS
		mesh.bottom_radius = CAPTURE_RADIUS
		mesh.height = 0.04
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh.material = material
		_point_views.append(material)
		var view := MeshInstance3D.new()
		view.mesh = mesh
		view.position = point + Vector3.UP * 0.03
		add_child(view)


func _check_end() -> void:
	var limit := float(score_limit())
	var reached := false
	match Game.mode:
		Game.Mode.FREE_FOR_ALL:
			reached = standings()[0].kills >= limit
		Game.Mode.GUN_GAME:
			reached = standings()[0].gun_level >= limit
		_:
			reached = maxf(team_scores[0], team_scores[1]) >= limit
	if reached or time_left <= 0.0:
		_finish()


func _finish() -> void:
	phase = Phase.OVER
	var won := false
	var headline := ""
	if Game.is_team_mode():
		if int(team_scores[0]) == int(team_scores[1]):
			headline = "DRAW"
		else:
			won = team_scores[0] > team_scores[1]
			headline = "%s TEAM WINS" % TEAM_NAMES[0 if won else 1]
	else:
		var winner := standings()[0]
		won = winner == player
		headline = "YOU WIN" if won else "%s WINS" % winner.display_name.to_upper()
	Game.xp += player.score + (500 if won else 100)
	Game.total_kills += player.kills
	Game.total_deaths += player.deaths
	Game.matches_won += 1 if won else 0
	Game.save_profile()
	finished.emit(won, headline)
