shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;

// Realistic murky monsoon floodwater (#3b4f56) with subtle foam crests.

uniform vec4 deep_color : source_color = vec4(0.153, 0.212, 0.235, 1.0);    // #27363c
uniform vec4 shallow_color : source_color = vec4(0.231, 0.310, 0.337, 1.0); // #3b4f56
uniform vec4 foam_color : source_color = vec4(0.62, 0.69, 0.71, 1.0);
uniform float alpha_base = 0.74;
uniform float flow_speed = 0.55;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz * 0.34;
	float t = TIME * flow_speed;

	float rise = sin(p.x * 1.6 + t * 1.2 + sin(p.y * 0.9) * 1.4);
	float fall = sin(p.y * 1.9 - t * 1.5 + sin(p.x * 1.1) * 1.2);
	float ripple = (rise + fall) * 0.25 + 0.5;

	vec3 color = mix(deep_color.rgb, shallow_color.rgb, ripple);
	float crest = smoothstep(0.66, 0.88, ripple);
	color = mix(color, foam_color.rgb, crest * 0.25);

	ALBEDO = color;
	ROUGHNESS = 0.25;
	SPECULAR = 0.5;
	ALPHA = clamp(alpha_base + crest * 0.08, 0.62, 0.86);
}
