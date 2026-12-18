class_name Player
extends Combatant
## First-person controller for keyboard/mouse and touch.

const WALK_SPEED := 5.0
const SPRINT_SPEED := 7.6
const CROUCH_SPEED := 2.6
const SLIDE_SPEED := 10.5
const SLIDE_TIME := 0.7
const JUMP_VELOCITY := 7.0
const GROUND_ACCEL := 55.0
const AIR_ACCEL := 14.0
const MOUSE_SENSITIVITY := 0.0022
const TOUCH_SENSITIVITY := 0.0042
const HIP_FOV := 75.0

## Set every frame by TouchControls; zero on desktop.
var touch_move := Vector2.ZERO
var aiming := false
var sprinting := false

var _pitch := 0.0
var _recoil := 0.0
var _recoil_pending := Vector2.ZERO
var _step_distance := 0.0
var _semi_auto_ready := true
var _look_input := Vector2.ZERO
var _trauma := 0.0
var _roll := 0.0
var _fall_speed := 0.0
var _was_on_floor := true
var _shake_time := 0.0
var _death_time := 0.0
var _slide_left := 0.0
var _slide_direction := Vector3.ZERO
var _hurt_from := Vector3.ZERO

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera
@onready var view_model: ViewModel = $Head/Camera/ViewModel


func _ready() -> void:
	super()
	weapon_changed.connect(func() -> void:
		view_model.set_weapon(weapon().data, weapon().reload_left <= 0.0 and not view_model.visible))
	reload_started.connect(func(seconds: float) -> void: view_model.reload(seconds, weapon().ammo == 0))
	shot_fired.connect(_on_shot_fired)
	was_hit.connect(_on_hurt)
	landed_hit.connect(_on_landed_hit)


func spawn_at(point: Transform3D, loadout: Array[WeaponData]) -> void:
	super(point, loadout)
	_pitch = 0.0
	_recoil = 0.0
	aiming = false
	head.position.y = STAND_HEIGHT - 0.15
	head.rotation = Vector3.ZERO
	_trauma = 0.0
	_death_time = 0.0
	_slide_left = 0.0
	_recoil_pending = Vector2.ZERO
	view_model.visible = true
	camera.make_current()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.screen_relative * MOUSE_SENSITIVITY)


## Rotates the view. `amount` is radians before user sensitivity and zoom.
func look(amount: Vector2) -> void:
	if not alive:
		return
	var zoom := camera.fov / HIP_FOV
	rotation.y -= amount.x * Game.sensitivity * zoom
	_pitch = clampf(_pitch - amount.y * Game.sensitivity * zoom, -1.5, 1.5)
	_look_input += amount


func muzzle_position() -> Vector3:
	return view_model.muzzle_position() if not is_scoped() else camera.global_position + _forward() * 1.2


## Camera shake, 0..1. Repeated calls add up.
func shake(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)


func _physics_process(delta: float) -> void:
	var can_act := alive and controller != null and controller.is_live()
	var trigger := can_act and Input.is_action_pressed("fire")
	tick(delta, trigger)
	if not alive:
		_update_death_view(delta)
		return
	if can_act:
		_handle_actions()
	_move(delta, can_act)
	_update_view(delta)
	if can_act:
		_handle_fire(trigger)


func _handle_actions() -> void:
	aiming = Input.is_action_pressed("aim") and not weapon().is_reloading()
	if Input.is_action_just_pressed("reload"):
		reload()
	if Input.is_action_just_pressed("switch_weapon"):
		switch_weapon()
	if Input.is_action_just_pressed("crouch"):
		if sprinting and is_on_floor() and _slide_left <= 0.0:
			_start_slide()
		else:
			set_crouching(not crouching)
	if Input.is_action_just_pressed("melee") and try_melee(camera.global_position, _forward()):
		view_model.melee()
		shake(0.12)
	if Input.is_action_just_pressed("grenade") and try_grenade(camera.global_position, _forward()):
		view_model.throw_grenade()
	if Input.is_action_just_pressed("killstreak"):
		controller.use_killstreak(self)


func _handle_fire(trigger: bool) -> void:
	if not trigger:
		_semi_auto_ready = true
		return
	if not weapon().data.automatic and not _semi_auto_ready:
		return
	if weapon().ammo == 0 and _semi_auto_ready:
		Sfx.play(&"dry", 1.0, -6.0)
	var fired := try_fire(camera.global_position, _forward(), aiming)
	if fired or weapon().ammo == 0:
		_semi_auto_ready = false


