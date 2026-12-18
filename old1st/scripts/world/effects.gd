class_name Effects
extends Node3D
## Pooled combat visuals. One instance per match (scenes/match.tscn).

enum Surface { CONCRETE, METAL, WOOD }

const MAX_HOLES := 70
const BURSTS := 14
const CASINGS := 20
const TRACER_SPEED := 260.0

static var _flash: ImageTexture
static var _soft: ImageTexture
static var _hole: ImageTexture

var _pools: Dictionary[StringName, Array] = {}
var _next: Dictionary[StringName, int] = {}
var _holes: Array[MeshInstance3D] = []
var _next_hole := 0
var _casings: Array[MeshInstance3D] = []
var _casing_speed: Array[Vector3] = []
var _casing_floor: Array[float] = []
var _casing_age: Array[float] = []
var _next_casing := 0


func _ready() -> void:
	_make_pool(&"dust", _particles(10, 0.55, Color(0.72, 0.69, 0.64, 0.5), 0.2, 1.6, -0.6, false, soft_texture()))
	_make_pool(&"chips", _particles(9, 0.5, Color(0.5, 0.48, 0.44), 0.03, 4.0, -11.0, false, null))
	_make_pool(&"sparks", _particles(12, 0.28, Color(1.0, 0.75, 0.35), 0.022, 6.5, -9.0, true, null))
	_make_pool(&"splinters", _particles(9, 0.5, Color(0.5, 0.33, 0.18), 0.035, 3.6, -10.0, false, null))
	_make_pool(&"blood", _particles(14, 0.42, Color(0.45, 0.02, 0.02, 0.9), 0.07, 2.9, -8.0, false, soft_texture()))
	_make_pool(&"mist", _particles(5, 0.35, Color(0.5, 0.03, 0.03, 0.45), 0.24, 0.9, -1.0, false, soft_texture()))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.11, 0.11)
	var material := StandardMaterial3D.new()
	material.albedo_texture = _hole_texture()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 1.0
	quad.material = material
	for i in MAX_HOLES:
		_holes.append(_hidden_mesh(quad))
	var shell := CylinderMesh.new()
	shell.top_radius = 0.0027
	shell.bottom_radius = 0.0033
	shell.height = 0.018
	shell.radial_segments = 6
	shell.rings = 1
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.85, 0.62, 0.25)
	brass.metallic = 0.8
	brass.roughness = 0.35
	shell.material = brass
	for i in CASINGS:
		_casings.append(_hidden_mesh(shell))
		_casing_speed.append(Vector3.ZERO)
		_casing_floor.append(0.0)
		_casing_age.append(99.0)


func _process(delta: float) -> void:
	for i in CASINGS:
		if _casing_age[i] > 2.5:
			_casings[i].visible = false
			continue
		_casing_age[i] += delta
		_casing_speed[i].y -= 9.8 * delta
		var casing := _casings[i]
		casing.position += _casing_speed[i] * delta
		casing.rotate_object_local(Vector3.RIGHT, _casing_speed[i].length() * 6.0 * delta)
		if casing.position.y < _casing_floor[i] and _casing_speed[i].y < 0.0:
			casing.position.y = _casing_floor[i]
			_casing_speed[i] = Vector3(_casing_speed[i].x * 0.4, _casing_speed[i].y * -0.35, _casing_speed[i].z * 0.4)


func impact(at: Vector3, normal: Vector3, surface: Surface) -> void:
	var sound := &"hit_concrete"
	match surface:
		Surface.METAL:
			_emit(&"sparks", at, normal)
			sound = &"hit_metal"
		Surface.WOOD:
			_emit(&"splinters", at, normal)
			_emit(&"dust", at, normal)
			sound = &"hit_wood"
		_:
			_emit(&"chips", at, normal)
			_emit(&"dust", at, normal)
	Sfx.play_at(sound, at, 1.0, -11.0)
	var hole := _holes[_next_hole]
	_next_hole = (_next_hole + 1) % MAX_HOLES
	hole.visible = true
	hole.global_position = at + normal * 0.008
	_face(hole, normal)
	hole.rotate_object_local(Vector3.BACK, randf() * TAU)
	hole.scale = Vector3.ONE * randf_range(0.75, 1.2)


func blood(at: Vector3, direction: Vector3) -> void:
	_emit(&"blood", at, direction)
	_emit(&"mist", at, direction)
	Sfx.play_at(&"hit_flesh", at, 1.0, -4.0)


func tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 4.0:
		return
	var streak := minf(length * 0.4, 5.0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.014, 0.014, streak)
	mesh.material = _tracer_material()
	var view := _hidden_mesh(mesh)
	view.visible = true
	var direction := (to - from) / length
	view.global_position = from + direction * streak * 0.5
	view.look_at(view.global_position + direction, Vector3.RIGHT if absf(direction.y) > 0.99 else Vector3.UP)
	var tween := view.create_tween()
	tween.tween_property(view, "global_position", to - direction * streak * 0.5, length / TRACER_SPEED)
	tween.tween_callback(view.queue_free)


func eject_casing(at: Vector3, side: Vector3, carried: Vector3) -> void:
	var index := _next_casing
	_next_casing = (_next_casing + 1) % CASINGS
	_casings[index].visible = true
	_casings[index].global_position = at
	_casings[index].rotation = Vector3(randf() * TAU, randf() * TAU, 0)
	_casing_speed[index] = side * randf_range(1.6, 2.5) + Vector3.UP * randf_range(1.2, 2.0) + carried
	_casing_age[index] = 0.0
	var query := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 8.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	_casing_floor[index] = (hit.position.y if hit else at.y - 8.0) + 0.006


