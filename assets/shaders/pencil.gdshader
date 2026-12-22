shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D screen_input : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D paper_map : repeat_disable, filter_linear;
uniform vec2 origin = vec2(0.48, 0.35);
uniform float front = 0.0;
uniform float restore = -85.0;
uniform float strength : hint_range(0.0,1.0) = 0.0;
uniform float unit_scale = 1.0;

float lum(vec2 uv, float level) {
	return dot(textureLod(screen_input, uv, level).rgb, vec3(0.286,0.594,0.120)) * 255.0;
}
float sat(float v) { return clamp(v, 0.0, 1.0); }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 coord = uv / px / unit_scale;
	vec4 fiber = texture(paper_map,uv);
	float h = fiber.r * 1.65;
	float v = fiber.g * 1.57;
	float sw = fiber.b * 1.40;
	float fine = 3.0 * (fiber.a - 0.5);
	float dist = length((uv-origin)/px) / unit_scale;
	dist += fine*9.0 + 9.0*sin(0.15*(coord.x+coord.y)) + 7.0*sw + 4.0*h;
	float weight = strength * sat((front-dist-7.0)/37.0) * sat((dist-restore)/62.0);
	vec4 scene = textureLod(screen_input, uv, 0.0);
	if (weight > 0.0) {
		float shift = 0.55*sin(coord.x*0.21)*sin(coord.y*0.13) + 0.44*sin((coord.x+coord.y)*0.63) + 0.69*fine;
		vec2 sample_uv = uv + px*round(vec2(shift, 0.55*shift + (h-v)*0.67));
		float y = lum(sample_uv,0.0);
		float a = lum(sample_uv,1.3);
		float b = lum(sample_uv,3.0);
		float d = lum(sample_uv,4.6);
		float edge = (max(0.0,a-y)*2.05 + max(0.0,b-a)*1.48 + max(0.0,d-b)*0.93)/(d+43.0);
		float lines = abs(lum(sample_uv+vec2(px.x,0.0),1.3)-lum(sample_uv-vec2(px.x,0.0),1.3))
					+ abs(lum(sample_uv+vec2(0.0,px.y),1.3)-lum(sample_uv-vec2(0.0,px.y),1.3));
		float ink = sat(0.99-y/147.0);
		float depth = sat((101.0-0.28*y-0.72*b)/83.0);
		float shade = sat(0.61*ink+0.38*depth);
		float marks = (0.045+0.085*sw+0.34*h+0.08*ink)*shade + 0.265*v*depth*depth + 0.245*sat((40.0-y)/37.0);
		float graphite = min(1.02,marks+0.92*edge+0.50*lines/(d+44.0));
		float value = 248.0-graphite*215.0+fine*(9.0+43.0*graphite)+3.0*sw-2.0*ink;
		float warmth = 1.0-0.9*graphite;
		float rim = sat(1.0-abs(dist-restore-65.0)/40.0)*18.0;
		vec3 paper = (vec3(value)+vec3(3.0*warmth+rim,0.3*warmth,-9.0*warmth+5.0*graphite))/255.0;
		scene.rgb = mix(scene.rgb,clamp(paper,vec3(0.0),vec3(1.0)),weight);
	}
	COLOR = scene;
}
