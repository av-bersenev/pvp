shader_type canvas_item;
render_mode unshaded;
uniform vec4 team : source_color;
uniform float strength=0.0;
uniform float enabled_amount=1.0;
uniform float phase=0.0;
void fragment(){
    float pulse=0.5+0.5*sin(phase);
    float r=length((UV-0.5)*2.9);
    float d=abs(r-(0.96+strength*0.055*pulse));
    float aa=max(fwidth(r)*0.55,0.008);
    float band=1.0-smoothstep(0.04,0.075+aa,d);
    float core=1.0-smoothstep(0.009,0.032+aa,d);
    float aura=exp(-d*d*19.0)*strength*(0.5+0.35*pulse);
    float shadow=(1.0-smoothstep(0.67,1.12,r))*0.2;
    float light=max(band,aura);
    vec3 col=mix(vec3(0.02,0.042,0.085),team.rgb,light);
    col=mix(col,vec3(1.0,0.99,0.91),core*strength);
    COLOR=vec4(col,max(light,shadow)*mix(0.32,1.0,strength)*enabled_amount*COLOR.a);
}
