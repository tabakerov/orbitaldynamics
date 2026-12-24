shader_type spatial;

uniform vec4 pigment : source_color;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

float fleck(vec3 v) {
	v = fract(v * 0.1031);
	v += dot(v, v.yxz + 33.33);
	return fract((v.x + v.y) * v.z);
}

void fragment() {
	// Fine grain anchored to the model. Fade it before the surface becomes
	// smaller than the grain to avoid a shimmer on distant models.
	vec3 p = local * 58.0;
	float detail = 1.0 - smoothstep(0.7, 2.4, length(fwidth(p)));
	float grain = (fleck(floor(p)) - 0.5) * detail;
	ALBEDO = pigment.rgb * (1.0 + grain * 0.078);
	ROUGHNESS = 0.55 + grain * 0.10;
	SPECULAR = 0.37;
}
