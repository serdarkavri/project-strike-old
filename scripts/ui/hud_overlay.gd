class_name HudOverlay
extends Control
## CS2 crosshair, hitmarker, floating damage numbers, active bleeding drips (stops on regen),
## sniper scope, directional damage arc and nuke flash.

var player: Player

var _hit_left := 0.0
var _hit_color := Color.WHITE
var _hit_ring_left := 0.0
var _hit_is_kill := false
var _hit_is_headshot := false
var _blast_flash := 0.0
var _hurt := 0.0
var _hurt_from := Vector3.ZERO
var _gap := 8.0
var _hit_size := 1.0
var _nuke_flash := 0.0
var _bleed_intensity := 0.0
var _regen_flash := 0.0
var _was_bleeding := false
var _drip_spawn := 0.0
var _drips: Array[Dictionary] = []
var _dmg_popups: Array[Dictionary] = []
var _score_pops: Array[Dictionary] = []


func show_hitmarker(headshot: bool, killed: bool) -> void:
	if Settings.hardcore_mode or not Settings.show_hitmarker:
		return
	_hit_is_kill = killed
	_hit_is_headshot = headshot
	if killed:
		_hit_left = 0.55
		_hit_size = 2.1
		_hit_ring_left = 0.45
		_hit_color = Color(1.0, 0.24, 0.2)
	elif headshot:
		_hit_left = 0.28
		_hit_size = 1.7
		_hit_color = Color(1.0, 0.82, 0.22)
	else:
		_hit_left = 0.22
		_hit_size = 1.45
		_hit_color = Color.WHITE


func show_damage_number(amount: float, world_pos: Vector3, headshot: bool, killed: bool) -> void:
	if Settings.hardcore_mode or not Settings.show_damage_numbers:
		return
	_dmg_popups.append({
		"pos": world_pos + Vector3(randf_range(-0.12, 0.12), 0.18, randf_range(-0.12, 0.12)),
		"text": str(int(round(amount))) + ("!" if headshot else ""),
		"color": UiTheme.RED if killed else (UiTheme.AMBER if headshot else Color.WHITE),
		"age": 0.0,
		"size": 20 if headshot or killed else 15,
	})
	if _dmg_popups.size() > 14:
		_dmg_popups.pop_front()


## Score gain popup under the crosshair ("+100  ENEMY DOWN"), rises and fades in 0.75 s.
func show_score_popup(text: String, points: int) -> void:
	if Settings.hardcore_mode or points <= 0:
		return
	_score_pops.append({
		"text": "+%d  %s" % [points, text],
		"age": 0.0,
		"life": 0.75,
	})
	if _score_pops.size() > 5:
		_score_pops.pop_front()


## Crosshair blooms with every shot.
func kick(data: WeaponData) -> void:
	_gap += 4.5 + data.recoil * 4.5


func show_damage(amount: float, from: Vector3) -> void:
	_hurt = clampf(_hurt + amount / 45.0, 0.35, 1.0)
	_hurt_from = from
	# Immediate impact blood streaks on screen edge
	var count := clampi(int(amount / 18.0) + 1, 1, 4)
	for i in count:
		_spawn_screen_drip()


func trigger_nuke_flash() -> void:
	_nuke_flash = 1.0


## Close explosion screen flash (0..1), decays quickly in _process.
func show_blast(strength: float) -> void:
	_blast_flash = maxf(_blast_flash, clampf(strength, 0.0, 1.0))


func _spawn_screen_drip() -> void:
	if size.x <= 1.0:
		return
	var edge := randi() % 3  # 0=top, 1=left, 2=right
	var x := randf_range(24.0, size.x - 24.0)
	var y := randf_range(0.0, 28.0)
	if edge == 1:
		x = randf_range(4.0, 44.0)
		y = randf_range(20.0, size.y * 0.55)
	elif edge == 2:
		x = randf_range(size.x - 44.0, size.x - 4.0)
		y = randf_range(20.0, size.y * 0.55)
	_drips.append({
		"x": x,
		"y": y,
		"len": randf_range(16.0, 48.0),
		"speed": randf_range(26.0, 62.0),
		"radius": randf_range(3.0, 6.5),
		"age": 0.0,
		"life": randf_range(1.6, 2.8),
	})
	if _drips.size() > 22:
		_drips.pop_front()


