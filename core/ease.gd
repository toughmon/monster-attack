class_name Ease
extends RefCounted
## 0~1 구간의 완급. 효과는 전투 시간으로 흐르므로 Tween 대신 이 식을 쓴다.


static func quad_in(k: float) -> float:
	return k * k


static func quad_out(k: float) -> float:
	return 1.0 - (1.0 - k) * (1.0 - k)


static func cubic_in(k: float) -> float:
	return k * k * k


static func cubic_out(k: float) -> float:
	var q := 1.0 - k
	return 1.0 - q * q * q


static func quart_out(k: float) -> float:
	var q := (1.0 - k) * (1.0 - k)
	return 1.0 - q * q


static func sine_in_out(k: float) -> float:
	return 0.5 - 0.5 * cos(k * PI)


static func bounce_out(k: float) -> float:
	if k < 1.0 / 2.75:
		return 7.5625 * k * k
	if k < 2.0 / 2.75:
		k -= 1.5 / 2.75
		return 7.5625 * k * k + 0.75
	if k < 2.5 / 2.75:
		k -= 2.25 / 2.75
		return 7.5625 * k * k + 0.9375
	k -= 2.625 / 2.75
	return 7.5625 * k * k + 0.984375
