shader_type spatial;
render_mode unshaded;

#include "res://resources/shaders/wall_paint.gdshaderinc"

uniform vec2 patch_size = vec2(336.0);
uniform bool wall_shadow = false;

varying float depth_fade;

void vertex() {
	// Wrap one patch in the flight plane, then bend it up around the viewer
	// by inverse stereographic projection. At the nearest wrap edge the
	// centre is already 19 degrees above the horizon, outside both cameras.
	vec3 center = MODEL_MATRIX[3].xyz;
	// A fixed reference height keeps the same parallax when switching views.
	float radius = max(44.0 - center.y, 1.0);
	float focal = min(patch_size.x, patch_size.y) / 5.6;
	vec2 scroll = CAMERA_POSITION_WORLD.xz * (focal / radius);
	vec2 offset = mod(center.xz - scroll + patch_size * 0.5, patch_size) - patch_size * 0.5;
	vec2 p = offset / (2.0 * focal);
	float k = 2.0 / (1.0 + dot(p, p));
	vec3 up = vec3(-p.x * k, k - 1.0, -p.y * k);

	// Rotate each solid object as a unit so its face lies tangent to the wall.
	vec3 x = vec3(1.0, 0.0, 0.0) + p.x * (up + vec3(0.0, 1.0, 0.0));
	vec3 z = vec3(0.0, 0.0, 1.0) + p.y * (up + vec3(0.0, 1.0, 0.0));
	mat3 view = mat3(VIEW_MATRIX);
	mat3 basis = view * mat3(x, up, z) * mat3(MODEL_MATRIX);
	vec3 origin = view * (-up * radius);
	// Pull the dome back with the cameras to keep the stars small. One
	// radius gives a stereographic view from above. Half a radius keeps
	// the wrap seam above the chase camera's upper edge.
	origin.z -= clamp(CAMERA_POSITION_WORLD.y, 0.5 * radius, radius);
	float size = mix(0.12, 1.0, k * 0.5);
	depth_fade = smoothstep(52.0, 92.0, radius) + 0.32 * (1.0 - size);
	if (wall_shadow) {
		// A second, offset silhouette in the opaque pass also goes through
		// the black hole lens, together with the object casting it.
		origin += vec3(0.18, -0.24, 0.0) * length(basis[0]) * size;
		float wall_scale = 100.0 / radius;
		origin *= wall_scale;
		size *= 1.13 * wall_scale;
	}
	MODELVIEW_MATRIX = mat4(vec4(basis[0] * size, 0.0), vec4(basis[1] * size, 0.0),
			vec4(basis[2] * size, 0.0), vec4(origin, 1.0));
	MODELVIEW_NORMAL_MATRIX = basis;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	// Keep the relief matte and close to the local wall colour. Bright
	// highlights and warm gold belong to the collectible stars.
	vec3 paint = wall_paint(mat3(INV_VIEW_MATRIX) * -VIEW);
	float strength = mix(0.50, 0.20, clamp(depth_fade, 0.0, 1.0));
	if (wall_shadow) {
		float contact = smoothstep(0.05, 0.95, dot(n, VIEW));
		ALBEDO = paint * (1.0 - 0.7 * strength * contact);
	} else {
		vec3 key = normalize(vec3(-0.58, 0.74, 0.40));
		float diffuse = smoothstep(-0.45, 0.99, dot(n, key));
		vec3 matte = COLOR.rgb * mix(0.21, 1.0, diffuse);
		ALBEDO = mix(paint, matte, strength);
	}
	if (OUTPUT_IS_SRGB) {
		ALBEDO = pow(ALBEDO, vec3(1.0 / 2.2));
	}
}
