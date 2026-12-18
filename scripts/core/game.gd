extends Node
## Autoload "Game": match settings, player profile, weapon registry, attachments, input map.

enum Mode { FREE_FOR_ALL, TEAM_DEATHMATCH, CONQUEST, GUN_GAME }
enum Perk {
	NONE,
	QUICK_HANDS,
	LIGHT_FOOT,
	KEVLAR,
	SCAVENGER,
	ACCELERATE,
	RAPID_HEAL,
	EXTENDED_MAG,
	FMJ,
	UNDETECTABLE,
}

const MODE_NAMES: Array[String] = ["Free For All", "Team Deathmatch", "Conquest", "Gun Game"]
const MODE_DESCS: Array[String] = [
	"Every soldier for themselves. First to 25 kills wins.",
	"Blue vs Red squad skirmish. First team to 50 kills wins.",
	"Capture and hold points A, B and C to reach 200 points.",
	"Advance through all 8 weapons by scoring kills.",
]
const PERK_NAMES: Array[String] = [
	"No Perk",
	"Quick Hands",
	"Light Foot",
	"Kevlar",
	"Scavenger",
	"Accelerate",
	"Rapid Heal",
	"Extended Mag",
	"FMJ Rounds",
	"Undetectable",
]
const PERK_DESCS: Array[String] = [
	"Standard combat kit with no passive modifier.",
	"Reload 35% faster and swap weapons quicker.",
	"Move 10% faster across sprints and strafes.",
	"Reduce incoming damage by 15% and halve hit tagging.",
	"Double reserve ammunition on every spawn.",
	"Lower every killstreak threshold by 1 kill.",
	"Start regenerating health after 2.5s at 50 HP/s.",
	"Increase magazine capacity by 35%.",
	"Punch through thin concrete and wooden cover.",
	"Stay hidden from enemy UAV sweeps and radar.",
]
const DIFFICULTY_NAMES: Array[String] = ["Easy", "Normal", "Hard", "Pro"]
const LOADOUT_COUNT := 3
const LOADOUT_NAMES: Array[String] = ["ALPHA", "BRAVO", "CHARLIE"]
const PROFILE_PATH := "user://profile.cfg"
const MENU_SCENE := "res://scenes/main_menu.tscn"
const MATCH_SCENE := "res://scenes/match.tscn"
## Maps shipped inside the project (listed even when res:// directory listing fails).
const BUNDLED_MAPS: Array[String] = ["res://assets/maps/css_killhouse.bsp"]
## Sanity limit for user imported maps (storage protection).
const MAX_BSP_BYTES := 512 * 1024 * 1024
const BSP_MAGIC := 0x50534256

## Selectable squad agents. Identity only: callsign, accent colour and dossier.
var AGENTS: Array[AgentData] = [
	AgentData.new(&"vanguard", "Vanguard", "ASSAULT", "Front-line breacher",
		"First through the door. Vanguard opens a lane, calls the push and keeps the squad moving behind suppressive fire.",
		Color(0.18, 0.90, 0.62)),
	AgentData.new(&"sentinel", "Sentinel", "ANCHOR", "Objective holder",
		"Never gives ground. Sentinel locks down capture points and punishes anyone who walks into a held angle.",
		Color(0.345, 0.651, 1.0)),
	AgentData.new(&"valkyrie", "Valkyrie", "SCOUT", "Fast flanker",
		"Reads the map before the enemy does. Valkyrie trades straight fights for wide flanks and quick collapses.",
		Color(1.0, 0.706, 0.231)),
	AgentData.new(&"wraith", "Wraith", "INFILTRATOR", "Silent approach",
		"Lives between the radar pings. Wraith slips behind lines, picks the quiet route and disappears before the trade.",
		Color(0.72, 0.55, 1.0)),
	AgentData.new(&"tempest", "Tempest", "SUPPORT", "Squad enabler",
		"Turns a stalemate into a push. Tempest keeps ammo moving and creates the opening the squad needs.",
		Color(0.28, 0.90, 1.0)),
	AgentData.new(&"paladin", "Paladin", "HEAVY", "Sustained fire",
		"Slow to start, impossible to stop. Paladin carries the biggest magazine and holds the line while the team turns.",
		Color(1.0, 0.42, 0.38)),
]

