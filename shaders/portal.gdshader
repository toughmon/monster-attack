shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_opaque;
// 포털의 소용돌이. 가장자리는 뜯긴 듯 일렁이고 몬스터가 나올 때 하얗게 달아오른다.

uniform float heat = 0.0;
uniform float open = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float a = atan(q.y, q.x);
	float twist = a * 3.0 / 6.28318 + log(r + 0.05) * 1.1 - TIME * 0.35;
	float arms = noise(vec2(fract(twist) * 6.0, r * 5.0 - TIME * 1.2)) * 0.6 + noise(q * 6.0 + TIME * 0.8) * 0.4;
	float band = smoothstep(0.35, 0.65, abs(fract(twist) - 0.5) * 2.0);
	float edge = 0.94 + 0.05 * sin(a * 9.0 + TIME * 3.0) * noise(vec2(a * 3.0, TIME));
	if (r > edge) {
		discard;
	}
	vec3 deep = vec3(0.045, 0.01, 0.10);
	vec3 mid = vec3(0.30, 0.07, 0.62);
	vec3 hot = vec3(0.95, 0.55, 1.0);
	float v = clamp(arms * 0.8 + band * 0.45 - (1.0 - r) * 0.55, 0.0, 1.0);
	vec3 c = mix(deep, mid, smoothstep(0.15, 0.55, v));
	c = mix(c, hot, smoothstep(0.6, 0.95, v));
	c += hot * smoothstep(0.80, 0.98, r / edge) * 1.2;
	c = mix(c * mix(0.45, 1.25, open), vec3(1.0, 0.9, 1.2) * 1.8, heat * smoothstep(1.0, 0.1, r) * 0.9);
	ALBEDO = c;
	ALPHA = mix(0.75, 1.0, open);
}
