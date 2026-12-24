shader_type canvas_item;
render_mode unshaded;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y);
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = length(p);
	float z = sqrt(max(0.0, 1.0 - r * r));
	vec3 normal = vec3(p, z);
	float light = max(dot(normal, normalize(vec3(-0.8, -0.35, 0.7))), 0.0);
	float grain = noise(p * 38.0) * 0.08 + noise(p * 9.0) * 0.15;
	float bands = sin(p.y * 22.0 + noise(p * 4.0) * 5.0 + TIME * 0.035) * 0.5 + 0.5;
	vec3 surface = mix(vec3(0.21, 0.29, 0.32), vec3(0.68, 0.46, 0.27), bands * 0.7 + grain);
	vec3 col = surface * (0.045 + light * 0.95);
	float rim = pow(1.0 - z, 4.0) * light;
	col += vec3(0.64, 0.81, 0.82) * rim * 0.45;
	float atmosphere = exp(-abs(r - 1.0) * 48.0) * 0.28;
	float disc = 1.0 - smoothstep(0.995, 1.005, r);
	COLOR = vec4(col + vec3(0.31, 0.53, 0.58) * atmosphere, max(disc, atmosphere));
}