func _process(delta: float) -> void:
	_hit_left = maxf(_hit_left - delta, 0.0)
	_hit_ring_left = maxf(_hit_ring_left - delta, 0.0)
	_hit_size = lerpf(_hit_size, 1.0, 1.0 - exp(-20.0 * delta))
	_hurt = maxf(_hurt - delta * 1.1, 0.0)
	_blast_flash = maxf(_blast_flash - delta * 1.8, 0.0)
	_nuke_flash = maxf(_nuke_flash - delta * 0.6, 0.0)
	_regen_flash = maxf(_regen_flash - delta * 1.6, 0.0)

	if player != null and player.alive and player.weapon() != null:
		var half_fov := deg_to_rad(player.camera.fov) * 0.5
		var target := tan(deg_to_rad(player.current_spread(player.aiming))) / maxf(tan(half_fov), 0.01) * size.y * 0.38
		_gap = lerpf(_gap, clampf(target, 0.0, 96.0), 1.0 - exp(-18.0 * delta))

	# Active screen bleeding while wounded; immediately stops & clears once regen begins.
	var bleeding := player != null and player.is_bleeding()
	var regenerating := player != null and player.is_regenerating()
	if _was_bleeding and regenerating:
		_regen_flash = 0.65
	_was_bleeding = bleeding
	var target_bleed := clampf(1.0 - player.health / maxf(player.max_health(), 1.0), 0.25, 1.0) if bleeding else 0.0
	_bleed_intensity = lerpf(_bleed_intensity, target_bleed, 1.0 - exp((-4.5 if bleeding else -8.0) * delta))

	if bleeding:
		_drip_spawn -= delta
		if _drip_spawn <= 0.0:
			_drip_spawn = lerpf(0.55, 0.18, _bleed_intensity)
			_spawn_screen_drip()

	var alive_drips: Array[Dictionary] = []
	var drain_mult := 1.0 if bleeding else 2.8  # Drips dry quickly when healing begins
	for d: Dictionary in _drips:
		d.age = (d.age as float) + delta * drain_mult
		d.y = (d.y as float) + (d.speed as float) * delta * (1.0 if bleeding else 0.3)
		if (d.age as float) < (d.life as float):
			alive_drips.append(d)
	_drips = alive_drips

	var alive_popups: Array[Dictionary] = []
	for p: Dictionary in _dmg_popups:
		p.age = (p.age as float) + delta
		p.pos = (p.pos as Vector3) + Vector3.UP * (0.65 * delta)
		if (p.age as float) < 0.75:
			alive_popups.append(p)
	_dmg_popups = alive_popups
	var alive_scores: Array[Dictionary] = []
	for sp: Dictionary in _score_pops:
		sp.age = (sp.age as float) + delta
		if (sp.age as float) < (sp.life as float):
			alive_scores.append(sp)
	_score_pops = alive_scores
	queue_redraw()