const WEAPONS: Array[WeaponData] = [
	preload("res://data/weapons/ranger.tres"),
	preload("res://data/weapons/lr300.tres"),
	preload("res://data/weapons/hammer.tres"),
	preload("res://data/weapons/scar_h.tres"),
	preload("res://data/weapons/wasp.tres"),
	preload("res://data/weapons/scorpion.tres"),
	preload("res://data/weapons/breacher.tres"),
	preload("res://data/weapons/longbow.tres"),
	preload("res://data/weapons/bulwark.tres"),
	preload("res://data/weapons/sidekick.tres"),
	preload("res://data/weapons/marshal.tres"),
]
## Gun Game ladder. Finishing the last weapon wins the match.
const GUN_GAME_LADDER: Array[StringName] = [&"wasp", &"scorpion", &"ranger", &"lr300", &"hammer",
	&"scar_h", &"bulwark", &"breacher", &"longbow", &"marshal", &"sidekick"]

# Match settings chosen in the menu.
var mode: Mode = Mode.TEAM_DEATHMATCH
var map_id := "depot"
var bot_count := 7
var difficulty := 1
var primary: StringName = &"ranger"
var secondary: StringName = &"sidekick"
var perk: Perk = Perk.NONE
var primary_attachments: Dictionary = AttachmentData.default_loadout_map(false)
var secondary_attachments: Dictionary = AttachmentData.default_loadout_map(true)
## Selected operator identity (callsign, colour, dossier).
var agent_id: StringName = &"vanguard"
## Active spawn kit and its three persistent inventory presets.
var active_loadout := 0
var loadouts: Array[Dictionary] = []

# Persistent profile and legacy-compatible settings proxies.
var sensitivity := 1.0:
	get:
		return Settings.sensitivity
	set(value):
		Settings.sensitivity = value
var volume := 0.85:
	get:
		return Settings.master_volume
	set(value):
		Settings.master_volume = value

var xp := 0
var total_kills := 0
var total_deaths := 0
var matches_won := 0
var save_enabled := true


func _ready() -> void:
	_setup_input()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://maps"))
	load_profile()


static func map_directories() -> Array[String]:
	return ["res://assets/maps", "user://maps", "/storage/emulated/0/Download/strike_maps"]


func list_maps() -> Array[Dictionary]:
	var out: Array[Dictionary] = [{
		"id": "depot",
		"name": "Depot (Built-in Arena)",
		"kind": "builtin",
		"path": "",
	}]
	var seen: Dictionary[String, bool] = {}
	# In an exported APK the res:// directory cannot be listed, so check the
	# bundled map files directly too.
	for bundled in BUNDLED_MAPS:
		if FileAccess.file_exists(bundled):
			seen[bundled] = true
			out.append({
				"id": bundled,
				"name": bundled.get_file().get_basename().to_upper() + " (.bsp)",
				"kind": "bsp",
				"path": bundled,
			})
	for dir_path in map_directories():
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and fname.to_lower().ends_with(".bsp"):
				var full := dir_path.path_join(fname)
				if not seen.has(full):
					seen[full] = true
					var label := fname.get_basename().to_upper() + " (.bsp)"
					out.append({
						"id": full,
						"name": label,
						"kind": "bsp",
						"path": full,
					})
			fname = dir.get_next()
		dir.list_dir_end()
	return out


## Safe file name for the map library: keeps [A-Za-z0-9_-], adds .bsp.
func _map_file_name(source: String) -> String:
	var clean: String = source.get_slice("?", 0)
	var file: String = clean.get_file().uri_decode().replace("\\", "/").get_file()
	var base: String = file.get_basename()
	var safe := ""
	for i in base.length():
		var code: int = base.unicode_at(i)
		var keep: bool = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 45 or code == 95
		if keep:
			safe += base[i]
	safe = safe.strip_edges()
	if safe == "":
		safe = "custom_map"
	if safe.length() > 48:
		safe = safe.left(48)
	return safe + ".bsp"


