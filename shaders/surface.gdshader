shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// 程序化真实感表面：世界坐标 fbm 噪声调制颜色/粗糙度 + 可选板块接缝
uniform vec3 base_color : source_color = vec3(0.55, 0.53, 0.50);
uniform vec3 color2 : source_color = vec3(0.42, 0.41, 0.39);
uniform float noise_scale = 0.35;
uniform float noise_strength = 0.5;
uniform float roughness : hint_range(0.0, 1.0) = 0.88;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float tile_size = 0.0;
uniform int tile_plane = 1; // 0=xy 1=xz 2=zy
uniform float seam_width = 0.02;
uniform float seam_dark = 0.35;
uniform float wear = 0.18;
uniform float grime_height = 0.0; // >0 时按高度做底部污渍

varying vec3 world_pos;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	return mix(mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
			mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec3(11.7, 5.3, 7.1);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 p = world_pos;
	float n = fbm(p * noise_scale);
	float n2 = fbm(p * noise_scale * 0.21 + vec3(17.0, 3.0, 9.0));
	float n3 = fbm(p * noise_scale * 3.1 + vec3(5.0, 8.0, 2.0));

	vec3 col = mix(color2, base_color, clamp(n * (0.6 + noise_strength) + (n2 - 0.5) * 0.4, 0.0, 1.0));
	// 大尺度污渍/磨损
	col *= mix(1.0 - wear, 1.0 + wear * 0.45, n2);
	// 细颗粒
	col *= 0.94 + n3 * 0.12;

	// 底部污渍（墙根发暗）
	if (grime_height > 0.0) {
		float g = clamp(1.0 - world_pos.y / grime_height, 0.0, 1.0);
		g = g * g * (0.6 + n * 0.7);
		col *= mix(1.0, 0.62, clamp(g, 0.0, 1.0));
	}

	// 板块接缝
	float seam = 0.0;
	if (tile_size > 0.0) {
		vec2 uv = world_pos.xz;
		if (tile_plane == 0) { uv = world_pos.xy; }
		else if (tile_plane == 2) { uv = world_pos.zy; }
		vec2 g = uv / tile_size;
		vec2 f = abs(fract(g + 0.5) - 0.5);
		vec2 d = fwidth(g);
		vec2 w = vec2(seam_width) + d * 1.5;
		vec2 s = 1.0 - smoothstep(vec2(0.5) - w, vec2(0.5), f);
		seam = max(s.x, s.y);
		// 每块板轻微色差
		vec2 cell = floor(g + 0.5);
		float h = hash31(vec3(cell, 3.7));
		col *= mix(0.90, 1.06, h);
	}
	col = mix(col, col * seam_dark, seam);

	ALBEDO = col;
	ROUGHNESS = clamp(roughness + (n3 - 0.5) * 0.18 - seam * 0.1, 0.05, 1.0);
	METALLIC = metallic;
	SPECULAR = 0.35;
}
