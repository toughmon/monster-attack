shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;
// 몸을 살짝 부풀려 뒤집어 그린 먹선. 굵기는 화면 픽셀로 정하되 몸 크기에 비례한 한도를 둔다.
// 한도가 없으면 멀리 있는 작은 몸이 선에 파묻혀 검게 뭉개진다.

uniform vec3 ink : source_color = vec3(0.07, 0.05, 0.09);
uniform float width = 2.4; // 세로 1080 화면에서의 픽셀
uniform float ratio = 0.005; // 모델 크기에 대한 굵기의 한도
uniform float most = 1.0; // 굵기의 한도(m). 먼 숲과 성벽이 검어지지 않게 한다
uniform float sink = 0.022; // 선을 뒤로 물리는 거리. 얼굴의 머리카락처럼 얕은 겹침에는 선이 생기지 않는다
uniform float sway = 0.0;

void vertex() {
	if (sway > 0.0) { // toon.gdshader와 같은 식이어야 선이 몸에서 떨어지지 않는다
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		VERTEX.x += (sin(TIME * 1.3 + at.x * 0.4 + at.z * 0.3) + 0.4 * sin(TIME * 3.1 + at.x * 1.9 + at.y)) * sway * VERTEX.y;
	}
	vec4 p = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	float far = max(-p.z, 0.1);
	float size = length(MODEL_MATRIX[1].xyz);
	float pixel = far * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * 1080.0);
	p.xyz += n * min(min(pixel * width, size * ratio), most);
	p.xyz *= 1.0 + size * sink / far; // 시선을 따라 밀면 화면 자리는 그대로고 깊이만 멀어진다
	POSITION = PROJECTION_MATRIX * p;
}

void fragment() {
	ALBEDO = ink;
}
