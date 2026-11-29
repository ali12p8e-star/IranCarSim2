shader_type spatial;
// Realistic ground surfaces (grass, lawn, asphalt, paving, gravel) from world-space noise.
// Only horizontal faces get the detail; everything is sampled in world XZ so any box works.
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 col_a : source_color = vec3(0.16, 0.30, 0.07);
uniform vec3 col_b : source_color = vec3(0.30, 0.42, 0.12);
uniform vec3 col_c : source_color = vec3(0.48, 0.44, 0.24);
uniform float detail_scale = 0.35;
uniform float macro_scale = 0.018;
uniform float dry_amount = 0.35;
uniform float fine_amount = 0.5;
uniform float normal_strength = 0.8;
uniform float rough = 0.95;
uniform float tile_size = 0.0;
uniform float grout = 0.025;
uniform vec3 grout_col : source_color = vec3(0.30, 0.30, 0.30);
varying vec3 wp;
varying vec3 wn;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = wp.xz;
	float d = texture(detail_tex, uv * detail_scale).r;
	float d2 = texture(detail_tex, uv * detail_scale * 0.23 + vec2(0.37, 0.11)).r;
	float fine = texture(detail_tex, uv * detail_scale * 7.0).r;
	float m = texture(macro_tex, uv * macro_scale).r;
	float m2 = texture(macro_tex, uv * macro_scale * 3.7 + vec2(0.21, 0.63)).r;
	vec3 c = mix(col_a, col_b, smoothstep(0.30, 0.70, d * 0.6 + d2 * 0.4));
	c = mix(c, col_c, smoothstep(0.52, 0.78, m) * dry_amount);
	c *= 0.82 + 0.36 * m2;
	c *= 1.0 + (fine - 0.5) * fine_amount;
	float r = rough;
	if (tile_size > 0.0) {
		vec2 q = uv / tile_size;
		vec2 g = fract(q);
		vec2 e = min(g, 1.0 - g) * tile_size;
		float ln = 1.0 - step(grout, min(e.x, e.y));
		float th = hash(floor(q));
		c *= 0.9 + 0.2 * th;
		c = mix(c, grout_col, ln);
		r = mix(rough, 1.0, ln);
	}
	ALBEDO = c;
	ROUGHNESS = r;
	SPECULAR = 0.25;
	if (wn.y > 0.5) {
		vec3 nm = texture(normal_tex, uv * detail_scale * 1.7).rgb;
		vec3 nw = normalize(vec3((nm.x * 2.0 - 1.0) * normal_strength, 1.0, (nm.y * 2.0 - 1.0) * normal_strength));
		NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	}
}
