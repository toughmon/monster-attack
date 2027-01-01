shader_type spatial;
render_mode specular_disabled;
// 원화의 색을 살리는 만화 채색. 그림자는 두 단계로 끊기고 윤곽에 얇은 빛이 돈다.

uniform sampler2D paint : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 shade : source_color = vec3(0.56, 0.55, 0.72);
uniform vec4 flash : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform vec3 rim : source_color = vec3(1.0, 0.95, 0.85);
uniform float rim_power = 0.35;
uniform float glow = 0.0; // 밝은 부분이 스스로 빛나는 정도
uniform float burn = 0.0; // 1이면 다 타서 사라진다
uniform vec3 burn_color : source_color = vec3(0.7, 0.35, 1.0);

uniform float sway = 0.0; // 나뭇잎이 바람에 흔들리는 정도

varying vec3 rest;

float hash(vec3 p) {
	p = fract(p * 0.3183 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	rest = VERTEX;
	if (sway > 0.0) {
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		VERTEX.x += (sin(TIME * 1.3 + at.x * 0.4 + at.z * 0.3) + 0.4 * sin(TIME * 3.1 + at.x * 1.9 + at.y)) * sway * VERTEX.y;
	}
}

void fragment() {
	vec3 c = texture(paint, UV).rgb * tint * COLOR.rgb; // COLOR는 틈 그늘. 없는 모델은 흰색이다
	float bright = max(c.r, max(c.g, c.b));
	float vivid = bright - min(c.r, min(c.g, c.b));
	ALBEDO = mix(c, mix(c * 1.5, flash.rgb, 0.22), flash.a); // 맞을 때 제 색을 잃지 않고 밝아진다
	EMISSION = (c * 0.9 + 0.05) * flash.rgb * flash.a + c * glow * smoothstep(0.45, 0.85, vivid) * 2.2;
	float facing = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	EMISSION += rim * c * smoothstep(0.62, 0.78, facing) * rim_power;
	if (burn > 0.0) {
		float n = noise(rest * 9.0);
		if (n < burn) {
			discard;
		}
		EMISSION += burn_color * 4.0 * smoothstep(burn + 0.09, burn, n);
	}
	ROUGHNESS = 1.0;
}

void light() {
	float lit = smoothstep(-0.02, 0.10, dot(NORMAL, LIGHT)) * smoothstep(0.25, 0.65, ATTENUATION);
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += mix(shade * 0.62, vec3(1.0), lit) * LIGHT_COLOR * 0.34;
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT) * 0.6 + 0.4, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR * 0.3;
	}
}