func explosion(at: Vector3, radius: float) -> void:
	var fire := _particles(26, 0.55, Color(1.0, 0.55, 0.18, 0.95), 1.5, 8.0, 1.0, true, soft_texture())
	var smoke := _particles(22, 2.2, Color(0.2, 0.19, 0.18, 0.75), 2.2, 4.0, 1.4, false, soft_texture())
	var debris := _particles(26, 1.1, Color(0.2, 0.18, 0.16), 0.07, 13.0, -16.0, false, null)
	for burst: CPUParticles3D in [fire, smoke, debris]:
		burst.spread = 85.0
		add_child(burst)
		burst.global_position = at
		burst.emitting = true
		burst.finished.connect(burst.queue_free)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.65, 0.3)
	light.light_energy = 9.0
	light.omni_range = radius * 2.2
	add_child(light)
	light.global_position = at + Vector3.UP * 0.6
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.35)
	tween.tween_callback(light.queue_free)


func _emit(kind: StringName, at: Vector3, direction: Vector3) -> void:
	var pool: Array = _pools[kind]
	var burst: CPUParticles3D = pool[_next[kind]]
	_next[kind] = (_next[kind] + 1) % pool.size()
	burst.global_position = at
	_face(burst, direction)
	burst.restart()
	burst.emitting = true


func _make_pool(kind: StringName, template: CPUParticles3D) -> void:
	var pool := [template]
	add_child(template)
	for i in BURSTS - 1:
		var copy := template.duplicate() as CPUParticles3D
		add_child(copy)
		pool.append(copy)
	_pools[kind] = pool
	_next[kind] = 0


## Particles leave along the node's +Z axis; gravity is in world space.
func _particles(amount: int, life: float, color: Color, size: float, speed: float, gravity: float,
		glow: bool, texture: Texture2D) -> CPUParticles3D:
	var burst := CPUParticles3D.new()
	burst.emitting = false
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.amount = amount
	burst.lifetime = life
	burst.local_coords = false
	burst.direction = Vector3.BACK
	burst.spread = 42.0
	burst.initial_velocity_min = speed * 0.35
	burst.initial_velocity_max = speed
	burst.gravity = Vector3(0, gravity, 0)
	burst.damping_min = speed * 0.4
	burst.damping_max = speed * 0.8
	burst.scale_amount_min = 0.5
	burst.scale_amount_max = 1.3
	burst.angle_max = 360.0
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fade := Gradient.new()
	fade.set_color(0, color)
	fade.set_color(1, Color(color, 0.0))
	burst.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if glow:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad.material = material
	burst.mesh = quad
	return burst


func _hidden_mesh(mesh: Mesh) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visible = false
	add_child(view)
	return view


## Points the node's +Z axis along `direction`.
func _face(node: Node3D, direction: Vector3) -> void:
	var up := Vector3.RIGHT if absf(direction.y) > 0.99 else Vector3.UP
	node.global_basis = Basis.looking_at(-direction, up)


static var _tracer: StandardMaterial3D


static func _tracer_material() -> StandardMaterial3D:
	if _tracer == null:
		_tracer = StandardMaterial3D.new()
		_tracer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_tracer.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_tracer.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_tracer.albedo_color = Color(1.0, 0.8, 0.45, 0.75)
	return _tracer


static func flash_texture() -> ImageTexture:
	if _flash == null:
		_flash = _paint(96, func(x: float, y: float) -> float:
			var radius := Vector2(x, y).length()
			var angle := atan2(y, x)
			var spikes := 0.35 + 0.65 * pow(absf(cos(angle * 2.5 + sin(angle * 3.0) * 0.4)), 3.0)
			return clampf((1.0 - radius / spikes) * 1.7, 0.0, 1.0) + clampf(1.0 - radius * 3.2, 0.0, 1.0))
	return _flash


static func soft_texture() -> ImageTexture:
	if _soft == null:
		_soft = _paint(48, func(x: float, y: float) -> float:
			return pow(clampf(1.0 - Vector2(x, y).length(), 0.0, 1.0), 1.6))
	return _soft


static func _hole_texture() -> ImageTexture:
	if _hole == null:
		var image := Image.create(48, 48, false, Image.FORMAT_RGBA8)
		for py in 48:
			for px in 48:
				var radius := Vector2(px - 23.5, py - 23.5).length() / 24.0
				var core := clampf((0.34 - radius) * 12.0, 0.0, 1.0)
				var ring := clampf((0.8 - radius) * 1.6, 0.0, 0.6)
				var shade := lerpf(0.42, 0.02, core)
				image.set_pixel(px, py, Color(shade, shade * 0.96, shade * 0.9, maxf(core, ring)))
		_hole = ImageTexture.create_from_image(image)
	return _hole


static func _paint(size: int, alpha: Callable) -> ImageTexture:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := (size - 1) * 0.5
	for y in size:
		for x in size:
			image.set_pixel(x, y, Color(1, 1, 1, clampf(alpha.call((x - half) / half, (y - half) / half), 0.0, 1.0)))
	return ImageTexture.create_from_image(image)
