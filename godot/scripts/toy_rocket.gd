extends Node3D



func _ready() -> void:
	# Round fuselage, coloured nose cone and a raised brass porthole.
	Clay.ball(self, Vector3.ZERO, Vector3(1.19, 0.94, 1.94), Clay.IVORY)
	Clay.ball(self, Vector3(0, 0, -1.29), Vector3(0.94, 0.76, 0.81), Clay.TOMATO)
	_band(-1.16, 0.938, 0.068, Clay.HONEY)
	_band(1.31, 0.86, 0.115, Clay.TOMATO)
	_band(1.50, 0.67, 0.11, Clay.INK)
	_band(1.67, 0.58, 0.10, Clay.HONEY)
	Clay.ball(self, Vector3(0, 0.84, -0.18), Vector3(0.75, 0.22, 0.75), Clay.INK)
	Clay.ring(self, Vector3(0, 1.01, -0.18), 0.59, 0.095, Clay.HONEY)
	Clay.ball(self, Vector3(0, 1.01, -0.18), Vector3(0.52, 0.28, 0.52), Clay.GLASS)
	Clay.ball(self, Vector3(-0.15, 1.26, -0.36), Vector3(0.17, 0.048, 0.085), Clay.IVORY).rotation.y = -0.55
	Clay.ball(self, Vector3(0.10, 1.26, -0.41), Vector3.ONE * 0.048, Color.WHITE)
	for side: int in [-1, 1]:
		var fin := Clay.ball(self, Vector3(1.16 * side, -0.07, 0.56), Vector3(0.53, 0.35, 1.06), Clay.TOMATO)
		fin.rotation.y = side * 0.48
		Clay.ball(self, Vector3(1.44 * side, 0.18, 0.74), Vector3(0.095, 0.085, 0.095), Clay.HONEY)


func _band(z: float, radius: float, thickness: float, color: Color) -> void:
	var band := Clay.ring(self, Vector3(0, 0, z), radius, thickness, color)
	band.rotation.x = PI * 0.5
	band.scale.z = 0.81
