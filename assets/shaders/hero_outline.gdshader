shader_type canvas_item;
render_mode unshaded;
uniform sampler2D hero_tex : source_color, filter_linear, repeat_disable;
uniform vec4 crop;
uniform vec2 pad;
uniform vec2 flip_axes;
uniform vec4 team : source_color;
uniform float strength = 0.0;
uniform float enabled_amount = 1.0;
float coverage(vec2 p) {
    vec2 inset = 0.5 / (vec2(textureSize(hero_tex,0))*crop.zw);
    vec2 q = clamp(p,inset,vec2(1.0)-inset);
    float valid = step(0.0,min(p.x,p.y))*step(max(p.x,p.y),1.0);
    return texture(hero_tex,crop.xy+q*crop.zw).a*valid;
}
void fragment(){
    vec2 p = mix(UV,vec2(1.0)-UV,flip_axes)*(1.0+2.0*pad)-pad;
    vec2 delta = max(fwidth(p)*0.82,vec2(0.01477));
    float inner=0.0;
    float outer=0.0;
    for(int i=0;i<12;i++){
        float a=float(i)*0.5235987756;
        vec2 dir=vec2(cos(a),sin(a))*delta;
        inner=max(inner,coverage(p+dir));
        outer=max(outer,coverage(p+dir*1.85));
    }
    vec3 pale=mix(vec3(0.808,1.,1.),vec3(1.,0.898,0.812),step(team.b,team.r));
    COLOR=vec4(mix(team.rgb,pale,inner),max(inner,outer*0.38)*strength*COLOR.a);
}
