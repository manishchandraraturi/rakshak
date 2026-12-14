shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

// Storm flood water for Compatibility renderer: deep storm teal-blue with
// rolling ripple bands and subtle foam crests (no pale white blowout).

uniform vec4 deep_color : source_color = vec4(0.031, 0.231, 0.298, 1.0);    // #083b4c
uniform vec4 shallow_color : source_color = vec4(0.055, 0.410, 0.510, 1.0); // #0e6982
uniform vec4 foam_color : source_color = vec4(0.68, 0.86, 0.90, 1.0);
uniform float alpha_base = 0.72;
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

	float crest = smoothstep(0.62, 0.84, ripple);
	color = mix(color, foam_color.rgb, crest * 0.28);

	float sparkle = pow(max(sin(p.x * 6.0 + t * 2.0) * sin(p.y * 7.0 - t * 1.6), 0.0), 20.0);
	color += foam_color.rgb * sparkle * 0.18;

	ALBEDO = color;
	ALPHA = clamp(alpha_base + crest * 0.08, 0.62, 0.86);
}
