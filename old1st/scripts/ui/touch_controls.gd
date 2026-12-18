class_name TouchControls
extends Control
## Multitouch layer: floating stick on the left, look on the right, buttons.
## Dragging a held FIRE button also turns the view.

const STICK_RADIUS := 85.0
const DEAD_ZONE := 0.12

## action -> [anchor corner (0..1), offset, radius, label]
const BUTTONS: Dictionary = {
	"fire": [Vector2(1, 1), Vector2(-150, -190), 62.0, "FIRE"],
	"aim": [Vector2(1, 1), Vector2(-60, -310), 44.0, "AIM"],
	"jump": [Vector2(1, 1), Vector2(-52, -90), 42.0, "JUMP"],
	"crouch": [Vector2(1, 1), Vector2(-165, -62), 38.0, "CROUCH"],
	"reload": [Vector2(1, 1), Vector2(-275, -110), 38.0, "RELOAD"],
	"switch_weapon": [Vector2(1, 1), Vector2(-275, -215), 38.0, "SWAP"],
	"grenade": [Vector2(1, 1), Vector2(-185, -325), 38.0, "NADE"],
	"melee": [Vector2(1, 1), Vector2(-60, -410), 34.0, "KNIFE"],
	"killstreak": [Vector2(1, 1), Vector2(-150, -420), 34.0, "STREAK"],
	"pause": [Vector2(1, 0), Vector2(-40, 34), 26.0, "II"],
	"scoreboard": [Vector2(0, 0), Vector2(225, 36), 28.0, "TAB"],
}

var player: Player

var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _stick_at := Vector2.ZERO
var _look_fingers: Dictionary[int, bool] = {}
var _button_fingers: Dictionary[int, String] = {}
var _aim_locked := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	visibility_changed.connect(_release_all)


func _exit_tree() -> void:
	_release_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_all()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_down(event.index, event.position)
		else:
			_touch_up(event.index)
		queue_redraw()
	elif event is InputEventScreenDrag:
		if event.index == _stick_finger:
			_stick_at = event.position
			_update_stick()
			queue_redraw()
		elif _look_fingers.has(event.index):
			player.look(event.screen_relative * Player.TOUCH_SENSITIVITY)


func _process(_delta: float) -> void:
	# Dying or reloading must not leave the aim toggle latched.
	if _aim_locked and not player.alive:
		_set_aim(false)


func _touch_down(finger: int, at: Vector2) -> void:
	var action := _button_at(at)
	if action != "":
		_button_fingers[finger] = action
		if action == "aim":
			_set_aim(not _aim_locked)
		else:
			Input.action_press(action)
		if action == "fire":
			_look_fingers[finger] = true
	elif at.x < size.x * 0.45 and _stick_finger == -1:
		_stick_finger = finger
		_stick_origin = at
		_stick_at = at
		_update_stick()
	else:
		_look_fingers[finger] = true


func _touch_up(finger: int) -> void:
	if finger == _stick_finger:
		_stick_finger = -1
		player.touch_move = Vector2.ZERO
	_look_fingers.erase(finger)
	if _button_fingers.has(finger):
		var action := _button_fingers[finger]
		_button_fingers.erase(finger)
		if action != "aim" and not _button_fingers.values().has(action):
			Input.action_release(action)


func _set_aim(value: bool) -> void:
	_aim_locked = value
	if value:
		Input.action_press("aim")
	else:
		Input.action_release("aim")
	queue_redraw()


func _update_stick() -> void:
	var offset := (_stick_at - _stick_origin) / STICK_RADIUS
	player.touch_move = offset.limit_length(1.0) if offset.length() > DEAD_ZONE else Vector2.ZERO


func _release_all() -> void:
	for action: String in _button_fingers.values():
		Input.action_release(action)
	_button_fingers.clear()
	_look_fingers.clear()
	_stick_finger = -1
	if _aim_locked:
		_set_aim(false)
	if is_instance_valid(player):
		player.touch_move = Vector2.ZERO


func _button_at(at: Vector2) -> String:
	for action: String in BUTTONS:
		if at.distance_to(_button_centre(action)) <= BUTTONS[action][2] * 1.12:
			return action
	return ""


func _button_centre(action: String) -> Vector2:
	return size * BUTTONS[action][0] + BUTTONS[action][1]


func _draw() -> void:
	var font := get_theme_default_font()
	for action: String in BUTTONS:
		var centre := _button_centre(action)
		var radius: float = BUTTONS[action][2]
		var held := _button_fingers.values().has(action) or (action == "aim" and _aim_locked)
		draw_circle(centre, radius, Color(1.0, 0.55, 0.15, 0.5) if held else Color(0.05, 0.07, 0.1, 0.38))
		draw_arc(centre, radius, 0, TAU, 40, Color(1, 1, 1, 0.55), 2.0, true)
		var text: String = BUTTONS[action][3]
		var font_size := 20 if action == "fire" else 13
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, centre + Vector2(-width * 0.5, font_size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1, 0.85))
	var origin := _stick_origin if _stick_finger != -1 else Vector2(170, size.y - 170)
	draw_circle(origin, STICK_RADIUS, Color(0.05, 0.07, 0.1, 0.28))
	draw_arc(origin, STICK_RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.4), 2.0, true)
	var knob := (_stick_at - _stick_origin).limit_length(STICK_RADIUS) if _stick_finger != -1 else Vector2.ZERO
	draw_circle(origin + knob, 34.0, Color(1, 1, 1, 0.4))