func _draw() -> void:
	if player == null:
		return
	var centre := size * 0.5
	if player.holding_grenade and player.alive and Settings.grenade_preview_enabled and not Settings.hardcore_mode:
		_draw_grenade_preview()
	if player.is_scoped():
		_draw_scope(centre)
	elif player.alive and not Settings.hardcore_mode:
		if not player.aiming or Settings.crosshair_show_in_ads:
			UiTheme.draw_cs2_crosshair(self, centre, _gap, player.current_recoil_offset())

	if _hit_left > 0.0 and not Settings.hardcore_mode:
		_draw_hitmarker(centre)

	if not _dmg_popups.is_empty() and player.camera != null and not Settings.hardcore_mode:
		var font := get_theme_default_font()
		for p: Dictionary in _dmg_popups:
			var wp: Vector3 = p.pos
			if player.camera.is_position_behind(wp):
				continue
			var sp := player.camera.unproject_position(wp)
			var alpha := clampf(1.0 - (p.age as float) / 0.75, 0.0, 1.0)
			var col := Color(p.color as Color, alpha)
			draw_string(font, sp + Vector2(1, 1), p.text as String, HORIZONTAL_ALIGNMENT_CENTER, -1, p.size as int, Color(0, 0, 0, alpha * 0.8))
			draw_string(font, sp, p.text as String, HORIZONTAL_ALIGNMENT_CENTER, -1, p.size as int, col)

	if not _score_pops.is_empty() and not Settings.hardcore_mode:
		var font := get_theme_default_font()
		for idx in _score_pops.size():
			var sp: Dictionary = _score_pops[idx]
			var progress := (sp.age as float) / (sp.life as float)
			var alpha := clampf(minf(progress * 6.0, (1.0 - progress) * 2.5), 0.0, 1.0)
			var text := sp.text as String
			var pos := centre + Vector2(0.0, 70.0 + float(idx) * 18.0 - 26.0 * progress)
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			draw_string(font, pos + Vector2(-width * 0.5 + 1.0, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.0, 0.0, 0.0, alpha * 0.75))
			draw_string(font, pos + Vector2(-width * 0.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(UiTheme.AMBER, alpha))

	# Crimson vignette while hurt or actively bleeding (clears cleanly during regen)
	var pulse := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.008)
	var red := maxf(_hurt * 0.6, _bleed_intensity * 0.45 * pulse)
	# Low-health heartbeat pulse: steady red rim that throbs with the heartbeat timer.
	if player.alive and Settings.low_health_heartbeat and player.health < 30.0:
		var low := clampf(1.0 - player.health / 30.0, 0.0, 1.0)
		var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.0065)
		red = maxf(red, (0.16 + 0.18 * low) * beat)
	if red > 0.01:
		for i in 6:
			var inset := i * 14.0
			draw_rect(Rect2(Vector2.ONE * (inset + 7), size - Vector2.ONE * (inset * 2 + 14)), Color(0.62, 0.02, 0.02, red * (1.0 - i / 6.0)), false, 14.0)

	# Active crimson blood drip streaks along screen borders
	for d: Dictionary in _drips:
		var frac := (d.age as float) / maxf(d.life as float, 0.01)
		var alpha := clampf((1.0 - frac) * 0.78, 0.0, 0.78)
		var x: float = d.x
		var y: float = d.y
		var seg_len: float = d.len
		var rad: float = d.radius
		draw_line(Vector2(x, maxf(y - seg_len, 0.0)), Vector2(x, y), Color(0.45, 0.01, 0.01, alpha * 0.85), rad * 0.85)
		draw_circle(Vector2(x, y), rad, Color(0.55, 0.015, 0.015, alpha))

	# Subtle emerald heal edge flash when bleeding stops and regeneration begins
	if _regen_flash > 0.01:
		for i in 3:
			var inset := i * 10.0
			draw_rect(Rect2(Vector2.ONE * (inset + 5), size - Vector2.ONE * (inset * 2 + 10)), Color(0.18, 0.90, 0.62, _regen_flash * 0.22 * (1.0 - i / 3.0)), false, 10.0)

	if _hurt > 0.05 and player.alive:
		var local := player.to_local(_hurt_from)
		var angle := atan2(local.x, -local.z) - PI * 0.5
		draw_arc(centre, 120.0, angle - 0.3, angle + 0.3, 16, Color(1.0, 0.15, 0.1, _hurt), 7.0)
		# Inner wedge next to the crosshair points straight at the damage source.
		var half := 0.30
		var tip := centre + Vector2(cos(angle), sin(angle)) * 88.0
		var wing_a := centre + Vector2(cos(angle - half), sin(angle - half)) * 52.0
		var wing_b := centre + Vector2(cos(angle + half), sin(angle + half)) * 52.0
		draw_colored_polygon(PackedVector2Array([tip, wing_a, wing_b]), Color(1.0, 0.18, 0.12, clampf(_hurt, 0.0, 1.0) * 0.55))

	if _blast_flash > 0.01:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.93, 0.82, _blast_flash * 0.55))

	if _nuke_flash > 0.01:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.96, 0.88, _nuke_flash * 0.9))


