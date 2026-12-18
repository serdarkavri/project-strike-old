class_name Minimap
extends Control
## Player-centred radar. Enemies show while firing or while a UAV is up.

const METRES := 24.0
const REVEAL_SECONDS := 1.5

var controller: MatchController


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.09, 0.7))
	var player := controller.player
	var scale_ := size.x * 0.5 / METRES
	var view := Transform2D(player.rotation.y, Vector2.ONE * scale_, 0.0, size * 0.5) \
			* Transform2D(0.0, -_flat(player.global_position))
	draw_set_transform_matrix(view)
	for rect in controller.arena.footprints:
		draw_rect(rect, Color(0.5, 0.55, 0.62, 0.75))
	if Game.mode == Game.Mode.CONQUEST:
		for i in 3:
			var who := controller.point_owner[i]
			var color := MatchController.TEAM_COLORS[who] if who >= 0 else Color(0.8, 0.8, 0.8)
			draw_circle(_flat(Arena.CONQUEST_POINTS[i]), MatchController.CAPTURE_RADIUS, Color(color, 0.45))
	for other in controller.combatants:
		if other == player or not other.alive:
			continue
		var enemy := player.is_enemy(other)
		if enemy and controller.uav_left <= 0.0 and other.clock - other.last_shot_at > REVEAL_SECONDS:
			continue
		draw_circle(_flat(other.global_position), 0.8, Color(1.0, 0.3, 0.25) if enemy else Color(0.4, 0.7, 1.0))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var centre := size * 0.5
	draw_colored_polygon(PackedVector2Array([centre + Vector2(0, -8), centre + Vector2(6, 6), centre + Vector2(-6, 6)]), Color.WHITE)
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.25), false, 2.0)


func _flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)
