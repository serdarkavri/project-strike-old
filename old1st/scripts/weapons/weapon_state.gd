class_name WeaponState
extends RefCounted
## Runtime ammo, cooldown and reload state for one carried weapon.

var data: WeaponData
var ammo := 0
var reserve := 0
var cooldown := 0.0
var reload_left := 0.0


func _init(weapon: WeaponData) -> void:
	data = weapon
	refill()


func refill() -> void:
	ammo = data.magazine
	reserve = data.reserve
	cooldown = 0.0
	reload_left = 0.0


func is_reloading() -> bool:
	return reload_left > 0.0


func can_fire() -> bool:
	return ammo > 0 and cooldown <= 0.0 and not is_reloading()


func consume_shot() -> void:
	ammo -= 1
	# Carry the negative remainder so fire rate stays exact at any tick rate.
	cooldown += data.seconds_per_shot()


func start_reload(speed := 1.0) -> bool:
	if is_reloading() or ammo >= data.magazine or reserve <= 0:
		return false
	reload_left = data.reload_time / speed
	return true


func cancel_reload() -> void:
	reload_left = 0.0


## Returns true on the tick a reload completes.
func tick(delta: float, trigger_held: bool) -> bool:
	cooldown -= delta
	if not trigger_held or ammo == 0:
		cooldown = maxf(cooldown, 0.0)
	else:
		cooldown = maxf(cooldown, -delta)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			reload_left = 0.0
			var moved := mini(data.magazine - ammo, reserve)
			ammo += moved
			reserve -= moved
			return true
	return false
