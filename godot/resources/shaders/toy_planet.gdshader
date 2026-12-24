shader_type spatial;

// Impressed edges where the coloured layers of modelling clay meet.
uniform vec4 ocean : source_color = vec4(0.19, 0.60, 0.76, 1.0);
uniform vec4 land : source_color = vec4(0.55, 0.78, 0.46, 1.0);
uniform vec4 sand : source_color = vec4(1.0, 0.82, 0.54, 1.0);
uniform bool striped = false;
uniform float phase = 0.0;
uniform float frequency = 1.0;
uniform float sea_level = 0.5;
varying vec3 local;

float terrain(vec3 p) {
	p *= frequency;
	p += 0.21 * sin(p.zxy * 6.0 + phase);
	return 0.5 + 0.24 * sin(p.x * 5.5 + p.z * 3.1)
		+ 0.17 * cos(p.y * 8.6 - phase) + 0.12 * cos(10.0 * p.z + p.x);
}

void vertex() {
	local = normalize(VERTEX);
	if (!striped) {
		VERTEX *= 0.977 + 0.023 * smoothstep(sea_level - 0.035, sea_level + 0.11, terrain(local));
	}
}

void fragment() {
	vec3 p = normalize(local);
	float h = terrain(p);
	if (striped) {
		float wave = dot(p, normalize(vec3(0.32, 0.22, 1.0))) * 12.0;
		h = 0.48 + 0.47 * cos(wave + 0.35 * sin(phase + 4.0 * p.x) + 0.14 * sin(11.0 * p.y));
	}
	float edge = max(0.026, fwidth(h));
	float coast = smoothstep(sea_level - edge, sea_level + edge, h);
	float interior = smoothstep(sea_level + 0.11 - edge, sea_level + 0.11 + edge, h);
	vec3 clay = mix(ocean.rgb, mix(sand.rgb, land.rgb, interior), coast);
	float bevel = smoothstep(sea_level - 0.085, sea_level + 0.085, h);
	vec2 slope = vec2(dFdx(bevel), dFdy(bevel));
	NORMAL = normalize(NORMAL + vec3(-slope.x, slope.y, 0.0) * 0.56);
	ALBEDO = clay * (0.90 + h * 0.10);
	ROUGHNESS = 0.56;
}
