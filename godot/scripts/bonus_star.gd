class_name BonusStar
extends FloatingObject

## Score bonus pickup shaped like a soft gold star.

## Lean of the spinning star off the game plane, radians.
const SPIN_TILT: float = 0.3

## Visual spin around Y, degrees per second.
@export var spin_speed: float = 60.0


func _ready() -> void:
	super()
	var mesh_instance := $MeshInstance3D as MeshInstance3D
	if mesh_instance and not mesh_instance.mesh:
		mesh_instance.mesh = build_star_mesh()
	if mesh_instance:
		# Leaning a little off the game plane, so the spin turns the rounded rim
		# through the light instead of keeping them all at one angle to it.
		mesh_instance.rotation.x = SPIN_TILT
		mesh_instance.rotate_y(randf() * TAU)


func _process(delta: float) -> void:
	var mesh_instance := $MeshInstance3D as MeshInstance3D
	if mesh_instance:
		mesh_instance.rotate_y(deg_to_rad(spin_speed) * delta)


func _on_ship_contact(_ship: Ship) -> void:
	collected.emit(self)
	queue_free()


# Static and public: the HUD collectible legend renders the same star for
# its icon (the scene file itself carries no mesh).
static func build_star_mesh() -> ArrayMesh:
	return Clay.star()