## Copies a user picked .bsp (native file path or Android content:// URI) into
## user://maps after checking the VBSP header, then returns its map entry.
## Result keys: ok, error, id, path, name, kind, replaced, already.
func import_bsp(source: String) -> Dictionary:
	var path := source.strip_edges()
	if path.begins_with("file://"):
		path = path.substr(7)
	if path == "":
		return {"ok": false, "error": "No file selected"}
	var is_content_uri := path.begins_with("content://")
	var src := FileAccess.open(path, FileAccess.READ)
	if src == null:
		return {"ok": false, "error": "Cannot open the picked file (%s)" % error_string(FileAccess.get_open_error())}
	var total := src.get_length()
	if total < 1036:
		src.close()
		return {"ok": false, "error": "File is too small to be a VBSP map"}
	if total > MAX_BSP_BYTES:
		src.close()
		return {"ok": false, "error": "Map file is too large (max %d MB)" % int(MAX_BSP_BYTES / (1024 * 1024))}
	var head := src.get_buffer(8)
	if head.size() < 8 or head.decode_u32(0) != BSP_MAGIC:
		src.close()
		return {"ok": false, "error": "Not a VBSP map file (missing VBSP header)"}
	var version := head.decode_s32(4)
	if version < 19 or version > 21:
		src.close()
		return {"ok": false, "error": "Unsupported VBSP version %d (supported: 19, 20, 21)" % version}
	var filename := _map_file_name(path)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://maps"))
	var dest := "user://maps/" + filename
	var label := filename.get_basename().to_upper() + " (.bsp)"
	if not is_content_uri:
		var src_abs := ProjectSettings.globalize_path(path).simplify_path()
		var dest_abs_check := ProjectSettings.globalize_path(dest).simplify_path()
		if src_abs == dest_abs_check:
			# Already inside the map library: nothing to copy.
			src.close()
			return {"ok": true, "error": "", "id": dest, "path": dest, "name": label, "kind": "bsp", "replaced": true, "already": true}
	var replaced := FileAccess.file_exists(dest)
	var out := FileAccess.open(dest, FileAccess.WRITE)
	if out == null:
		src.close()
		return {"ok": false, "error": "Cannot write to user://maps (%s)" % error_string(FileAccess.get_open_error())}
	# Chunked copy keeps memory flat for large community maps.
	src.seek(0)
	var remaining := total
	var chunk_size := 1024 * 1024
	while remaining > 0:
		var chunk := src.get_buffer(mini(chunk_size, remaining))
		if chunk.is_empty():
			break
		out.store_buffer(chunk)
		remaining -= chunk.size()
	src.close()
	out.close()
	if remaining > 0:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dest))
		return {"ok": false, "error": "Copy failed before the whole map was read"}
	return {"ok": true, "error": "", "id": dest, "path": dest, "name": label, "kind": "bsp", "replaced": replaced, "already": false}


func weapon(id: StringName) -> WeaponData:
	for data in WEAPONS:
		if data.id == id:
			return data
	push_error("Unknown weapon: %s" % id)
	return WEAPONS[0]


func weapon_in_slot(id: StringName, slot: WeaponData.Slot) -> WeaponData:
	# An unknown id (for example from another build's profile) falls back to
	# the first weapon of the slot without raising an error.
	for data in WEAPONS:
		if data.id == id and data.slot == slot:
			return data
	var fallback := weapons_in_slot(slot)
	if not fallback.is_empty():
		return fallback[0]
	return WEAPONS[0]


func weapons_in_slot(slot: WeaponData.Slot) -> Array[WeaponData]:
	return WEAPONS.filter(func(data: WeaponData) -> bool: return data.slot == slot)


func attachments_for_slot(slot: AttachmentData.Slot) -> Array[AttachmentData]:
	return AttachmentData.list_for_slot(slot)


