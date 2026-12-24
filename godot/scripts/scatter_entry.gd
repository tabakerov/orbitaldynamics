class_name ScatterEntry
extends Resource

## Mesh to scatter.
@export var mesh: Mesh

## A non-zero point count uses a shared, rounded star instead of a mesh.
@export_enum("Mesh:0", "Four:4", "Five:5") var star_points: int = 0

## Positive spacing places one instance per jittered cell instead of a fixed count.
@export var spacing: float = 0.0
@export var palette: PackedColorArray = []

## Optional material override.
@export var material_override: Material

## Number of instances to generate.
@export var count: int = 100

## Min scale multiplier.
@export var scale_min: float = 0.5

## Max scale multiplier.
@export var scale_max: float = 1.5

## Randomize rotation on all axes.
@export var random_rotation: bool = true

## If false, only randomize Y rotation (useful for upright objects).
@export var random_rotation_y_only: bool = false
