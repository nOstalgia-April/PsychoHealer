shader_type canvas_item;
render_mode unshaded;

uniform float fill : hint_range(0.0, 1.0) = 0.55;
uniform vec4 water_color : source_color = vec4(0.08, 0.20, 0.38, 0.22);
uniform vec4 foam_color : source_color = vec4(0.35, 0.60, 0.85, 0.18);

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float slosh : hint_range(0.0, 1.0) = 0.0;
uniform float refraction_strength = 0.02;

uniform float vertical_ripple_strength = 0.35;
uniform float vertical_ripple_freq = 18.0;
uniform float vertical_ripple_speed = 0.25;
uniform float vertical_ripple_sharpness = 3.0;

uniform float normal_strength = 1.2;
uniform float spec_strength = 0.14;
uniform float spec_power = 64.0;

uniform float edge_softness = 0.01;
uniform float foam_thickness = 0.012;

uniform float wave_amp = 0.015;
uniform float wave_freq = 10.0;
uniform float wave_speed = 0.8;

uniform float texture_strength = 0.08;
uniform float texture_scale = 6.0;
uniform float texture_speed = 0.12;


float _hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 78.233);
	return fract(p.x * p.y);
}


float _value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float a = _hash(i);
	float b = _hash(i + vec2(1.0, 0.0));
	float c = _hash(i + vec2(0.0, 1.0));
	float d = _hash(i + vec2(1.0, 1.0));
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}


float _fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * _value_noise(p);
		p *= 2.0;
		a *= 0.5;
	}
	return v;
}


float _wave(float x, float t) {
	float w1 = sin((x * wave_freq) * (2.0 * PI) + t * wave_speed);
	float w2 = sin((x * wave_freq * 1.73) * (2.0 * PI) + t * (wave_speed * 1.31) + 1.7);
	return (w1 * 0.6 + w2 * 0.4) * wave_amp;
}

float height_field(vec2 uv, float t) {
	vec2 p = uv * texture_scale;
	p += vec2(t * texture_speed, t * texture_speed * 0.73);
	float n = _fbm(p);
	float phase = _fbm(p + vec2(3.1, 7.7)) * (2.0 * PI);

	float stripe_phase = (uv.x * vertical_ripple_freq + t * vertical_ripple_speed) * (2.0 * PI) + phase;
	float stripe = sin(stripe_phase);
	stripe = sign(stripe) * pow(abs(stripe), vertical_ripple_sharpness);
	stripe *= vertical_ripple_strength;

	float noise = (n - 0.5) * texture_strength;
	return noise * 0.65 + stripe;
}


void fragment() {
	vec2 uv = UV;
	float fill_clamped = clamp(fill, 0.0, 1.0);
	float slosh_clamped = clamp(slosh, 0.0, 1.0);

	float base_surface = 1.0 - fill_clamped;
	float wave_factor = smoothstep(0.02, 0.1, fill_clamped);
	float wave_strength = mix(0.35, 1.0, slosh_clamped);
	float surface = base_surface + _wave(uv.x, TIME) * wave_factor * wave_strength;
	surface += sin(uv.x * (2.0 * PI) * 2.0 + TIME * 2.2) * (0.022 * slosh_clamped) * wave_factor;
	surface = clamp(surface, 0.0, 1.0);

	float mask = smoothstep(surface, surface + edge_softness, uv.y);

	float dist = abs(uv.y - surface);
	float surface_band = 1.0 - smoothstep(0.02, 0.12, dist);

	float t = TIME;
	float eps = 0.0025;
	float h = height_field(uv, t);
	float hx = height_field(uv + vec2(eps, 0.0), t);
	float hy = height_field(uv + vec2(0.0, eps), t);
	vec2 grad = vec2(hx - h, hy - h);
	vec3 normal = normalize(vec3(-grad * normal_strength, 1.0));

	float depth = smoothstep(surface, 1.0, uv.y);
	float depth_factor = mix(0.6, 1.0, depth);
	float slosh_factor = mix(0.6, 1.25, slosh_clamped);

	vec2 distort = normal.xy * refraction_strength * depth_factor * slosh_factor;
	distort += vec2(sin(uv.x * (2.0 * PI) * wave_freq + t * wave_speed), 0.0) * (
		refraction_strength * 0.18 * surface_band * slosh_factor
	);
	distort *= mask;

	vec2 screen_uv = clamp(SCREEN_UV + distort, vec2(0.0), vec2(1.0));
	vec4 scene = texture(screen_texture, screen_uv);

	float tint_amount = clamp(water_color.a + (h * 0.08), 0.0, 1.0);
	vec3 rgb = mix(scene.rgb, water_color.rgb, tint_amount);

	vec3 light_dir = normalize(vec3(-0.35, -0.25, 1.0));
	float ndl = clamp(dot(normal, light_dir), 0.0, 1.0);
	rgb *= mix(0.92, 1.08, ndl);

	rgb *= 1.0 - (depth * 0.10);

	vec3 view_dir = vec3(0.0, 0.0, 1.0);
	vec3 half_dir = normalize(light_dir + view_dir);
	float spec = pow(max(dot(normal, half_dir), 0.0), spec_power);
	spec *= spec_strength * surface_band * mix(0.75, 1.2, slosh_clamped);
	rgb += spec * foam_color.rgb;

	vec4 out_col = vec4(rgb, mask);

	float foam = 1.0 - smoothstep(foam_thickness, foam_thickness + edge_softness, dist);
	foam *= mask;
	foam *= smoothstep(0.02, 0.05, fill_clamped);
	foam *= mix(0.75, 1.0, slosh_clamped);

	float foam_alpha = foam * foam_color.a;
	out_col.rgb = mix(out_col.rgb, foam_color.rgb, foam_alpha);
	out_col.a = max(out_col.a, foam_alpha);

	COLOR = out_col;
}
