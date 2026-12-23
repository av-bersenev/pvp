shader_type canvas_item;
render_mode unshaded;
uniform vec4 team : source_color;
uniform float strength = 1.0;
uniform float phase = 0.0;
void fragment() {
    float pulse = 0.5+0.5*sin(phase);
    vec2 p = (UV-0.5)*vec2(280.,84.);
    float r = length(p/vec2(94.+3.*pulse,18.));
    float d = abs(r-1.);
    float aa = max(fwidth(r),0.001);
    float dist = d/aa;
    float width = max(0.7,0.016/aa);
    float core = 1.-smoothstep(width*0.52,width+0.5,dist);
    float rim = 1.-smoothstep(width*1.6,width*2.35+0.6,dist);
    float base = max(0.,1.-length(p/vec2(124.,39.)))*0.68;
    float halo = exp(-d*10.)*0.85;
    vec3 ice = mix(vec3(0.87,1.,1.),vec3(1.,0.95,0.76),step(team.b,team.r));
    vec3 col = mix(team.rgb,ice,core);
    COLOR = vec4(col,max(max(base,halo),rim)*strength*COLOR.a);
}
