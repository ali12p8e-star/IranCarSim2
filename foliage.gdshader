shader_type spatial;
render_mode cull_disabled;
// Leaf clusters and grass tufts: alpha-cut cards, wind sway, per-instance tint.
// MultiMesh custom data = (tint rgb, wind phase in alpha).
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float wind : hint_range(0.0, 1.0) = 0.35;
uniform float sway_height = 9.0;
uniform float cutoff = 0.42;
uniform float is_grass = 0.0;
varying vec3 vtint;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ph = INSTANCE_CUSTOM.a * 6.2831;
	float t = TIME * 1.4 + ph + wp.x * 0.15 + wp.z * 0.11;
	float s = sin(t) * 0.6 + sin(t * 2.3 + 1.7) * 0.4;
	if (is_grass > 0.5) {
		float k = 1.0 - UV.y;
		k = k * k;
		VERTEX.x += s * wind * k * 0.35;
		VERTEX.z += cos(t * 0.9) * wind * k * 0.2;
	} else {
		float k = clamp(VERTEX.y / sway_height, 0.0, 1.0);
		k = k * k;
		VERTEX.x += s * wind * k * 0.9;
		VERTEX.z += sin(t * 0.8 + 1.0) * wind * k * 0.9;
	}
	vtint = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = cutoff;
	ALBEDO = t.rgb * tint * vtint;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = ALBEDO * 0.35;
	// double-sided cards keep their authored (rounded) normal on both faces
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
