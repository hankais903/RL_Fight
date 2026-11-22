shader_type spatial;
render_mode unshaded, blend_mix, depth_prepass_alpha, cull_back, shadows_disabled;
// 分身的殘影：半透明、單一顏色，輪廓邊緣比較亮；先寫深度，身體自己疊在一起的地方才不會透出亂七八糟的內部
uniform vec4 color : source_color = vec4(0.62, 0.42, 1.0, 1.0);
uniform float alpha = 1.0;
uniform float rim = 1.0;      // 輪廓邊緣加亮的程度（巨掌用低一點，不然每一節指節的交界都是一圈亮邊）
uniform float fill = 0.42;    // 正面的不透明度

void fragment() {
	float f = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.6);
	ALBEDO = mix(color.rgb * 0.55, color.rgb * 0.6 + vec3(0.45), f * rim);
	ALPHA = clamp((fill + 0.5 * f * rim) * alpha, 0.0, 1.0);
}