func _draw_scope(centre: Vector2) -> void:
	var radius := size.y * 0.46
	var thickness := size.length()
	draw_arc(centre, radius + thickness * 0.5, 0, TAU, 96, Color.BLACK, thickness)
	draw_line(centre - Vector2(radius, 0), centre + Vector2(radius, 0), Color(0, 0, 0, 0.85), 1.5)
	draw_line(centre - Vector2(0, radius), centre + Vector2(0, radius), Color(0, 0, 0, 0.85), 1.5)
	draw_circle(centre, 2.5, Color(1.0, 0.2, 0.1))


## Hitmarker 2.0: body X, yellow headshot diamond, kill linger with an expanding shockwave ring.
func _draw_hitmarker(centre: Vector2) -> void:
	var fade := clampf(_hit_left * 9.0, 0.0, 1.0)
	var color := Color(_hit_color, fade)
	var feedback := clampf(Settings.hit_feedback, 0.0, 1.0)
	var marker := _hit_size * lerpf(0.6, 1.0, feedback)
	if _hit_is_kill and _hit_ring_left > 0.0:
		var progress := 1.0 - _hit_ring_left / 0.45
		var eased := 1.0 - pow(1.0 - progress, 3.0)
		var radius := lerpf(12.0, 42.0, eased) * lerpf(0.7, 1.0, feedback)
		var ring_alpha := clampf(_hit_ring_left / 0.28, 0.0, 1.0) * 0.9
		draw_arc(centre, radius, 0.0, TAU, 36, Color(0.0, 0.0, 0.0, ring_alpha * 0.55), 6.5, true)
		draw_arc(centre, radius, 0.0, TAU, 36, Color(_hit_color, ring_alpha), 3.0, true)
	if _hit_is_headshot and _hit_left > 0.08:
		var d := 9.5 * marker
		var diamond := PackedVector2Array([
			centre + Vector2(0.0, -d), centre + Vector2(d, 0.0), centre + Vector2(0.0, d),
			centre + Vector2(-d, 0.0), centre + Vector2(0.0, -d),
		])
		draw_polyline(diamond, Color(0.0, 0.0, 0.0, color.a * 0.5), 4.6, true)
		draw_polyline(diamond, color, 2.0, true)
	var outer_base := 16.5 if _hit_is_kill else 15.0
	for direction: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		var from := centre + direction * 6.0 * marker
		var to := centre + direction * outer_base * marker
		draw_line(from, to, Color(0, 0, 0, color.a * 0.55), 5.0, true)
		draw_line(from, to, color, 2.5, true)


