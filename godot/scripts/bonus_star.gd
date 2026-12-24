class_name BonusStar
extends FloatingObject

## Score bonus pickup shaped like a soft gold star.

## The star lies in XZ. Turn its +Y face toward the camera's +Z axis.
const FACE_CAMERA := Basis(Vector3.RIGHT, PI * 0.5)

## Spin in the image plane, degrees per second.
@export var spin_speed: float = 60.0

var _spin_angle: float
@onready var _visual: MeshInstance3D = $MeshInstance3D


func _ready() -> void:
	super()
	if not _visual.mesh:
		_visual.mesh = build_star_mesh()
	_spin_angle = randf() * TAU
	_update_orientation()


func _process(delta: float) -> void:
	_spin_angle = fposmod(_spin_angle + deg_to_rad(spin_speed) * delta, TAU)
	_update_orientation()


func _update_orientation() -> void:
	var spin := Basis(Vector3.UP, _spin_angle)
	var camera := get_viewport().get_camera_3d()
	if camera:
		_visual.global_basis = camera.get_camera_transform().basis * FACE_CAMERA * spin
	else:
		_visual.basis = spin


func _on_ship_contact(_ship: Ship) -> void:
	collected.emit(self)
	queue_free()


# Static and public: the HUD collectible legend renders the same star for
# its icon (the scene file itself carries no mesh).
static func build_star_mesh() -> ArrayMesh:
	return Clay.star()
