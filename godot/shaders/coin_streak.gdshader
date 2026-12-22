shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// 金幣被吸向主角時拖在後面的速度線：一根細長方塊，前端（貼著金幣）亮、往後漸漸透明
uniform vec4 head_col : source_color = vec4(1.0, 0.95, 0.7, 1.0);
uniform vec4 tail_col : source_color = vec4(1.0, 0.6, 0.12, 1.0);
varying float along;

void vertex() {
	along = VERTEX.z + 0.5;      // 0＝尾端，1＝前端
}

void fragment() {
	ALBEDO = mix(tail_col.rgb, head_col.rgb, along);
	ALPHA = along * along * 0.85;
}
