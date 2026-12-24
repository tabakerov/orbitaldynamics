shader_type sky;

// Cells of the star grid per unit of view direction. Lower is bigger stars.
const float STAR_GRID = 150.0;
// Share of cells left empty. Raise towards 1.0 for a sparser sky.
const float STAR_RARITY = 0.99;

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}
void sky() {
	vec3 direction = normalize(EYEDIR);
	float haze = pow(max(0.0, 1.0 - abs(direction.y + sin(direction.x * 4.0) * 0.12)), 9.0);
	vec3 color = mix(vec3(0.0007, 0.0013, 0.0027), vec3(0.002, 0.006, 0.011), haze * 0.65);
	// Stars live one per cell of a grid laid over the sky. The grid is coarse
	// on purpose: a cell is about 4.5 pixels across at the centre of a 1080p
	// frame, so a star is a soft dot 2.5-4 pixels wide. Anything smaller than
	// a pixel lands between samples as the camera turns with the ship and
	// blinks on and off - thousands of them at once, which is what a finer
	// grid used to do.
	vec3 grid = direction * STAR_GRID;
	vec3 cell = floor(grid);
	float size = mix(0.28, 0.45, hash(cell + 9.0));
	float falloff = 1.0 - smoothstep(0.0, size, length(fract(grid) - 0.5));
	// Most stars are faint; a few stand out.
	float brightness = mix(0.04, 0.3, pow(hash(cell + 17.0), 4.0));
	float star = falloff * falloff * brightness * step(STAR_RARITY, hash(cell));
	color += mix(vec3(0.47, 0.68, 0.8), vec3(0.9, 0.74, 0.5), hash(cell + 4.0)) * star;
	COLOR = color;
}