func attachment(id: StringName, slot_fallback: AttachmentData.Slot = AttachmentData.Slot.OPTIC) -> AttachmentData:
	return AttachmentData.find(id, slot_fallback)


func level() -> int:
	return 1 + int(sqrt(xp / 500.0))


func xp_for_level(value: int) -> int:
	return 500 * (value - 1) * (value - 1)


func is_team_mode() -> bool:
	return mode == Mode.TEAM_DEATHMATCH or mode == Mode.CONQUEST


func uses_touch() -> bool:
	return DisplayServer.is_touchscreen_available()


## Short haptic pulse on touch devices, scaled by Settings.vibrate and vibrate_strength.
func pulse(duration_ms: int, strength: float = 1.0) -> void:
	if not uses_touch() or not Settings.vibrate:
		return
	var ms := int(round(float(duration_ms) * strength * Settings.vibrate_strength))
	if ms > 0:
		Input.vibrate_handheld(clampi(ms, 1, 400))


func apply_volume() -> void:
	Settings.apply_all()


## Reads an id from a stored value without failing on a broken file.
func _id_from(value: Variant, fallback: StringName) -> StringName:
	if value is StringName:
		return value
	if value is String:
		return StringName(value)
	return fallback


# --- Agents ---------------------------------------------------------------------

func has_agent(id: StringName) -> bool:
	for item in AGENTS:
		if item.id == id:
			return true
	return false


func agent(id: StringName) -> AgentData:
	for item in AGENTS:
		if item.id == id:
			return item
	return AGENTS[0]


func selected_agent() -> AgentData:
	return agent(agent_id)


## Selects the deploy operator. Unknown ids are ignored.
func set_agent(id: StringName) -> void:
	if has_agent(id):
		agent_id = id


func _agent_from(value: Variant) -> StringName:
	var id := _id_from(value, &"vanguard")
	return id if has_agent(id) else &"vanguard"


# --- Loadout inventory ------------------------------------------------------------

func _default_loadouts() -> Array[Dictionary]:
	var alpha_primary := AttachmentData.default_loadout_map(false)
	var alpha_secondary := AttachmentData.default_loadout_map(true)
	return [
		{"primary": &"ranger", "secondary": &"sidekick", "perk": int(Perk.NONE),
			"primary_attachments": alpha_primary, "secondary_attachments": alpha_secondary},
		{"primary": &"hammer", "secondary": &"marshal", "perk": int(Perk.KEVLAR),
			"primary_attachments": {"optic": &"coyote", "barrel": &"muzzle_brake", "rail": &"laser_red", "camo": &"camo_slate"},
			"secondary_attachments": {"optic": &"iron", "barrel": &"barrel_none", "rail": &"rail_none", "camo": &"camo_slate"}},
		{"primary": &"wasp", "secondary": &"sidekick", "perk": int(Perk.LIGHT_FOOT),
			"primary_attachments": {"optic": &"holo", "barrel": &"suppressor", "rail": &"laser_green", "camo": &"camo_stealth"},
			"secondary_attachments": {"optic": &"iron", "barrel": &"barrel_none", "rail": &"rail_none", "camo": &"camo_stealth"}},
	]


## Makes sure the three inventory presets exist.
func ensure_loadouts() -> void:
	if loadouts.size() != LOADOUT_COUNT:
		loadouts = _default_loadouts()
	active_loadout = clampi(active_loadout, 0, LOADOUT_COUNT - 1)


func _sanitize_attach_map(raw: Variant, is_secondary: bool) -> Dictionary:
	var defaults := AttachmentData.default_loadout_map(is_secondary)
	var slots := {
		"optic": AttachmentData.Slot.OPTIC,
		"barrel": AttachmentData.Slot.BARREL,
		"rail": AttachmentData.Slot.RAIL,
		"camo": AttachmentData.Slot.CAMO,
	}
	var source: Dictionary = raw if raw is Dictionary else {}
	var loaded := {}
	for key: String in defaults:
		var slot_id: AttachmentData.Slot = slots[key] as AttachmentData.Slot
		var raw_id := _id_from(source.get(key, defaults[key]), defaults[key] as StringName)
		loaded[key] = AttachmentData.find(raw_id, slot_id).id
	return loaded