## CS2-style grenade flight preview: polyline cut at Settings.grenade_preview_distance,
## bounce markers, blast-radius ring, landing bullseye and a live metre readout.
func _draw_grenade_preview() -> void:
	var world := player.get_world_3d()
	if world == null or player.camera == null:
		return
	var camera := player.camera
	var space := world.direct_space_state
	var direction := -camera.global_basis.z
	var origin := camera.global_position
	var start := origin
	var candidate := origin + direction * 0.6
	if space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, candidate, 1)).is_empty():
		start = candidate
	var lob := Input.is_action_pressed("aim")
	var sim := Grenade.simulate(space, start, Grenade.launch(direction, player.velocity, lob), Settings.grenade_preview_distance)
	var points: PackedVector3Array = sim.points
	var bounces: PackedVector3Array = sim.bounces
	var limited: bool = sim.limited
	var landed: bool = sim.landed
	var end_pos: Vector3 = sim.end_pos
	var end_normal: Vector3 = sim.end_normal
	var distance := player.global_position.distance_to(end_pos)
	var self_danger := false
	if not limited:
		self_danger = distance < Grenade.RADIUS and space.intersect_ray(
			PhysicsRayQueryParameters3D.create(end_pos + end_normal * 0.15, player.chest_position(), 1)).is_empty()
	var base_col := UiTheme.RED if self_danger else (UiTheme.AMBER if lob else UiTheme.EMERALD)

	# Project the preview polyline; stop at the first point behind the camera.
	var screen := PackedVector2Array()
	for p in points:
		if camera.is_position_behind(p):
			if not screen.is_empty():
				break
			continue
		screen.append(camera.unproject_position(p))
	if screen.size() >= 2:
		for i in range(screen.size() - 1):
			var a := screen[i]
			var b := screen[i + 1]
			if a.distance_to(b) > size.x * 0.75:
				continue
			var frac := float(i) / float(maxi(screen.size() - 1, 1))
			var alpha := lerpf(0.92, 0.5, frac)
			var width := lerpf(3.0, 1.8, frac)
			draw_line(a, b, Color(0.0, 0.0, 0.0, alpha * 0.6), width + 2.4, true)
			draw_line(a, b, Color(base_col, alpha), width, true)

	# Bounce markers inside the preview window.
	for bounce in bounces:
		if not camera.is_position_behind(bounce):
			var bs := camera.unproject_position(bounce)
			draw_arc(bs, 6.0, 0.0, TAU, 16, Color(0.0, 0.0, 0.0, 0.6), 3.0, true)
			draw_arc(bs, 6.0, 0.0, TAU, 16, Color(1, 1, 1, 0.85), 1.6, true)

	var anchor := size * 0.5 + Vector2(0, 56)
	var badge := ""
	if limited:
		# The arc was cut at the preview limit: keep the landing point hidden.
		var cut := points[points.size() - 1]
		if not camera.is_position_behind(cut):
			var cut_spot := camera.unproject_position(cut)
			draw_circle(cut_spot, 4.5, Color(base_col, 0.95))
			if Rect2(Vector2(40, 40), size - Vector2(80, 80)).has_point(cut_spot):
				anchor = cut_spot + Vector2(0, -24)
		badge = "> %.0f m  ·  PREVIEW LIMIT" % Settings.grenade_preview_distance
	else:
		var tangent_a := end_normal.cross(Vector3.RIGHT if absf(end_normal.y) > 0.9 else Vector3.UP).normalized()
		var tangent_b := end_normal.cross(tangent_a).normalized()
		var ring := PackedVector2Array()
		var segments := 24
		for i in range(segments + 1):
			var ang := TAU * float(i) / float(segments)
			var wp := end_pos + end_normal * 0.04 + (tangent_a * cos(ang) + tangent_b * sin(ang)) * Grenade.RADIUS
			if not camera.is_position_behind(wp):
				ring.append(camera.unproject_position(wp))
		if ring.size() >= 3:
			for i in range(ring.size() - 1):
				if ring[i].distance_to(ring[i + 1]) < size.x * 0.6:
					draw_line(ring[i], ring[i + 1], Color(base_col, 0.42), 2.0, true)
		if not camera.is_position_behind(end_pos):
			var spot := camera.unproject_position(end_pos)
			draw_arc(spot, 12.0, 0.0, TAU, 24, Color(0.0, 0.0, 0.0, 0.7), 5.0, true)
			draw_arc(spot, 12.0, 0.0, TAU, 24, base_col, 2.6, true)
			draw_circle(spot, 3.6, Color(1, 1, 1, 0.95))
			if Rect2(Vector2(40, 40), size - Vector2(80, 80)).has_point(spot):
				anchor = spot + Vector2(0, -24)
		var tag := "DANGER" if self_danger else ("LOB" if lob else ("LAND" if landed else "AIR"))
		badge = "%.1f m  ·  %s" % [distance, tag]

	var font := get_theme_default_font()
	var font_size := 15
	var text_w := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var centre_x := clampf(anchor.x, text_w * 0.5 + 14.0, size.x - text_w * 0.5 - 14.0)
	var pill := Rect2(centre_x - text_w * 0.5 - 9.0, anchor.y - 19.0, text_w + 18.0, 25.0)
	draw_rect(pill, Color(0.03, 0.04, 0.06, 0.82))
	draw_rect(pill, Color(base_col, 0.85), false, 1.5)
	draw_string(font, Vector2(pill.position.x + 9.0, pill.position.y + 18.0), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, base_col)
