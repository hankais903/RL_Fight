shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// 天降掌的平面手掌：一張手掌圖貼在水平的面上。圖的紅色頻道是亮度（輪廓亮邊、掌心漸層、掌紋），透明度是手的形狀。
// 輪廓的亮邊偏白、裡面是指定的顏色，半透明、看得到底下的人
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 color : source_color = vec4(1.0, 0.82, 0.3, 1.0);
uniform float alpha = 1.0;

void fragment() {
	vec4 t = texture(tex, UV);
	float edge = smoothstep(0.62, 0.95, t.r);
	ALBEDO = mix(color.rgb * (0.55 + t.r * 0.75), vec3(1.0, 0.97, 0.85), edge);
	ALPHA = clamp(t.a * alpha * (0.5 + 0.2 * t.r + 0.45 * edge), 0.0, 1.0);
}
