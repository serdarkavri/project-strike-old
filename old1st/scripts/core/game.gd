extends Node
## Autoload "Game": match settings, player profile, weapon registry, input map.

enum Mode { FREE_FOR_ALL, TEAM_DEATHMATCH, CONQUEST, GUN_GAME }
enum Perk { NONE, QUICK_HANDS, LIGHT_FOOT, KEVLAR, SCAVENGER }

const MODE_NAMES: Array[String] = ["Free For All", "Team Deathmatch", "Conquest", "Gun Game"]
const PERK_NAMES: Array[String] = ["No perk", "Quick Hands (reload +35%)", "Light Foot (speed +10%)",
	"Kevlar (damage -15%)", "Scavenger (ammo x2)"]
const DIFFICULTY_NAMES: Array[String] = ["Easy", "Normal", "Hard"]
const PROFILE_PATH := "user://profile.cfg"
const MENU_SCENE := "res://scenes/main_menu.tscn"
const MATCH_SCENE := "res://scenes/match.tscn"

const WEAPONS: Array[WeaponData] = [
	preload("res://data/weapons/ranger.tres"),
	preload("res://data/weapons/hammer.tres"),
	preload("res://data/weapons/wasp.tres"),
	preload("res://data/weapons/breacher.tres"),
	preload("res://data/weapons/longbow.tres"),
	preload("res://data/weapons/bulwark.tres"),
	preload("res://data/weapons/sidekick.tres"),
	preload("res://data/weapons/marshal.tres"),
]
## Gun Game ladder. Finishing the last weapon wins the match.
const GUN_GAME_LADDER: Array[StringName] = [&"wasp", &"ranger", &"hammer", &"bulwark",
	&"breacher", &"longbow", &"marshal", &"sidekick"]

# Match settings chosen in the menu.
var mode: Mode = Mode.TEAM_DEATHMATCH
var bot_count := 7
var difficulty := 1
var primary: StringName = &"ranger"
var secondary: StringName = &"sidekick"
var perk: Perk = Perk.NONE

# Settings and persistent profile.
var sensitivity := 1.0
var volume := 0.8
var xp := 0
var total_kills := 0
var total_deaths := 0
var matches_won := 0
var save_enabled := true


func _ready() -> void:
	_setup_input()
	load_profile()


func weapon(id: StringName) -> WeaponData:
	for data in WEAPONS:
		if data.id == id:
			return data
	push_error("Unknown weapon: %s" % id)
	return WEAPONS[0]


func weapons_in_slot(slot: WeaponData.Slot) -> Array[WeaponData]:
	return WEAPONS.filter(func(data: WeaponData) -> bool: return data.slot == slot)


func level() -> int:
	return 1 + int(sqrt(xp / 500.0))


func xp_for_level(value: int) -> int:
	return 500 * (value - 1) * (value - 1)


func is_team_mode() -> bool:
	return mode == Mode.TEAM_DEATHMATCH or mode == Mode.CONQUEST


func uses_touch() -> bool:
	return DisplayServer.is_touchscreen_available()


func apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))


func load_profile() -> void:
	var file := ConfigFile.new()
	if file.load(PROFILE_PATH) == OK:
		xp = file.get_value("profile", "xp", 0)
		total_kills = file.get_value("profile", "kills", 0)
		total_deaths = file.get_value("profile", "deaths", 0)
		matches_won = file.get_value("profile", "wins", 0)
		mode = clampi(file.get_value("match", "mode", mode), 0, MODE_NAMES.size() - 1) as Mode
		bot_count = clampi(file.get_value("match", "bots", bot_count), 1, 11)
		difficulty = clampi(file.get_value("match", "difficulty", difficulty), 0, 2)
		primary = weapon(file.get_value("match", "primary", primary)).id
		secondary = weapon(file.get_value("match", "secondary", secondary)).id
		perk = clampi(file.get_value("match", "perk", perk), 0, PERK_NAMES.size() - 1) as Perk
		sensitivity = file.get_value("settings", "sensitivity", 1.0)
		volume = file.get_value("settings", "volume", 0.8)
	apply_volume()


func save_profile() -> void:
	if not save_enabled:
		return
	var file := ConfigFile.new()
	file.set_value("profile", "xp", xp)
	file.set_value("profile", "kills", total_kills)
	file.set_value("profile", "deaths", total_deaths)
	file.set_value("profile", "wins", matches_won)
	file.set_value("match", "mode", mode)
	file.set_value("match", "bots", bot_count)
	file.set_value("match", "difficulty", difficulty)
	file.set_value("match", "primary", primary)
	file.set_value("match", "secondary", secondary)
	file.set_value("match", "perk", perk)
	file.set_value("settings", "sensitivity", sensitivity)
	file.set_value("settings", "volume", volume)
	var error := file.save(PROFILE_PATH)
	if error != OK:
		push_warning("Profile not saved: %s" % error_string(error))


func _setup_input() -> void:
	_key("move_forward", KEY_W)
	_key("move_back", KEY_S)
	_key("move_left", KEY_A)
	_key("move_right", KEY_D)
	_key("jump", KEY_SPACE)
	_key("sprint", KEY_SHIFT)
	_key("crouch", KEY_C)
	_key("reload", KEY_R)
	_key("switch_weapon", KEY_Q)
	_key("grenade", KEY_G)
	_key("melee", KEY_V)
	_key("killstreak", KEY_F)
	_key("scoreboard", KEY_TAB)
	_key("pause", KEY_ESCAPE)
	# Touches are also emulated as left clicks, which would fire on every tap.
	_mouse("fire", MOUSE_BUTTON_LEFT, not uses_touch())
	_mouse("aim", MOUSE_BUTTON_RIGHT, not uses_touch())


func _key(action: StringName, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var event := InputEventKey.new()
	event.physical_keycode = key
	InputMap.action_add_event(action, event)


func _mouse(action: StringName, button: MouseButton, bind: bool) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	if bind:
		var event := InputEventMouseButton.new()
		event.button_index = button
		InputMap.action_add_event(action, event)