func _sanitize_loadout(raw: Dictionary, fallback: Dictionary) -> Dictionary:
	var primary_id := _id_from(raw.get("primary", fallback["primary"]), fallback["primary"] as StringName)
	var secondary_id := _id_from(raw.get("secondary", fallback["secondary"]), fallback["secondary"] as StringName)
	var raw_perk: Variant = raw.get("perk", fallback["perk"])
	var raw_primary: Variant = raw.get("primary_attachments", fallback["primary_attachments"])
	var raw_secondary: Variant = raw.get("secondary_attachments", fallback["secondary_attachments"])
	return {
		"primary": weapon_in_slot(primary_id, WeaponData.Slot.PRIMARY).id,
		"secondary": weapon_in_slot(secondary_id, WeaponData.Slot.SECONDARY).id,
		"perk": clampi(int(raw_perk), 0, PERK_NAMES.size() - 1),
		"primary_attachments": _sanitize_attach_map(raw_primary, false),
		"secondary_attachments": _sanitize_attach_map(raw_secondary, true),
	}


## Copies the three preset fields into the active spawn kit.
func apply_loadout(index: int) -> void:
	ensure_loadouts()
	active_loadout = clampi(index, 0, LOADOUT_COUNT - 1)
	var preset: Dictionary = loadouts[active_loadout]
	primary = preset["primary"] as StringName
	secondary = preset["secondary"] as StringName
	var perk_value: Variant = preset["perk"]
	perk = clampi(int(perk_value), 0, PERK_NAMES.size() - 1) as Perk
	var p_attach: Dictionary = preset["primary_attachments"] as Dictionary
	var s_attach: Dictionary = preset["secondary_attachments"] as Dictionary
	primary_attachments = p_attach.duplicate()
	secondary_attachments = s_attach.duplicate()


## Writes the active kit fields back into the active inventory preset.
func sync_active_loadout() -> void:
	ensure_loadouts()
	loadouts[active_loadout] = {
		"primary": primary,
		"secondary": secondary,
		"perk": int(perk),
		"primary_attachments": primary_attachments.duplicate(),
		"secondary_attachments": secondary_attachments.duplicate(),
	}


func _load_attach_map(file: ConfigFile, section: String, is_secondary: bool) -> Dictionary:
	var defaults := AttachmentData.default_loadout_map(is_secondary)
	var loaded := {}
	for key: String in defaults:
		loaded[key] = _id_from(file.get_value(section, key, defaults[key]), defaults[key] as StringName)
	return _sanitize_attach_map(loaded, is_secondary)


func _load_loadout_file(file: ConfigFile, section: String, fallback: Dictionary) -> Dictionary:
	if not file.has_section(section):
		return _sanitize_loadout(fallback, fallback)
	var primary_map: Dictionary = {}
	var secondary_map: Dictionary = {}
	var fallback_primary: Dictionary = fallback["primary_attachments"] as Dictionary
	var fallback_secondary: Dictionary = fallback["secondary_attachments"] as Dictionary
	for key: String in fallback_primary:
		primary_map[key] = file.get_value(section, key + "_primary", fallback_primary[key])
		secondary_map[key] = file.get_value(section, key + "_secondary", fallback_secondary[key])
	return _sanitize_loadout({
		"primary": file.get_value(section, "primary", fallback["primary"]),
		"secondary": file.get_value(section, "secondary", fallback["secondary"]),
		"perk": file.get_value(section, "perk", fallback["perk"]),
		"primary_attachments": primary_map,
		"secondary_attachments": secondary_map,
	}, fallback)


