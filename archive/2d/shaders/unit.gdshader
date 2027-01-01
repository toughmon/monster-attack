shader_type canvas_item;
// 유닛의 살(정점)을 뼈에 묶어 움직인다. 뼈 자세는 battle/puppet.gd가 매 프레임 계산해 넘긴다.
// 뼈대가 없는 그림(공격, 피격)도 같은 경로로 휘고 출렁여서 판때기처럼 기울지 않는다.

const int MAX_BONES = 20;

uniform vec4 bone_basis[20];
uniform vec2 bone_origin[20];
uniform bool rigged = false;
uniform vec2 size = vec2(100.0);
// 바라보는 쪽, 기울기(px), 떨림(px), 움직임의 세기
uniform vec4 pose = vec4(1.0, 0.0, 0.0, 1.0);
uniform vec2 squash = vec2(1.0);
uniform float clock = 0.0;
// 같은 몸을 바닥에 눕혀 그림자로 쓴다.
uniform bool shadow = false;
uniform vec3 tint = vec3(1.0);
uniform vec3 flash = vec3(0.0);

varying vec4 paint; // 노드의 modulate

void vertex() {
	paint = COLOR;
	vec2 rest = VERTEX;
	vec2 p = rest;
	if (rigged) {
		p = vec2(0.0);
		for (int i = 0; i < 3; i++) {
			int b = int(CUSTOM0[i] + 0.5);
			p += (mat2(bone_basis[b].xy, bone_basis[b].zw) * rest + bone_origin[b]) * CUSTOM1[i];
		}
	}
	float up = max(0.0, -rest.y / size.y); // 발바닥 0, 정수리 1
	if (!rigged) {
		// 몸 뒤로 늘어진 천과 머리카락 쪽만 물결친다
		float back = clamp(-pose.x * rest.x / size.x * 2.4 - 0.25, 0.0, 1.0) * min(1.0, up * 3.0) * pose.w;
		p.x += sin(clock * 11.0 + rest.y * 0.045) * 5.0 * back;
		p.y += sin(clock * 11.0 + rest.x * 0.05 + 1.0) * 6.0 * back;
	}
	p.x = p.x * squash.x + pose.y * pow(up, 1.5) + pose.z * up;
	p.y = p.y * squash.y + abs(pose.y) * up * up * 0.12;
	VERTEX = shadow ? vec2(p.x - p.y * 0.42, p.y * 0.24) : p;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	COLOR = (shadow ? vec4(0.03, 0.04, 0.086, c.a) : vec4(c.rgb * tint + flash, c.a)) * paint;
}
