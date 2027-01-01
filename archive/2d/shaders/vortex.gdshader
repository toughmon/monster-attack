shader_type canvas_item;
// 포털 안의 소용돌이. 가운데로 갈수록 더 비틀린다.

// 아틀라스 안에서 소용돌이 그림의 위치(UV)
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
uniform float spin = 0.0;

varying vec4 paint; // 노드의 modulate. 위협의 색이다

void vertex() {
	paint = COLOR;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// 빨려 드는 나선 줄기: 밖에서 굵고 밝고, 안으로 갈수록 어둠에 잠긴다
	float coil = atan(p.y, p.x) * 2.0 - log(max(r, 0.02)) * 3.4 + spin * 2.2;
	float arm = smoothstep(0.15, 1.0, sin(coil)) + 0.5 * smoothstep(0.55, 1.0, sin(coil * 1.5 + spin * 0.7 + 2.0));
	float twist = spin * (0.9 + (1.0 - r) * 0.5) + (1.0 - r) * 2.4;
	p = mat2(vec2(cos(twist), sin(twist)), vec2(-sin(twist), cos(twist))) * p;
	p *= min(1.0 / max(r, 0.001), 1.0 + 0.035 * sin(spin * 2.2 + r * 5.0));
	vec4 c = textureLod(TEXTURE, region.xy + region.zw * (0.5 + p * 0.47), 0.0);
	float depth = smoothstep(0.05, 0.95, r);
	vec3 hue = paint.rgb;
	vec3 glow = hue * (0.18 + 0.5 * c.r) * depth;
	glow += mix(hue, vec3(1.0), 0.45) * arm * depth * depth * 0.5;
	glow += mix(hue, vec3(1.0), 0.6) * smoothstep(0.8, 1.0, r) * 0.55;
	glow += vec3(0.035, 0.01, 0.07);
	COLOR = vec4(glow, (1.0 - smoothstep(0.965, 1.0, r)) * paint.a);
}
