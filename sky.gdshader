shader_type sky;
// Realistic sky: gradient, sun/moon disc + glow, drifting clouds, stars at night.
uniform vec3 sun_dir = vec3(0.0, 0.7, 0.7);
uniform vec3 top_col : source_color = vec3(0.2, 0.4, 0.78);
uniform vec3 hor_col : source_color = vec3(0.7, 0.8, 0.92);
uniform vec3 gnd_col : source_color = vec3(0.4, 0.44, 0.42);
uniform vec3 sun_col : source_color = vec3(1.0, 0.95, 0.85);
uniform float sun_cos = 0.99985;
uniform float disc_energy = 6.0;
uniform float glow_amount = 1.0;
uniform float cloud_cover = 0.5;
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_shadow : source_color = vec3(0.55, 0.6, 0.7);
uniform float star_amount = 0.0;
uniform sampler2D cloud_tex : filter_linear, repeat_enable;

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 col = mix(hor_col, top_col, pow(clamp(h, 0.0, 1.0), 0.45));
	if (h < 0.0) {
		col = mix(hor_col, gnd_col, smoothstep(0.0, 0.3, -h));
	}
	float s = max(dot(d, sun_dir), 0.0);
	col += sun_col * (pow(s, 5.0) * 0.12 + pow(s, 40.0) * 0.25) * glow_amount;
	float disc = smoothstep(sun_cos, sun_cos + 0.0004, s);
	col += sun_col * disc * disc_energy * step(0.0, h + 0.01);
	if (!AT_CUBEMAP_PASS && h > 0.0) {
		float dens = 0.0;
		vec2 uv = d.xz / (h + 0.12) * 0.22 + vec2(TIME * 0.004, TIME * 0.0015);
		float c1 = textureLod(cloud_tex, uv, 0.0).r;
		float c2 = textureLod(cloud_tex, uv * 3.1 + vec2(0.37), 0.0).r;
		float n = c1 * 0.7 + c2 * 0.3;
		dens = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.22, n);
		dens *= smoothstep(0.0, 0.12, h);
		if (star_amount > 0.01) {
			vec3 sp = floor(d * 260.0);
			float sh = fract(sin(dot(sp, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
			float st = step(0.9975, sh) * (0.6 + 0.4 * fract(sh * 91.7));
			col += vec3(st) * star_amount * (1.0 - dens) * smoothstep(0.0, 0.1, h);
		}
		float toward = textureLod(cloud_tex, uv + sun_dir.xz * 0.02, 0.0).r;
		float lit = clamp(0.6 + (c1 - toward) * 4.0, 0.0, 1.0);
		vec3 ccol = mix(cloud_shadow, cloud_lit, lit);
		ccol += sun_col * pow(s, 6.0) * 0.35 * (1.0 - dens * 0.5);
		col = mix(col, ccol, dens * 0.92);
	}
	COLOR = col;
}
