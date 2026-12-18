class_name SoldierRig
extends Node3D
## Animated third-person soldier: legs follow movement, spine and arms aim.

const SOLDIER := preload("res://assets/characters/soldier.glb")
const ANIMATIONS := preload("res://assets/characters/soldier_anims.res")
const JOG_SPEED := 3.6
const SPRINT_SPEED := 6.2
const CROUCH_SPEED := 1.7

var gun: WeaponModel

var _model: Node3D
var _animation: AnimationPlayer
var _ik: ArmIK
var _pitch := 0.0
var _leg_yaw := 0.0
var _flinch := Vector2.ZERO
var _kick := 0.0
var _dead := false
var _reload_left := 0.0
var _reload_total := 1.0
var _cloth: Array[StandardMaterial3D] = []


func _ready() -> void:
	_model = SOLDIER.instantiate()
	add_child(_model)
	_model.rotation.y = PI
	_animation = AnimationPlayer.new()
	_model.add_child(_animation)
	_animation.root_node = _animation.get_path_to(_model)
	_animation.add_animation_library("", ANIMATIONS)
	_animation.playback_default_blend_time = 0.18
	_animation.play("Idle")
	var skeleton := _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_ik = ArmIK.new()
	skeleton.add_child(_ik)
	_ik.setup(skeleton, ArmIK.HANDS.soldier_wrist)
	_ik.place_gun = _place_gun
	_ik.set_fingers(ArmIK.HANDS.soldier_fingers.rest)
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			if material != null and material.resource_name == "Cloth":
				var copy := material.duplicate() as StandardMaterial3D
				copy.roughness_texture = null
				copy.roughness = 0.92
				copy.metallic = 0.0
				mesh.set_surface_override_material(surface, copy)
				_cloth.append(copy)


func set_color(color: Color) -> void:
	for material in _cloth:
		material.albedo_color = color


func set_weapon(data: WeaponData) -> void:
	if is_instance_valid(gun):
		if gun.data == data and gun.get_parent() == self:
			return
		gun.queue_free()
	gun = WeaponModel.build(data)
	add_child(gun)
	_ik.set_fingers(ArmIK.HANDS.soldier_fingers["grip" if data.is_pistol() else "rest"])
	_reload_left = 0.0


func reset() -> void:
	_dead = false
	_flinch = Vector2.ZERO
	_ik.weight = 1.0
	_model.rotation = Vector3(0, PI, 0)
	_leg_yaw = 0.0
	_animation.play("Idle", 0.0)


func start_reload(seconds: float) -> void:
	_reload_left = seconds
	_reload_total = seconds


func fire() -> void:
	_kick = 1.0
	gun.fire_flash(true)


## `from` is the world position the hit came from.
func flinch(from: Vector3, amount: float) -> void:
	var local := to_local(from).normalized()
	var strength := clampf(amount / 40.0, 0.35, 1.0)
	_flinch += Vector2(-local.z * -0.55, local.x * -0.45) * strength
	_flinch = _flinch.limit_length(0.9)


func die(from: Vector3) -> void:
	_dead = true
	_reload_left = 0.0
	# The clip falls backwards, so face the shooter before it starts.
	var away := from - global_position
	if Vector2(away.x, away.z).length() > 0.2:
		_model.global_rotation.y = atan2(away.x, away.z)
	_animation.speed_scale = 1.0
	_animation.play("Death01", 0.08, 1.7)
	_ik.twist = 0.0
	if is_instance_valid(gun):
		_drop_gun()


## Local velocity: x = right, z = back. `pitch` is the aim angle in radians.
func update_motion(local_velocity: Vector3, pitch: float, crouching: bool, on_floor: bool, delta: float) -> void:
	_flinch = _flinch.lerp(Vector2.ZERO, 1.0 - exp(-9.0 * delta))
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-18.0 * delta))
	if _dead:
		_ik.weight = move_toward(_ik.weight, 0.0, delta * 7.0)
		return
	_reload_left = maxf(_reload_left - delta, 0.0)
	_pitch = pitch
	var speed := Vector2(local_velocity.x, local_velocity.z).length()
	var yaw := 0.0
	var backwards := false
	if speed > 0.4:
		yaw = atan2(-local_velocity.x, -local_velocity.z)
		if absf(yaw) > 1.75:
			backwards = true
			yaw = wrapf(yaw + PI, -PI, PI)
	_leg_yaw = lerp_angle(_leg_yaw, yaw, 1.0 - exp(-10.0 * delta))
	_model.rotation.y = PI + _leg_yaw
	var clip := "Idle"
	var rate := 1.0
	if not on_floor:
		clip = "Jump"
	elif crouching:
		clip = "Crouch_Fwd" if speed > 0.4 else "Crouch_Idle"
		rate = speed / CROUCH_SPEED if speed > 0.4 else 1.0
	elif speed > 5.6:
		clip = "Sprint"
		rate = speed / SPRINT_SPEED
	elif speed > 0.4:
		clip = "Jog_Fwd"
		rate = speed / JOG_SPEED
	if _animation.current_animation != clip:
		_animation.play(clip)
	_animation.speed_scale = clampf(rate, 0.6, 1.8) * (-1.0 if backwards else 1.0)
	_ik.aim_pitch = pitch
	_ik.twist = -_leg_yaw
	_ik.flinch = _flinch


func _place_gun() -> void:
	if _dead or not is_instance_valid(gun):
		return
	var aim := global_basis.orthonormalized() * Basis(Vector3.RIGHT, _pitch)
	var hold := Vector3(-0.04, -0.06, -0.25) if not gun.data.is_pistol() else Vector3(-0.12, 0.02, -0.34)
	hold.z += _kick * 0.05
	var dip := 0.0
	var reload := 0.0
	if _reload_left > 0.0:
		reload = sin(PI * (1.0 - _reload_left / _reload_total))
		dip = reload * 0.35
	gun.global_transform = Transform3D(aim * Basis(Vector3.RIGHT, _kick * 0.06 - dip), _ik.shoulder_position() + aim * hold)
	_ik.right_hand = gun.global_transform * ArmIK.grip_pose(gun)
	var left := ArmIK.support_pose(gun)
	if reload > 0.0:
		left = left.interpolate_with(ArmIK.magazine_pose(gun), minf(reload * 1.6, 1.0))
	_ik.left_hand = gun.global_transform * left


func _drop_gun() -> void:
	var dropped := gun
	var start := dropped.global_transform
	remove_child(dropped)
	get_parent().get_parent().add_child(dropped)
	dropped.global_transform = start
	gun = null
	var ground := global_position + Vector3.UP * 0.05 - global_basis.z * 0.6
	var tween := dropped.create_tween()
	tween.tween_property(dropped, "global_position", ground, 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(dropped, "rotation", Vector3(0, start.basis.get_euler().y + 0.8, PI * 0.5), 0.4)
	tween.tween_interval(8.0)
	tween.tween_callback(dropped.queue_free)
