shader_type canvas_item;

// Transparent lighting pass over a native Button. Deriving the dimensions
// from UV keeps the edge profile round on both half and full width keys.
void fragment() {
	vec2 extent = 1.0 / max(fwidth(UV), vec2(0.00001));
	vec2 p = (UV - 0.5) * extent;
	float radius = min(19.0, extent.y * 0.27);
	vec2 edge = abs(p) - extent * 0.5 + radius;
	float d = length(max(edge, 0.0)) + min(max(edge.x, edge.y), 0.0) - radius;
	float slope = dFdy(d) + 0.37 * dFdx(d);
	float bevel = smoothstep(-0.15 * extent.y, -0.5, d);
	float light = -slope * bevel * 0.38 + (0.53 - UV.y) * 0.11;
	vec3 tint = light > 0.0 ? vec3(1.0, 0.99, 0.91) : vec3(0.42, 0.20, 0.19);
	COLOR = vec4(tint, abs(light) * (1.0 - smoothstep(-2.0, 0.0, d)));
}