func load_profile() -> void:
	loadouts = _default_loadouts()
	active_loadout = 0
	agent_id = &"vanguard"
	var file := ConfigFile.new()
	if file.load(PROFILE_PATH) == OK:
		xp = maxi(file.get_value("profile", "xp", 0), 0)
		total_kills = maxi(file.get_value("profile", "kills", 0), 0)
		total_deaths = maxi(file.get_value("profile", "deaths", 0), 0)
		matches_won = maxi(file.get_value("profile", "wins", 0), 0)
		mode = clampi(file.get_value("match", "mode", mode), 0, MODE_NAMES.size() - 1) as Mode
		var saved_map: String = str(file.get_value("match", "map", "depot"))
		map_id = saved_map if (saved_map == "depot" or FileAccess.file_exists(saved_map)) else "depot"
		bot_count = clampi(file.get_value("match", "bots", bot_count), 1, 19)
		difficulty = clampi(file.get_value("match", "difficulty", difficulty), 0, DIFFICULTY_NAMES.size() - 1)
		agent_id = _agent_from(file.get_value("match", "agent", "vanguard"))
		if file.has_section("loadout_0"):
			for i in LOADOUT_COUNT:
				loadouts[i] = _load_loadout_file(file, "loadout_%d" % i, loadouts[i])
		else:
			# Old single-loadout profile: carry it into ALPHA.
			var legacy := {
				"primary": file.get_value("match", "primary", loadouts[0]["primary"]),
				"secondary": file.get_value("match", "secondary", loadouts[0]["secondary"]),
				"perk": file.get_value("match", "perk", loadouts[0]["perk"]),
				"primary_attachments": _load_attach_map(file, "primary_attachments", false),
				"secondary_attachments": _load_attach_map(file, "secondary_attachments", true),
			}
			loadouts[0] = _sanitize_loadout(legacy, loadouts[0])
		active_loadout = clampi(int(file.get_value("match", "active_loadout", 0)), 0, LOADOUT_COUNT - 1)
	apply_loadout(active_loadout)
	Settings.apply_all()


func save_profile() -> void:
	if not save_enabled:
		return
	sync_active_loadout()
	var file := ConfigFile.new()
	file.set_value("profile", "xp", xp)
	file.set_value("profile", "kills", total_kills)
	file.set_value("profile", "deaths", total_deaths)
	file.set_value("profile", "wins", matches_won)
	file.set_value("match", "mode", mode)
	file.set_value("match", "map", map_id)
	file.set_value("match", "bots", bot_count)
	file.set_value("match", "difficulty", difficulty)
	file.set_value("match", "agent", String(agent_id))
	file.set_value("match", "active_loadout", active_loadout)
	file.set_value("match", "primary", primary)
	file.set_value("match", "secondary", secondary)
	file.set_value("match", "perk", int(perk))
	for key: String in primary_attachments:
		file.set_value("primary_attachments", key, String(primary_attachments[key]))
	for key: String in secondary_attachments:
		file.set_value("secondary_attachments", key, String(secondary_attachments[key]))
	for i in LOADOUT_COUNT:
		var preset: Dictionary = loadouts[i]
		var section := "loadout_%d" % i
		file.set_value(section, "primary", String(preset["primary"] as StringName))
		file.set_value(section, "secondary", String(preset["secondary"] as StringName))
		file.set_value(section, "perk", int(preset["perk"]))
		var p_attach: Dictionary = preset["primary_attachments"] as Dictionary
		var s_attach: Dictionary = preset["secondary_attachments"] as Dictionary
		for key: String in p_attach:
			file.set_value(section, key + "_primary", String(p_attach[key]))
			file.set_value(section, key + "_secondary", String(s_attach.get(key, "")))
	var error := file.save(PROFILE_PATH)
	if error != OK:
		push_warning("Profile not saved: %s" % error_string(error))
	Settings.save_settings()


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
	_key("slot_primary", KEY_1)
	_key("slot_secondary", KEY_2)
	_key("pickup", KEY_E)
	_key("grenade", KEY_G)
	_key("melee", KEY_V)
	_key("inspect", KEY_I)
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
	if not InputMap.action_has_event(action, event):
		InputMap.action_add_event(action, event)


func _mouse(action: StringName, button: MouseButton, bind: bool) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	if bind:
		var event := InputEventMouseButton.new()
		event.button_index = button
		if not InputMap.action_has_event(action, event):
			InputMap.action_add_event(action, event)
