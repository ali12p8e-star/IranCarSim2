shader_type spatial;
// One shared material for ALL buildings (MultiMesh).
// Per-instance custom data = (base color rgb, facade type + random seed in alpha).
// alpha = type + fract(seed): 0 stone/plaster, 1 brick, 2 glass tower, 3 concrete + balconies.
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D grain_tex : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
varying vec3 wn;
varying vec4 icol;
varying float btop;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	icol = INSTANCE_CUSTOM;
	float hh = length(MODEL_MATRIX[1].xyz);
	btop = MODEL_MATRIX[3].y + 0.5 * hh - 0.16;
}

void fragment() {
	vec3 base = icol.rgb;
	float tp = floor(icol.a);
	float seed = fract(icol.a) * 97.0;
	float dist = length(VERTEX);
	float yy = wp.y - 0.16;
	float dfar = smoothstep(70.0, 170.0, dist);
	if (wn.y > 0.5) {
		float g = texture(grain_tex, wp.xz * 0.4).r;
		ALBEDO = mix(vec3(0.38, 0.37, 0.36), vec3(0.26, 0.26, 0.27), g);
		ROUGHNESS = 0.95;
	} else {
		float h = abs(wn.x) > 0.5 ? wp.z : wp.x;
		float g1 = texture(grain_tex, vec2(h, yy) * 0.31).r;
		float g2 = texture(grain_tex, vec2(h * 0.9, yy * 0.045) + vec2(seed)).r;
		vec3 wall = base * (0.88 + 0.24 * g1);
		wall *= mix(0.72, 1.0, smoothstep(0.0, 5.0, yy));
		wall *= 1.0 - 0.28 * smoothstep(0.55, 0.9, g2);
		if (tp > 0.5 && tp < 1.5) {
			vec2 bc = vec2(h / 0.24, yy / 0.07);
			bc.x += 0.5 * floor(bc.y);
			vec2 bf = fract(bc);
			float mort = 1.0 - step(0.1, bf.y) * step(0.05, bf.x);
			float bid = hash(floor(bc));
			vec3 bcol = wall * (0.82 + 0.3 * bid);
			bcol = mix(bcol, vec3(0.6, 0.58, 0.54), mort * 0.85);
			float bfade = smoothstep(14.0, 40.0, dist);
			wall = mix(bcol, wall * 0.85, bfade);
		}
		vec3 col = wall;
		vec3 emis = vec3(0.0);
		float rough = 0.9;
		float metal = 0.0;
		float room = night;
		if (yy > btop - 1.1 && btop > 6.0) {
			float cor = smoothstep(btop - 0.25, btop - 0.12, yy);
			col = mix(wall * 1.04, wall * 1.28, cor);
		} else if (yy < 3.6) {
			float sx = h / 5.0;
			float fx = fract(sx);
			vec2 sid = vec2(floor(sx), seed);
			float shop_on = step(0.18, hash(sid));
			float in_x = step(0.08, fx) * step(fx, 0.92);
			float glass_zone = in_x * step(0.45, yy) * step(yy, 2.75) * shop_on;
			float sign_zone = in_x * step(2.85, yy) * step(yy, 3.5) * shop_on;
			float shop_lit = step(0.25, hash(sid + vec2(7.0)));
			vec3 sc = 0.5 + 0.5 * cos(6.2831 * (hash(sid + vec2(3.0)) + vec3(0.0, 0.33, 0.67)));
			sc = mix(vec3(0.55), sc, 0.55);
			vec3 sglass = mix(vec3(0.06, 0.08, 0.1), vec3(0.28, 0.34, 0.4), clamp(yy * 0.3, 0.0, 1.0));
			col = wall;
			col = mix(col, wall * 0.55, step(yy, 0.45) * in_x);
			col = mix(col, sglass, glass_zone);
			col = mix(col, sc * 0.7, sign_zone);
			emis = glass_zone * shop_lit * vec3(1.0, 0.78, 0.5) * (0.1 + night * 1.2);
			emis += sign_zone * sc * (0.05 + night * 1.0);
			rough = mix(0.9, 0.12, glass_zone);
			metal = glass_zone * 0.3;
		} else if (tp > 1.5 && tp < 2.5) {
			vec2 gc = vec2(h / 2.0, yy / 3.4);
			vec2 gf = fract(gc);
			float gl = step(0.04, gf.x) * step(gf.x, 0.96) * step(0.04, gf.y) * step(gf.y, 0.78);
			float hgt = clamp(yy / max(btop, 1.0), 0.0, 1.0);
			vec3 sky = mix(vec3(0.20, 0.32, 0.45), vec3(0.58, 0.70, 0.84), hgt);
			sky *= 0.75 + 0.25 * hash(floor(gc));
			float lit = step(mix(0.93, 0.45, night), hash(floor(gc) + vec2(seed)));
			vec3 inter = vec3(1.0, 0.8, 0.5) * (0.6 + 0.4 * hash(floor(gc) + vec2(5.0)));
			vec3 gcol = mix(sky * (1.0 - 0.8 * night), inter * 0.5, lit * night);
			gcol *= mix(vec3(1.0), base * 1.5, 0.35);
			col = mix(vec3(0.27, 0.29, 0.32), gcol, gl);
			emis = gl * lit * inter * (0.04 + night * 1.2);
			rough = mix(0.5, 0.06, gl);
			metal = gl * 0.65;
		} else {
			vec2 cell = vec2(h / 3.2, yy / 3.2);
			vec2 id = floor(cell);
			vec2 g = fract(cell);
			float wx = step(0.27, g.x) * step(g.x, 0.73);
			float wy = step(0.3, g.y) * step(g.y, 0.8);
			float wnd = wx * wy;
			float inx = step(0.30, g.x) * step(g.x, 0.70);
			float iny = step(0.33, g.y) * step(g.y, 0.77);
			float glass = inx * iny;
			float sill = step(0.27, g.y) * step(g.y, 0.3) * step(0.24, g.x) * step(g.x, 0.76);
			float lintel = step(0.8, g.y) * step(g.y, 0.86) * wx;
			float lit = step(mix(0.9, 0.35, night), hash(id + vec2(seed)));
			float cur = hash(id.yx + vec2(seed * 1.3));
			vec3 dayg = mix(vec3(0.10, 0.13, 0.18), vec3(0.32, 0.42, 0.55), g.y * 0.8 + 0.2 * hash(id));
			vec3 inter = mix(vec3(1.0, 0.78, 0.45), vec3(0.8, 0.9, 1.0), step(0.75, cur)) * (0.7 + 0.3 * cur);
			vec3 gcol = mix(dayg, inter * 0.45, lit * (0.4 + 0.6 * night));
			if (lit < 0.5 && cur > 0.8) {
				gcol = vec3(0.5, 0.46, 0.38);
			}
			gcol *= 1.0 - 0.4 * smoothstep(0.7, 0.77, g.y);
			col = wall;
			col = mix(col, wall * 0.8, lintel);
			col = mix(col, vec3(0.8, 0.8, 0.77), sill);
			col = mix(col, vec3(0.78, 0.78, 0.76), wnd - glass);
			col = mix(col, gcol, glass);
			if (tp > 2.5 || tp < 0.5) {
				float bal = step(0.45, hash(vec2(id.x, seed + 5.0)));
				float inb = step(0.12, g.x) * step(g.x, 0.88);
				float slab = bal * inb * step(g.y, 0.1);
				float rail = bal * inb * step(0.1, g.y) * step(g.y, 0.3);
				float bars = step(0.35, fract(h * 6.0));
				col = mix(col, wall * 0.65, slab);
				col = mix(col, mix(vec3(0.12), wall * 0.8, bars), rail * 0.7);
			}
			emis = glass * lit * inter * (0.05 + room * 1.4);
			rough = mix(0.9, 0.08, glass);
			metal = glass * 0.4;
		}
		col = mix(col, mix(wall, vec3(0.2, 0.25, 0.33), 0.25), dfar * 0.5);
		emis *= 1.0 - 0.4 * dfar;
		ALBEDO = col;
		EMISSION = emis;
		ROUGHNESS = rough;
		METALLIC = metal;
	}
}
