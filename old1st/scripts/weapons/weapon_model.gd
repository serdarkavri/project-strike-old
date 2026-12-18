class_name WeaponModel
extends Node3D
## A held gun. Origin = centre of the pistol grip, barrel along -Z.

var data: WeaponData
## Local points used by the arm IK, the view model and effects.
var support_point: Vector3
var magazine_point: Vector3
var muzzle_point: Vector3
var ejector_point: Vector3
var sight_point: Vector3

var _magazine: Node3D
var _bolt: Node3D
var _flash: Node3D
var _light: OmniLight3D
var _flash_left := 0.0

static var _flash_material: StandardMaterial3D


static func build(weapon: WeaponData) -> WeaponModel:
	var gun := WeaponModel.new()
	gun._setup(weapon)
	return gun


func _setup(weapon: WeaponData) -> void:
	data = weapon
	name = "Gun"
	var model := weapon.model.instantiate() as Node3D
	model.position = Vector3(0, -weapon.grip.y, weapon.grip.x)
	add_child(model)
	_magazine = model.get_node_or_null("Mag")
	_bolt = model.get_node_or_null("Bolt")
	support_point = _point(weapon.support)
	magazine_point = _point(weapon.magazine_point)
	muzzle_point = _point(weapon.muzzle)
	ejector_point = _point(weapon.ejector) + Vector3(0.025, 0, 0)
	sight_point = _point(Vector2(0, weapon.sight_height)) + Vector3(weapon.sight_side, 0, 0)
	_build_flash()


func _point(along: Vector2) -> Vector3:
	return Vector3(0, along.y - data.grip.y, data.grip.x - along.x)


## `motion` is how far the magazine has moved from its seat, as a transform in
## the space of the gun the animation was recorded on.
func set_magazine(motion: Transform3D) -> void:
	if _magazine == null:
		return
	var seat := magazine_point - ArmIK.MAGAZINE_POINT + Vector3(0, data.grip.y, -data.grip.x)
	_magazine.transform = Transform3D(Basis.IDENTITY, seat) * motion * Transform3D(Basis.IDENTITY, -seat)


## Revolvers: swings the cylinder out to the left.
func open_cylinder(amount: float) -> void:
	if _magazine == null:
		return
	var hinge := Vector3(-0.004, data.magazine_point.y - 0.022, 0)
	_magazine.transform = Transform3D(Basis.IDENTITY, hinge) * Transform3D(Basis(Vector3.BACK, amount * 1.5)) \
			* Transform3D(Basis.IDENTITY, -hinge)


## 0 = closed, 1 = fully back.
func set_bolt(amount: float) -> void:
	if _bolt != null:
		_bolt.position.z = amount * data.bolt_travel


func fire_flash(with_light: bool) -> void:
	_flash.rotation.z = randf() * TAU
	_flash.scale = Vector3.ONE * randf_range(0.8, 1.25)
	_flash.visible = true
	_light.visible = with_light
	_flash_left = 0.045


func _process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_flash.visible = false
			_light.visible = false


## First-person copies never cast shadows and are squeezed towards the camera
## in depth so they do not poke through walls.
func make_first_person() -> void:
	prepare_first_person(self)


static func prepare_first_person(root: Node) -> void:
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(surface) as BaseMaterial3D
			if source == null:
				continue
			var material := source.duplicate() as BaseMaterial3D
			material.use_z_clip_scale = true
			material.z_clip_scale = 0.35
			# Full metal mirrors the blue sky too strongly this close.
			material.metallic = 0.45
			mesh.set_surface_override_material(surface, material)


func _build_flash() -> void:
	if _flash_material == null:
		_flash_material = StandardMaterial3D.new()
		_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flash_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_flash_material.albedo_texture = Effects.flash_texture()
		_flash_material.albedo_color = Color(1.0, 0.82, 0.5)
	var size := 0.2 if data.is_pistol() else 0.3
	_flash = Node3D.new()
	_flash.position = muzzle_point + Vector3(0, 0, -0.03)
	add_child(_flash)
	# One star facing the shooter and two blades along the barrel.
	for index in 3:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * size if index == 0 else Vector2(size * 1.7, size * 0.6)
		quad.material = _flash_material
		var view := MeshInstance3D.new()
		view.mesh = quad
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if index > 0:
			view.rotation = Vector3(0, PI * 0.5, 0)
			view.position.z = -size * 0.6
			view.basis = Basis(Vector3.BACK, PI * 0.5 * index) * view.basis
		_flash.add_child(view)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.7, 0.35)
	_light.light_energy = 3.0
	_light.omni_range = 7.0
	_light.position = muzzle_point + Vector3(0, 0.05, -0.15)
	add_child(_light)
	_flash.visible = false
	_light.visible = false