func _move(delta: float, can_act: bool) -> void:
	var input := Vector2.ZERO
	if can_act:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if touch_move != Vector2.ZERO:
			input = touch_move
	var wants_sprint := Input.is_action_pressed("sprint") or touch_move.y < -0.92
	sprinting = wants_sprint and input.y < -0.5 and not aiming and not Input.is_action_pressed("fire")
	_slide_left = maxf(_slide_left - delta, 0.0)
	if sprinting and crouching and _slide_left <= 0.0:
		set_crouching(false)
	var speed := WALK_SPEED
	if crouching:
		speed = CROUCH_SPEED
	elif sprinting:
		speed = SPRINT_SPEED
	if aiming:
		speed *= 0.6
	var target := (basis * Vector3(input.x, 0, input.y)) * speed * move_factor()
	var accel := GROUND_ACCEL if is_on_floor() else AIR_ACCEL
	if _slide_left > 0.0:
		target = _slide_direction * lerpf(CROUCH_SPEED, SLIDE_SPEED, sqrt(_slide_left / SLIDE_TIME)) * move_factor()
		accel = 90.0
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(target, accel * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif can_act and Input.is_action_just_pressed("jump"):
		if crouching and _slide_left <= 0.0:
			set_crouching(false)
		else:
			# Jumping out of a slide keeps its speed.
			_slide_left = 0.0
			set_crouching(false)
			velocity.y = JUMP_VELOCITY
	_fall_speed = maxf(-velocity.y, 0.0)
	move_and_slide()
	if is_on_floor() and not _was_on_floor and _fall_speed > 3.0:
		view_model.land(_fall_speed)
		Sfx.play(&"step", 0.8, -3.0)
	_was_on_floor = is_on_floor()
	if is_on_floor():
		_step_distance += flat.length() * delta
		if _step_distance > 2.3:
			_step_distance = 0.0
			if not crouching and _slide_left <= 0.0:
				Sfx.play(&"step", randf_range(0.9, 1.1), -10.0)


## Sprint + crouch: a short, fast, low slide in the running direction.
func _start_slide() -> void:
	_slide_left = SLIDE_TIME
	_slide_direction = Vector3(velocity.x, 0, velocity.z).normalized()
	set_crouching(true)
	view_model.land(5.0)
	Sfx.play(&"step", 0.6, -2.0)


func _update_view(delta: float) -> void:
	head.position.y = lerpf(head.position.y, body_height() - 0.15, 1.0 - exp(-14.0 * delta))
	# Recoil is fed in over a few frames: part of it stays, part springs back.
	var step := _recoil_pending * (1.0 - exp(-32.0 * delta))
	_recoil_pending -= step
	_pitch = clampf(_pitch + step.y * 0.45, -1.5, 1.5)
	_recoil += step.y * 0.55
	rotation.y += step.x
	_recoil = lerpf(_recoil, 0.0, 1.0 - exp(-8.0 * delta))
	var flat := basis.inverse() * velocity
	_roll = lerpf(_roll, 0.05 if _slide_left > 0.0 else -flat.x * 0.0032 * (0.3 if aiming else 1.0), 1.0 - exp(-8.0 * delta))
	head.rotation = Vector3(clampf(_pitch + _recoil, -1.55, 1.55), 0, _roll)
	_apply_shake(delta)
	var speed := Vector2(velocity.x, velocity.z).length()
	view_model.update(delta, _look_input, 0.0 if _slide_left > 0.0 else speed, aiming, sprinting and _slide_left <= 0.0, is_on_floor())
	_look_input = Vector2.ZERO
	var hip_fov := HIP_FOV + (8.0 if _slide_left > 0.0 else (4.0 if sprinting else 0.0))
	var blend := smoothstep(0.0, 1.0, view_model.aim_blend)
	camera.fov = lerpf(camera.fov, lerpf(hip_fov, weapon().data.aim_fov, blend), 1.0 - exp(-26.0 * delta))
	# A scoped weapon fills the screen with the HUD scope overlay instead.
	view_model.visible = not is_scoped()


func _apply_shake(delta: float) -> void:
	_trauma = maxf(_trauma - delta * 1.7, 0.0)
	_shake_time += delta
	var power := _trauma * _trauma
	camera.rotation = Vector3(sin(_shake_time * 47.0) * 0.035, sin(_shake_time * 39.0 + 1.3) * 0.03,
		sin(_shake_time * 53.0 + 2.1) * 0.05) * power


## The camera drops to the ground and turns towards whoever fired.
func _update_death_view(delta: float) -> void:
	view_model.visible = false
	_death_time += delta
	var fall := smoothstep(0.0, 0.55, _death_time)
	head.position.y = lerpf(head.position.y, 0.35, 1.0 - exp(-7.0 * delta))
	head.rotation.x = lerp_angle(head.rotation.x, 0.15, 1.0 - exp(-5.0 * delta))
	head.rotation.z = fall * 0.6
	var away := _hurt_from - global_position
	if Vector2(away.x, away.z).length() > 0.5:
		rotation.y = lerp_angle(rotation.y, atan2(-away.x, -away.z), 1.0 - exp(-3.0 * delta))
	camera.fov = lerpf(camera.fov, HIP_FOV, 1.0 - exp(-8.0 * delta))
	_apply_shake(delta)


func is_scoped() -> bool:
	return alive and weapon() != null and weapon().data.has_scope and view_model.aim_blend > 0.9


func _forward() -> Vector3:
	return -camera.global_basis.z


func _on_shot_fired(data: WeaponData) -> void:
	var damp := 0.72 if crouching else 1.0
	_recoil_pending += Vector2(randf_range(-0.4, 0.4), 1.15) * deg_to_rad(data.recoil) * damp
	shake(0.07 + data.recoil * 0.05)
	view_model.fire(data)
	if not is_scoped():
		var side := (camera.global_basis.x - camera.global_basis.z * 0.45).normalized()
		controller.effects.eject_casing(view_model.ejector_position(), side, velocity)


func _on_hurt(amount: float, from: Vector3) -> void:
	_hurt_from = from
	Sfx.play(&"hit_flesh", 0.8, -2.0)
	shake(clampf(amount / 70.0, 0.2, 0.6))


func _on_landed_hit(headshot: bool, killed: bool) -> void:
	if killed:
		Sfx.play(&"marker_kill", 1.0, -2.0)
	Sfx.play(&"marker_head" if headshot else &"marker", randf_range(0.97, 1.03), -5.0)
