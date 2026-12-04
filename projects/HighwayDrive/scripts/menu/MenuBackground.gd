class_name MenuBackground
extends Control
## 菜单动态背景：星空、山脊剪影、透视公路与流动车道虚线（单一 shader 实现）。
## 纯 GPU 驱动，不占用业务逻辑，鼠标事件穿透。

const SHADER_CODE := "
shader_type canvas_item;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(float x, float seed) {
	float i = floor(x);
	float f = fract(x);
	float a = hash12(vec2(i, seed));
	float b = hash12(vec2(i + 1.0, seed));
	return mix(a, b, f * f * (3.0 - 2.0 * f));
}

float ridge(float x, float seed) {
	float v = 0.0;
	float amp = 0.5;
	float freq = 1.0;
	for (int i = 0; i < 4; i++) {
		v += vnoise(x * freq + seed * 13.7, seed) * amp;
		freq *= 2.0;
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV;
	float horizon = 0.44;
	vec3 sky_top = vec3(0.016, 0.031, 0.071);
	vec3 sky_low = vec3(0.098, 0.157, 0.263);

	// 夜空渐变
	vec3 col = mix(sky_top, sky_low, smoothstep(0.0, horizon, uv.y));

	// 星空（闪烁）
	vec2 cell = floor(uv * vec2(420.0, 236.0));
	float s = hash12(cell);
	float star_mask = step(0.9965, s) * smoothstep(horizon, horizon - 0.10, uv.y);
	float twinkle = 0.55 + 0.45 * sin(TIME * 2.2 + s * 61.0);
	col += vec3(0.85, 0.88, 1.0) * star_mask * twinkle * 0.9;

	// 地平线暖光
	float glow = exp(-abs(uv.y - horizon) * 16.0);
	col += vec3(0.86, 0.55, 0.22) * glow * 0.28;

	// 地面（路侧草地）
	if (uv.y > horizon) {
		float bands = vnoise(uv.y * 36.0 + floor(uv.x * 5.0) * 2.7, 3.0);
		col = vec3(0.043, 0.071, 0.078) * (0.80 + 0.35 * bands);
	}

	// 远山 / 近山剪影（仅地平线以上）
	float m_far = ridge(uv.x * 5.0, 1.0) * 0.11 + 0.02;
	float m_near = ridge(uv.x * 3.2, 7.0) * 0.17 + 0.015;
	if (uv.y <= horizon + 0.002) {
		float w_far = smoothstep(horizon - m_far - 0.004, horizon - m_far + 0.004, uv.y);
		col = mix(col, vec3(0.058, 0.086, 0.145), w_far);
		float w_near = smoothstep(horizon - m_near - 0.004, horizon - m_near + 0.004, uv.y);
		col = mix(col, vec3(0.039, 0.059, 0.102), w_near);
	}

	// 透视公路
	if (uv.y > horizon) {
		float ny = (uv.y - horizon) / (1.0 - horizon);
		float dx = abs(uv.x - 0.5);
		float half_w = 0.012 + 0.46 * ny;

		float in_road = 1.0 - smoothstep(half_w, half_w + 0.004, dx);
		vec3 asphalt = vec3(0.086, 0.098, 0.118)
			* (0.85 + 0.30 * hash12(floor(uv * 260.0)));
		col = mix(col, asphalt, in_road);

		// 路缘实线（琥珀色）
		float edge = smoothstep(half_w - 0.020, half_w - 0.012, dx)
			- smoothstep(half_w - 0.006, half_w + 0.001, dx);
		col = mix(col, vec3(1.0, 0.82, 0.42), clamp(edge, 0.0, 1.0) * in_road);

		// 中央虚线（向近处滚动，近地平线处淡出）
		float z = 1.0 / max(ny, 0.02);
		float dash = step(0.55, fract(z * 0.22 + TIME * 0.9));
		float center_line = (1.0 - smoothstep(0.0015 + 0.012 * ny, 0.003 + 0.016 * ny, dx))
			* dash * smoothstep(0.0, 0.10, ny);
		col = mix(col, vec3(0.95, 0.92, 0.80), center_line * in_road);

		// 车灯照明（下部中央提亮）
		float lamp = exp(-(dx * 2.6 + (1.0 - ny) * 0.6)) * 0.10;
		col += vec3(0.95, 0.85, 0.55) * lamp * in_road;

		// 近地平线雾化衔接
		col = mix(col, sky_low + vec3(0.86, 0.55, 0.22) * 0.18,
			exp(-(uv.y - horizon) * 26.0) * 0.8);
	}

	// 暗角
	float vig = clamp(1.0 - 0.45 * length(uv - vec2(0.5, 0.45)), 0.0, 1.0);
	col *= vig;

	COLOR = vec4(col, 1.0);
}
"

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var rect := ColorRect.new()
	rect.name = "ShaderBG"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER_CODE
	mat.shader = sh
	rect.material = mat
	add_child(rect)
