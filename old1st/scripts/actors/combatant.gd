class_name Combatant
extends CharacterBody3D
## Shared by player and bots: health, loadout, hitscan fire, melee, grenades.

signal died(victim: Combatant, killer: Combatant, headshot: bool, weapon_name: String)
signal was_hit(amount: float, from_position: Vector3)
signal landed_hit(headshot: bool, killed: bool)
signal weapon_changed
signal shot_fired(data: WeaponData)
signal reload_started(seconds: float)

const MAX_HEALTH := 100.0
const REGEN_DELAY := 5.0
const REGEN_RATE := 30.0
const GRAVITY := 20.0
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.2
const MELEE_RANGE := 2.3
const MELEE_COOLDOWN := 0.8
const GRENADE_COOLDOWN := 1.0
const SPAWN_PROTECTION := 1.5
const WORLD_MASK := 1
const SHOT_MASK := 1 | 2

var display_name := "Soldier"
## -1 means no team (everyone is an enemy).
var team := -1
var perk: Game.Perk = Game.Perk.NONE
var controller: MatchController

var health := MAX_HEALTH
var alive := false
var crouching := false
var grenades := 2
var weapons: Array[WeaponState] = []
var weapon_index := 0

var kills := 0
var deaths := 0
var assists := 0
var score := 0
var streak := 0
var gun_level := 0

var clock := 0.0
var last_shot_at := -100.0
var last_hurt_at := -100.0
var protected_until := 0.0
## Damage dealt to this combatant since spawning, keyed by attacker.
var damage_log: Dictionary[Combatant, float] = {}

var _melee_ready_at := 0.0
var _grenade_ready_at := 0.0
var _trigger_held := false

@onready var collider: CollisionShape3D = $Collider


func _ready() -> void:
	add_to_group("combatants")
	collision_layer = 2
	collision_mask = 1 | 2
	# Every instance resizes its own capsule when crouching.
	collider.shape = collider.shape.duplicate()
	set_crouching(false)


func spawn_at(point: Transform3D, loadout: Array[WeaponData]) -> void:
	global_transform = point
	velocity = Vector3.ZERO
	health = MAX_HEALTH
	alive = true
	streak = 0
	grenades = 2
	damage_log.clear()
	last_hurt_at = -100.0
	protected_until = clock + SPAWN_PROTECTION
	collider.set_deferred("disabled", false)
	visible = true
	set_crouching(false)
	set_loadout(loadout)


func set_loadout(loadout: Array[WeaponData]) -> void:
	weapons.clear()
	for data in loadout:
		var state := WeaponState.new(data)
		if perk == Game.Perk.SCAVENGER:
			state.reserve *= 2
		weapons.append(state)
	weapon_index = 0
	weapon_changed.emit()


func weapon() -> WeaponState:
	return weapons[weapon_index] if weapon_index < weapons.size() else null


func switch_weapon() -> void:
	if not alive or weapons.size() < 2:
		return
	weapon().cancel_reload()
	weapon_index = (weapon_index + 1) % weapons.size()
	weapon().cooldown = 0.35
	weapon_changed.emit()


func reload() -> void:
	if not alive or weapon() == null:
		return
	var speed := 1.35 if perk == Game.Perk.QUICK_HANDS else 1.0
	if weapon().start_reload(speed):
		Sfx.play_at(weapon().data.reload_sound, eye_position(), 1.0, -5.0)
		reload_started.emit(weapon().reload_left)


func move_factor() -> float:
	var factor := weapon().data.move_multiplier if weapon() else 1.0
	return factor * (1.1 if perk == Game.Perk.LIGHT_FOOT else 1.0)


func is_enemy(other: Combatant) -> bool:
	return other != self and (team == -1 or other.team != team)


func body_height() -> float:
	return CROUCH_HEIGHT if crouching else STAND_HEIGHT


func eye_position() -> Vector3:
	return global_position + Vector3.UP * (body_height() - 0.15)


func chest_position() -> Vector3:
	return global_position + Vector3.UP * (body_height() * 0.62)


## Overridden to return the visible gun's muzzle; only used for tracers.
func muzzle_position() -> Vector3:
	return eye_position()


func set_crouching(value: bool) -> void:
	if not value and crouching and not _has_headroom():
		return
	crouching = value
	var capsule := collider.shape as CapsuleShape3D
	capsule.height = body_height()
	collider.position.y = body_height() * 0.5


## Advances timers. Subclasses call this once per physics tick.
func tick(delta: float, trigger_held: bool) -> void:
	clock += delta
	_trigger_held = trigger_held
	if not alive:
		return
	if weapon() and weapon().tick(delta, trigger_held):
		weapon_changed.emit()
	if health < MAX_HEALTH and clock - last_hurt_at > REGEN_DELAY:
		health = minf(health + REGEN_RATE * delta, MAX_HEALTH)
	if global_position.y < -10.0:
		take_damage(1000.0, null, false, "Gravity", global_position)


