class_name HudOverlay
extends Control
## Crosshair, hitmarker, sniper scope, hurt vignette and damage direction.

var player: Player

var _hit_left := 0.0
var _hit_color := Color.WHITE
var _hurt := 0.0
var _hurt_from := Vector3.ZERO
var _gap := 10.0
var _hit_size := 1.0


func show_hitmarker(headshot: bool, killed: bool) -> void:
	_hit_left = 0.42 if killed else 0.2
	_hit_size = 1.9 if killed else 1.5
	_hit_color = Color(1.0, 0.25, 0.2) if killed else (Color(1.0, 0.8, 0.2) if headshot else Color.WHITE)


## Crosshair blooms with every shot.
func kick(data: WeaponData) -> void:
	_gap += 5.0 + data.recoil * 5.0


func show_damage(amount: float, from: Vector3) -> void:
	_hurt = clampf(_hurt + amount / 45.0, 0.35, 1.0)
	_hurt_from = from


func _process(delta: float) -> void:
	_hit_left = maxf(_hit_left - delta, 0.0)
	_hit_size = lerpf(_hit_size, 1.0, 1.0 - exp(-20.0 * delta))
	_hurt = maxf(_hurt - delta * 1.1, 0.0)
	if player.alive and player.weapon():
		var half_fov := deg_to_rad(player.camera.fov) * 0.5
		var target := tan(deg_to_rad(player.current_spread(player.aiming))) / tan(half_fov) * size.y * 0.5
		_gap = lerpf(_gap, clampf(target, 3.0, 120.0), 1.0 - exp(-18.0 * delta))
	queue_redraw()


func _draw() -> void:
	var centre := size * 0.5
	if player.is_scoped():
		_draw_scope(centre)
	elif player.alive and not player.aiming:
		for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(centre + direction * _gap, centre + direction * (_gap + 11), Color(0, 0, 0, 0.5), 4.0)
			draw_line(centre + direction * _gap, centre + direction * (_gap + 10), Color(1, 1, 1, 0.9), 2.0)
	if _hit_left > 0.0:
		for direction: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			var color := Color(_hit_color, clampf(_hit_left * 9.0, 0.0, 1.0))
			var from := centre + direction * 6.0 * _hit_size
			var to := centre + direction * 15.0 * _hit_size
			draw_line(from, to, Color(0, 0, 0, color.a * 0.5), 5.0)
			draw_line(from, to, color, 2.5)
	var low := clampf(1.0 - player.health / 45.0, 0.0, 1.0) * 0.5 if player.alive else 0.0
	var red := maxf(_hurt * 0.6, low)
	if red > 0.01:
		for i in 6:
			var inset := i * 14.0
			draw_rect(Rect2(Vector2.ONE * (inset + 7), size - Vector2.ONE * (inset * 2 + 14)), Color(0.7, 0.03, 0.02, red * (1.0 - i / 6.0)), false, 14.0)
	if _hurt > 0.05 and player.alive:
		var local := player.to_local(_hurt_from)
		var angle := atan2(local.x, -local.z) - PI * 0.5
		draw_arc(centre, 120.0, angle - 0.3, angle + 0.3, 16, Color(1.0, 0.15, 0.1, _hurt), 7.0)


func _draw_scope(centre: Vector2) -> void:
	var radius := size.y * 0.46
	var thickness := size.length()
	draw_arc(centre, radius + thickness * 0.5, 0, TAU, 96, Color.BLACK, thickness)
	draw_line(centre - Vector2(radius, 0), centre + Vector2(radius, 0), Color(0, 0, 0, 0.85), 1.5)
	draw_line(centre - Vector2(0, radius), centre + Vector2(0, radius), Color(0, 0, 0, 0.85), 1.5)
	draw_circle(centre, 2.5, Color(1.0, 0.2, 0.1))
