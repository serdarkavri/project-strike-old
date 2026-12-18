class_name Grenade
extends RigidBody3D
## Frag grenade: bounces, then explodes after its fuse.

const FUSE := 2.6
const RADIUS := 6.5
const DAMAGE := 130.0
const THROW_SPEED := 16.0
const LOB_SPEED := 9.0
const THROW_UP := 3.5
const LOB_UP := 2.0
const CARRY_SCALE := 0.4
## Trajectory preview constants: must match the RigidBody gravity and bounce.
const SIM_GRAVITY := 9.8
const SIM_STEP := 0.03
const SIM_BOUNCE_KEEP := 0.68
const SIM_BOUNCE_LOSS := 0.35
const SIM_REST_SPEED := 0.55
const SIM_MAX_BOUNCES := 4

var thrower: Combatant
var _fuse_left := FUSE


## Launch velocity shared by the real throw and the HUD trajectory preview.
static func launch(direction: Vector3, carried: Vector3, lob: bool) -> Vector3:
	var speed := LOB_SPEED if lob else THROW_SPEED
	var up := LOB_UP if lob else THROW_UP
	return direction * speed + Vector3.UP * up + carried * CARRY_SCALE


## Simulates the grenade flight from `origin` until it rests or the fuse ends.
## `points` is the preview polyline cut at `max_distance` metres of arc length;
## `limited` is true when that cut happened before the landing point.
## The simulation keeps running past the cut so the caller knows if it lands.
static func simulate(space: PhysicsDirectSpaceState3D, origin: Vector3, velocity: Vector3, max_distance: float) -> Dictionary:
	var points := PackedVector3Array([origin])
	var bounces := PackedVector3Array()
	var at := origin
	var vel := velocity
	var arc := 0.0
	var limit := maxf(max_distance, 0.5)
	var limited := false
	var landed := false
	var end_pos := origin
	var end_normal := Vector3.UP
	var steps := int(FUSE / SIM_STEP)
	for i in steps:
		var next := at + vel * SIM_STEP
		vel.y -= SIM_GRAVITY * SIM_STEP
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, next, 1))
		var seg_end := next
		var hit_normal := Vector3.UP
		var bounced := false
		if not hit.is_empty():
			hit_normal = (hit.normal as Vector3).normalized()
			seg_end = (hit.position as Vector3) + hit_normal * 0.045
			bounced = true
		var seg_len := at.distance_to(seg_end)
		if not limited:
			if arc + seg_len >= limit:
				var cut := at.lerp(seg_end, clampf((limit - arc) / maxf(seg_len, 0.0001), 0.0, 1.0))
				points.append(cut)
				limited = true
			else:
				points.append(seg_end)
				if bounced and bounces.size() < SIM_MAX_BOUNCES:
					bounces.append(seg_end)
		arc += seg_len
		end_pos = seg_end
		if bounced:
			end_normal = hit_normal
			var vn := hit_normal * vel.dot(hit_normal)
			var vt := vel - vn
			vel = vt * SIM_BOUNCE_KEEP - vn * SIM_BOUNCE_LOSS
			at = seg_end
			if vel.length() < SIM_REST_SPEED and hit_normal.y > 0.65:
				landed = true
				break
		else:
			end_normal = Vector3.UP
			at = next
	return {
		"points": points,
		"bounces": bounces,
		"end_pos": end_pos,
		"end_normal": end_normal,
		"landed": landed,
		"limited": limited,
	}


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	mass = 0.4
	continuous_cd = true
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.bounce = 0.35
	physics_material_override.friction = 0.8
	angular_damp = 3.0
	var sphere := SphereShape3D.new()
	sphere.radius = 0.09
	var shape := CollisionShape3D.new()
	shape.shape = sphere
	add_child(shape)
	var view := (preload("res://assets/weapons/grenade.glb") as PackedScene).instantiate() as Node3D
	view.position.z = 0.033
	add_child(view)
	angular_velocity = Vector3(randf_range(-9, 9), randf_range(-4, 4), randf_range(-9, 9))


func _physics_process(delta: float) -> void:
	_fuse_left -= delta
	if _fuse_left <= 0.0:
		var root := get_parent() as Effects
		if root != null:
			explode(root, global_position, RADIUS, DAMAGE, thrower, "Grenade")
		queue_free()


## Radial damage with wall occlusion. Also used by the airstrike.
static func explode(root: Effects, at: Vector3, radius: float, damage: float, owner_: Combatant, label: String) -> void:
	if root == null:
		return
	var blast_radius := maxf(radius, 0.001)
	root.explosion(at, blast_radius)
	Sfx.play_at(&"explosion", at, 1.0, 6.0)
	var space := root.get_world_3d().direct_space_state
	for node in root.get_tree().get_nodes_in_group("combatants"):
		var target := node as Combatant
		var distance := at.distance_to(target.chest_position())
		if target is Player:
			var viewer := target as Player
			viewer.shake(clampf(1.4 - distance / (blast_radius * 3.0), 0.0, 1.0))
			var proximity := clampf(1.0 - distance / (blast_radius * 1.6), 0.0, 1.0)
			if proximity > 0.05:
				viewer.blast_feedback(proximity)
		if not target.alive or distance > blast_radius:
			continue
		var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.15, target.chest_position(), 1)
		if space.intersect_ray(query).is_empty():
			var blast_dir := (target.chest_position() - at).normalized()
			target._last_hit_impulse = (blast_dir + Vector3.UP * 0.45).normalized() * 14.0
			target._last_hit_zone = &"chest"
			target.take_damage(damage * (1.0 - 0.75 * distance / blast_radius), owner_, false, label, at)
