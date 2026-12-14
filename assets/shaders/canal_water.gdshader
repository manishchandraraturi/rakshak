shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

// Rich deep turquoise/teal canal water with subtle ripples and crisp edge foam.

uniform vec4 deep_color : source_color = vec4(0.043, 0.373, 0.471, 1.0);    // #0b5f78
uniform vec4 shallow_color : source_color = vec4(0.055, 0.455, 0.565, 1.0); // #0e7490
uniform vec4 foam_color : source_color = vec4(0.76, 0.93, 0.96, 1.0);
uniform float speed = 0.65;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz * 0.24;
	float t = TIME * speed;

	float wave = sin(p.x * 3.8 + t * 1.4) * 0.5 + 0.5;
	wave += sin(p.y * 3.1 - t * 1.1) * 0.35;
	wave += sin((p.x + p.y * 1.4) * 2.1 + t * 1.9) * 0.25;
	wave = clamp(wave / 1.1, 0.0, 1.0);

	// Crisp foam along north (-70.1) and south (-57.9) canal embankments.
	float dist_south = abs(world_pos.z + 57.9);
	float dist_north = abs(world_pos.z + 70.1);
	float edge_dist = min(dist_south, dist_north);
	float foam_band = 1.0 - smoothstep(0.05, 0.65 + 0.15 * sin(world_pos.x * 0.6 + t), edge_dist);

	float glint = pow(max(sin(p.x * 10.0 + t * 2.4) * sin(p.y * 8.0 - t * 2.0), 0.0), 18.0);

	vec3 color = mix(deep_color.rgb, shallow_color.rgb, wave);
	color = mix(color, foam_color.rgb, clamp(foam_band * 0.55 + glint * 0.35, 0.0, 0.8));

	ALBEDO = color;
	ALPHA = 0.88;
}
