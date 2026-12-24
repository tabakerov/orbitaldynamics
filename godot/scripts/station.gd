class_name Station
extends Area3D

@export var profile: StationProfile

signal ship_entered_range(ship: Ship)
signal ship_exited_range(ship: Ship)

## How fast the outer ring with its solar panels turns, degrees per second.
@export var rotor_speed: float = 6.0
## Seconds for the corner beacons to fade down and back up once.
@export var beacon_period: float = 2.4

const BEACON_ENERGY_MIN: float = 1.2
const BEACON_ENERGY_MAX: float = 4.5

var _beacon_material: StandardMaterial3D
var _beacon_phase: float = 0.0

@onready var _collision: CollisionShape3D = $CollisionShape3D
@onready var _rotor: Node3D = get_node_or_null("Rotor")


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	if profile and _collision and _collision.shape is SphereShape3D:
		# The scene's shape is shared between stations; size a copy so two
		# stations with different profiles keep their own dock radius.
		var dock_shape := _collision.shape.duplicate() as SphereShape3D
		dock_shape.radius = profile.dock_radius
		_collision.shape = dock_shape
	var beacon := get_node_or_null("BeaconNE") as MeshInstance3D
	if beacon:
		_beacon_material = beacon.material_override as StandardMaterial3D


## Purely for show: the ring turns and the beacons breathe, so the station
## reads as a working place to dock at rather than a marking on the floor.
func _process(delta: float) -> void:
	if _rotor:
		_rotor.rotate_y(deg_to_rad(rotor_speed) * delta)
	if _beacon_material and beacon_period > 0.0:
		_beacon_phase = fmod(_beacon_phase + delta / beacon_period, 1.0)
		var level := 0.5 - 0.5 * cos(_beacon_phase * TAU)
		_beacon_material.emission_energy_multiplier = lerpf(BEACON_ENERGY_MIN, BEACON_ENERGY_MAX, level)


func _on_body_entered(body: Node) -> void:
	if body is Ship:
		ship_entered_range.emit(body)


func _on_body_exited(body: Node) -> void:
	if body is Ship:
		ship_exited_range.emit(body)


func get_available_modules() -> Array[ModuleProfile]:
	if profile:
		return profile.available_modules
	return []


func get_display_name() -> String:
	if profile:
		return profile.display_name
	return "Service Station"
