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
    // полупрозрачный дым и искры контура не дают: иначе вокруг них россыпь точек
    return smoothstep(0.35,0.75,texture(hero_tex,crop.xy+q*crop.zw).a)*valid;
}
void fragment(){
    vec2 p = mix(UV,vec2(1.0)-UV,flip_axes)*(1.0+2.0*pad)-pad;
    vec2 delta = max(fwidth(p)*0.82, pad*0.19);
    float inner=0.0;
    float outer=0.0;
    for(int i=0;i<12;i++){
        float a=float(i)*0.5235987756;
        vec2 d=vec2(cos(a),sin(a))*delta;
        inner=max(inner,coverage(p+d*mix(0.75,1.55,strength)));
        outer=max(outer,coverage(p+d*mix(1.60,2.7,strength)));
    }
    float light=smoothstep(0.12,0.8,inner);
    vec3 ink=mix(vec3(0.015,0.033,0.08),team.rgb,light*mix(0.62,1.0,strength));
    COLOR=vec4(ink,max(inner,outer)*enabled_amount*COLOR.a);
}
