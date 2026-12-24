class_name Target
extends Area3D

signal target_reached


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	for i in 8:
		var angle := TAU * i / 8.0
		Clay.ball($OuterRing, Vector3(cos(angle), 0, sin(angle)) * 2.32, Vector3.ONE * 0.19, Clay.HONEY)


func _on_body_entered(body: Node) -> void:
	if body is Ship:
		target_reached.emit()
