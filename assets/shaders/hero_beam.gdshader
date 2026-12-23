shader_type canvas_item;
render_mode unshaded;
uniform vec4 team : source_color;
uniform float strength = 1.0;
uniform float phase = 0.0;
uniform float opacity = 0.33;
void fragment() {
    float hot = step(team.b, team.r);
    vec3 edge = mix(vec3(0.0,0.918,1.0),vec3(1.,0.451,0.224),hot);
    vec3 center = mix(vec3(0.502,0.98,1.),vec3(1.,0.655,0.486),hot);
    float v = UV.y;
    float x = abs(UV.x-0.5)*2.0;
    float d = x * 142.0 / mix(53.,101.,v);
    float mask = (1.0-smoothstep(0.78,1.0,d)) * smoothstep(0.,0.12,v);
    float alpha = mask*mix(1.,0.8,d)*opacity*(0.965+0.035*sin(phase));
    vec3 tint = mix(center,edge,smoothstep(0.5,0.78,d));
    float glow = max(0.,1.-length(vec2(x,(v-0.882)*3.23)))*0.45*opacity/0.33;
    glow = min(glow,0.8);
    float a = glow+alpha*(1.0-glow);
    COLOR = vec4(mix(tint,team.rgb,glow/max(a,0.0001)),a*strength*COLOR.a);
}
