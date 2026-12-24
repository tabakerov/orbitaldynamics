shader_type spatial;
render_mode unshaded;

varying vec2 plane;

void vertex() {
	plane = VERTEX.xz - vec2(0.0, 3.45);
}

void fragment() {
	float r = length(plane);
	float gas = 0.5 + 0.5 * sin(plane.x * 0.83 + sin(plane.y + 0.25 * plane.x));
	vec3 sky = mix(vec3(0.022, 0.026, 0.092), vec3(0.068, 0.055, 0.157), gas);
	float halo = exp(-1.65 * abs(r - 1.19));
	float band = abs(plane.y + 0.21 * plane.x);
	sky += vec3(0.67, 0.175, 0.045) * (halo + 0.42 * exp(-band * 2.4 - r * 0.34));
	ALBEDO = OUTPUT_IS_SRGB ? pow(sky, vec3(1.0 / 2.2)) : sky;
}
