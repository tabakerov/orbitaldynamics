class_name CargoModule
extends ShipModule


func get_mass() -> float:
	var cp := profile as CargoProfile
	return cp.mass if cp else 0.0


func _ready() -> void:
	var center := Vector3(0, 0.1, 0)
	Clay.block(self, center, Vector3(1.1, 1, 1.1), 0.18, Clay.HONEY)
	for side: int in [-1, 1]:
		Clay.block(self, center + Vector3(0, 0, 0.29 * side), Vector3(1.17, 1.07, 0.13), 0.06, Clay.TOMATO)
	Clay.block(self, center, Vector3(0.15, 1.09, 1.17), 0.06, Clay.TOMATO)
	Clay.block(self, Vector3(0.30, 0.62, 0), Vector3(0.27, 0.05, 0.28), 0.06, Clay.IVORY)
