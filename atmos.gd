class_name Atmos
extends RefCounted
# Realistic sky (gradient + clouds + stars), sun, haze and filmic tonemapping.
# tod: 0 = day, 1 = sunset, 2 = night.

static func apply(host: Node3D, tod: int, quality: int) -> Dictionary:
	var top: Color
	var hor: Color
	var gnd: Color
	var fog: Color
	var sun_rot: Vector3
	var sun_col: Color
	var sun_e: float
	var amb: float
	var fog_d: float
	var disc_e: float
	var glow: float
	var cover: float
	var c_lit: Color
	var c_sh: Color
	var stars: float
	var night := 0.0
	match tod:
		1:
			top = Color(0.17, 0.25, 0.48)
			hor = Color(0.98, 0.58, 0.34)
			gnd = Color(0.25, 0.2, 0.2)
			fog = Color(0.92, 0.6, 0.42)
			sun_rot = Vector3(-9, 70, 0)
			sun_col = Color(1.0, 0.64, 0.38)
			sun_e = 1.7
			amb = 0.8
			fog_d = 0.003
			disc_e = 5.0
			glow = 2.2
			cover = 0.5
			c_lit = Color(1.0, 0.72, 0.52)
			c_sh = Color(0.38, 0.32, 0.42)
			stars = 0.12
			night = 0.45
		2:
			top = Color(0.012, 0.022, 0.065)
			hor = Color(0.05, 0.08, 0.17)
			gnd = Color(0.02, 0.03, 0.05)
			fog = Color(0.04, 0.06, 0.12)
			sun_rot = Vector3(-40, 210, 0)
			sun_col = Color(0.6, 0.7, 1.0)
			sun_e = 0.28
			amb = 1.5
			fog_d = 0.0035
			disc_e = 1.6
			glow = 0.5
			cover = 0.35
			c_lit = Color(0.14, 0.17, 0.26)
			c_sh = Color(0.04, 0.05, 0.09)
			stars = 1.0
			night = 1.0
		_:
			top = Color(0.2, 0.4, 0.78)
			hor = Color(0.7, 0.8, 0.92)
			gnd = Color(0.42, 0.46, 0.44)
			fog = Color(0.72, 0.8, 0.9)
			sun_rot = Vector3(-50, 35, 0)
			sun_col = Color(1.0, 0.95, 0.85)
			sun_e = 1.3
			amb = 0.95
			fog_d = 0.0022
			disc_e = 6.0
			glow = 1.0
			cover = 0.48
			c_lit = Color(1.0, 0.98, 0.95)
			c_sh = Color(0.58, 0.63, 0.72)
			stars = 0.0
	var to_sun := Basis.from_euler(Vector3(deg_to_rad(sun_rot.x), deg_to_rad(sun_rot.y), deg_to_rad(sun_rot.z))).z
	var sm := ShaderMaterial.new()
	sm.shader = load("res://sky.gdshader") as Shader
	sm.set_shader_parameter("sun_dir", to_sun)
	sm.set_shader_parameter("top_col", top)
	sm.set_shader_parameter("hor_col", hor)
	sm.set_shader_parameter("gnd_col", gnd)
	sm.set_shader_parameter("sun_col", sun_col)
	sm.set_shader_parameter("disc_energy", disc_e)
	sm.set_shader_parameter("glow_amount", glow)
	sm.set_shader_parameter("cloud_cover", cover)
	sm.set_shader_parameter("cloud_lit", c_lit)
	sm.set_shader_parameter("cloud_shadow", c_sh)
	sm.set_shader_parameter("star_amount", stars)
	sm.set_shader_parameter("cloud_tex", Veg.noise_tex("cloud", 5, 0.008, 5, 512))
	var sky := Sky.new()
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_32 if quality == 0 else Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = amb
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.0
	env.adjustment_contrast = 1.04
	env.glow_enabled = quality >= 2
	env.glow_intensity = 0.8
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = fog
	env.fog_density = fog_d
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	host.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = sun_rot
	sun.light_color = sun_col
	sun.light_energy = sun_e
	sun.shadow_enabled = quality >= 1
	sun.shadow_blur = 1.4
	sun.directional_shadow_max_distance = 55.0 if quality == 1 else 85.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	host.add_child(sun)
	var vp := host.get_viewport()
	vp.msaa_3d = Viewport.MSAA_DISABLED
	# Render the 3D scene at a fixed target height (phones are 1080p+, far too heavy);
	# UI stays at native resolution. FSR upscales it back sharply.
	var target_h := 440.0 if quality == 0 else (560.0 if quality == 1 else 720.0)
	var win_h := float(DisplayServer.window_get_size().y)
	var sc := clampf(target_h / maxf(win_h, 1.0), 0.4, 1.0)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR   # FSR is not supported by the Compatibility renderer
	vp.scaling_3d_scale = sc
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	return {"env": env, "sun": sun, "night": night}
