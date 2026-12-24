// Mottled midnight-blue paint behind the raised ornaments.
float fleck(vec3 v) {
	v = fract(v * 0.1031);
	v += dot(v, v.yxz + 33.33);
	return fract((v.x + v.y) * v.z);
}

vec3 wall_paint(vec3 d) {
	float wash = 0.5 + 0.24 * sin(4.0*d.x + 2.0*d.z) + 0.26 * cos(5.5*d.z - d.x);
	float light = 0.5 + 0.5 * sin(d.x * 2.3 - d.z * 3.2 + d.y * 1.7);
	vec3 paint = mix(vec3(0.009, 0.016, 0.058), vec3(0.024, 0.053, 0.145), wash);
	paint += vec3(0.008, 0.004, 0.018) * light;
	return paint * (1.0 + 0.085 * (fleck(floor(d * 280.0)) - 0.5));
}
