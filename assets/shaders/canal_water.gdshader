shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;

// Natural deep slate-teal canal water with subtle Fresnel reflection and ripples.

uniform vec4 deep_color : source_color = vec4(0.055, 0.227, 0.290, 1.0);    // #0e3a4a
uniform vec4 shallow_color : source_color = vec4(0.086, 0.306, 0.388, 1.0); // #164e63
uniform vec4 foam_color : source_color = vec4(0.66, 0.76, 0.79, 1.0);
uniform float speed = 0.55;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz * 0.28;
	float t = TIME * speed;

	float w1 = sin(p.x * 3.6 + t * 1.3);
	float w2 = sin(p.y * 2.9 - t * 1.1);
	float w3 = sin((p.x + p.y * 1.3) * 2.4 + t * 1.7);
	float wave = clamp((w1 * 0.4 + w2 * 0.35 + w3 * 0.25) * 0.5 + 0.5, 0.0, 1.0);

	// Subtle shoreline foam near embankments (-57.9 and -70.1).
	float dist_south = abs(world_pos.z + 57.9);
	float dist_north = abs(world_pos.z + 70.1);
	float edge_dist = min(dist_south, dist_north);
	float foam_band = 1.0 - smoothstep(0.05, 0.55 + 0.12 * sin(world_pos.x * 0.55 + t), edge_dist);

	vec3 n = normalize(vec3(cos(p.x * 3.6 + t * 1.3) * 0.08, 1.0, cos(p.y * 2.9 - t * 1.1) * 0.08));
	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;

	float fresnel = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 3.0);
	vec3 color = mix(deep_color.rgb, shallow_color.rgb, wave);
	color = mix(color, vec3(0.45, 0.58, 0.66), fresnel * 0.32);
	color = mix(color, foam_color.rgb, foam_band * 0.35);

	ALBEDO = color;
	ROUGHNESS = 0.18;
	SPECULAR = 0.65;
	ALPHA = 0.88;
}
