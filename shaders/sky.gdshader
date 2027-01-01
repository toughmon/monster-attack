shader_type sky;
// 그림책 같은 하늘: 두 색의 그러데이션, 해무리, 붓으로 찍은 듯한 구름.

uniform vec3 top : source_color = vec3(0.25, 0.53, 0.88);
uniform vec3 horizon : source_color = vec3(0.81, 0.9, 0.96);
uniform vec3 cloud : source_color = vec3(1.0);
uniform float cover = 0.5;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031); // sin을 쓰면 먼 곳에서 정밀도가 모자라 구름이 찢어진다
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + 7.1;
		a *= 0.5;
	}
	return v;
}

void sky() {
	float up = max(EYEDIR.y, 0.0);
	vec3 c = mix(horizon, top, pow(up, 0.55));
	if (LIGHT0_ENABLED) {
		float near = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		c += LIGHT0_COLOR * (pow(near, 420.0) * 3.0 + pow(near, 18.0) * 0.22);
	}
	if (EYEDIR.y > 0.0) {
		vec2 p = EYEDIR.xz / (EYEDIR.y + 0.22) * 2.0 + vec2(TIME * 0.006, 0.0);
		float n = fbm(p);
		float body = smoothstep(0.98 - cover, 1.14 - cover, n);
		float under = smoothstep(0.98 - cover, 1.35 - cover, fbm(p + vec2(0.05, 0.13)));
		vec3 puff = mix(cloud, mix(cloud, top, 0.34), floor(under * 3.0 + 0.5) / 3.0); // 붓으로 나눠 칠한 듯한 그늘
		c = mix(c, puff, body * smoothstep(0.0, 0.16, EYEDIR.y) * 0.94);
	}
	COLOR = c;
}