func try_fire(origin: Vector3, direction: Vector3, aiming: bool) -> bool:
	var state := weapon()
	if not alive or state == null:
		return false
	if state.ammo <= 0:
		reload()
		return false
	if not state.can_fire():
		return false
	state.consume_shot()
	protected_until = 0.0
	last_shot_at = clock
	var data := state.data
	Sfx.shot(data, origin, self is Player)
	var spread := current_spread(aiming)
	for i in data.pellets:
		_fire_ray(origin, _scatter(direction, spread), data, i < 3)
	shot_fired.emit(data)
	return true


func current_spread(aiming: bool) -> float:
	var data := weapon().data
	var spread := data.aim_spread if aiming else data.hip_spread
	var speed := Vector2(velocity.x, velocity.z).length()
	spread *= 1.0 + speed * (0.04 if aiming else 0.12)
	if not is_on_floor():
		spread *= 1.8
	if crouching:
		spread *= 0.75
	return spread


func try_melee(origin: Vector3, direction: Vector3) -> bool:
	if not alive or clock < _melee_ready_at:
		return false
	_melee_ready_at = clock + MELEE_COOLDOWN
	protected_until = 0.0
	var hit := _raycast(origin, origin + direction * MELEE_RANGE)
	if hit and hit.collider is Combatant:
		_damage_target(hit.collider, 100.0, false, "Knife")
		controller.effects.blood(hit.position, -direction)
	elif hit:
		controller.effects.impact(hit.position, hit.normal, hit.collider.get_meta("surface", Effects.Surface.CONCRETE))
	return true


func try_grenade(origin: Vector3, direction: Vector3) -> bool:
	if not alive or grenades <= 0 or clock < _grenade_ready_at:
		return false
	_grenade_ready_at = clock + GRENADE_COOLDOWN
	grenades -= 1
	protected_until = 0.0
	var grenade := Grenade.new()
	grenade.thrower = self
	controller.effects.add_child(grenade)
	# Start no further than the nearest wall so it cannot be thrown through it.
	var start := origin + direction * 0.6
	var blocked := _raycast(origin, start, WORLD_MASK)
	grenade.global_position = origin if blocked else start
	grenade.linear_velocity = direction * 16.0 + Vector3.UP * 3.5 + velocity * 0.4
	return true


func take_damage(amount: float, attacker: Combatant, headshot: bool, weapon_name: String, from: Vector3) -> void:
	if not alive or clock < protected_until or not controller.is_live():
		return
	if attacker != null and attacker != self and not attacker.is_enemy(self):
		return
	if perk == Game.Perk.KEVLAR:
		amount *= 0.85
	var dealt := minf(amount, health)
	health -= dealt
	last_hurt_at = clock
	if attacker != null and attacker != self:
		damage_log[attacker] = damage_log.get(attacker, 0.0) + dealt
	was_hit.emit(amount, from)
	var killed := health <= 0.0
	if attacker != null and attacker != self:
		attacker.landed_hit.emit(headshot, killed)
	if killed:
		_die(attacker, headshot, weapon_name)


func _die(killer: Combatant, headshot: bool, weapon_name: String) -> void:
	alive = false
	velocity = Vector3.ZERO
	collider.set_deferred("disabled", true)
	died.emit(self, killer, headshot, weapon_name)


func _damage_target(target: Combatant, amount: float, headshot: bool, weapon_name: String) -> void:
	target.take_damage(amount, self, headshot, weapon_name, global_position)


func _fire_ray(origin: Vector3, direction: Vector3, data: WeaponData, show_tracer: bool) -> void:
	var end := origin + direction * data.max_range
	var hit := _raycast(origin, end)
	if hit:
		end = hit.position
		if hit.collider is Combatant:
			var target := hit.collider as Combatant
			var headshot: bool = end.y - target.global_position.y > target.body_height() - 0.36
			var travelled := origin.distance_to(end) / data.max_range
			var falloff := remap(clampf(travelled, 0.5, 1.0), 0.5, 1.0, 1.0, 0.6)
			var amount := data.damage * falloff * (data.headshot_multiplier if headshot else 1.0)
			_damage_target(target, amount, headshot, data.display_name)
			controller.effects.blood(end, -direction)
		else:
			controller.effects.impact(end, hit.normal, hit.collider.get_meta("surface", Effects.Surface.CONCRETE))
	if show_tracer:
		controller.effects.tracer(muzzle_position(), end)


func _raycast(from: Vector3, to: Vector3, mask := SHOT_MASK) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query)


func _scatter(direction: Vector3, degrees: float) -> Vector3:
	var side := direction.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = Vector3.RIGHT
	side = side.normalized()
	var radius := tan(deg_to_rad(degrees)) * sqrt(randf())
	var angle := randf() * TAU
	var up := side.cross(direction)
	return (direction + side * cos(angle) * radius + up * sin(angle) * radius).normalized()


func _has_headroom() -> bool:
	var base := global_position + Vector3.UP * (CROUCH_HEIGHT - 0.1)
	return _raycast(base, global_position + Vector3.UP * (STAND_HEIGHT + 0.05), WORLD_MASK).is_empty()
