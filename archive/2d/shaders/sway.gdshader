shader_type canvas_item;
// 배경 그림의 한 조각을 가장자리는 고정한 채 바람에 흔든다. 정점 색의 r이 움직일 수 있는 정도다.

uniform float amp = 6.0;
uniform float speed = 1.5;
uniform float phase = 0.0;
uniform bool cloth = false;

void vertex() {
	float gust = 0.65 + 0.35 * sin(TIME * 0.5 + phase * 0.2);
	float a = COLOR.r * amp * gust;
	vec2 p = VERTEX;
	if (cloth) {
		VERTEX.x += a * sin(TIME * speed - p.y * 0.035 + phase);
		VERTEX.y += a * 0.5 * sin(TIME * speed * 0.9 - p.y * 0.03 + phase + 1.0);
	} else {
		VERTEX.x += a * (sin(TIME * speed + phase) + 0.45 * sin(TIME * speed * 2.3 + p.x * 0.03 + p.y * 0.02));
		VERTEX.y += a * 0.35 * sin(TIME * speed * 1.7 + p.x * 0.04);
	}
	COLOR = vec4(1.0);
}
