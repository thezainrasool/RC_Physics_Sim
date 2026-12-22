shader_type spatial;
render_mode specular_disabled;

// One depth value for grass, asphalt and every marking. All dimensions are metres.
varying vec2 field_pos;
uniform vec3 meadow : source_color = vec3(0.518, 0.620, 0.337);
uniform vec3 grass_light : source_color = vec3(0.396, 0.569, 0.298);
uniform vec3 grass_dark : source_color = vec3(0.349, 0.529, 0.267);
uniform vec3 paint : source_color = vec3(0.969, 0.961, 0.910);

void vertex() {
    field_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

// Integrate the width covered by a stripe over a pixel. Subpixel lines fade
// instead of blinking as the camera moves.
float stripe(float offset, float half_size, float pixel) {
    return clamp((half_size - abs(offset)) / pixel + 0.5, 0.0, min(1.0, 2.0 * half_size / pixel));
}

float grain2(vec2 p){
    vec3 h=fract(vec3(p.xyx)*vec3(.123,.115,.106));
    h+=dot(h,h.yzx+31.2);
    return fract((h.x+h.y)*h.z);
}
float field_noise(vec2 x){
    vec2 a=floor(x),f=fract(x);
    f=f*f*(3.-2.*f);
    return mix(mix(grain2(a),grain2(a+vec2(1,0)),f.x),mix(grain2(a+vec2(0,1)),grain2(a+vec2(1,1)),f.x),f.y);
}
float number(vec2 q,vec2 px,int digit){
    float bars=stripe(q.x,.42,px.x)*max(stripe(q.y,.083,px.y),stripe(abs(q.y)-1.02,.083,px.y));
    float left=stripe(q.x+.36,.073,px.x)*stripe(q.y,1.07,px.y);
    float right=stripe(q.x-.36,.073,px.x)*stripe(q.y,1.07,px.y);
    if (digit==1) return stripe(q.x,.092,px.x)*stripe(q.y,1.1,px.y);
    if (digit==3) return max(bars,right);
    if (digit==6) return max(max(bars,left),right*stripe(q.y-.53,.54,px.y));
    return max(max(bars,left),right);
}
void fragment() {
    vec2 p = field_pos;
    vec2 px = max(fwidth(p), vec2(0.0001));
    float x = abs(p.x);
    float mown = stripe(p.x, 186.0, px.x) * stripe(p.y + 70.0, 255.0, px.y);
    float band = stripe(mod(p.x + 12.0, 24.0) - 12.0, 6.0, px.x);
    vec3 grass = mix(meadow, mix(grass_dark, grass_light, band), mown);

    float footprint=max(px.x,px.y);
    float terrain=field_noise(p*.065)+0.5*field_noise(p*.32)-.75;
    float blades=(field_noise(p*vec2(7.,13.))-.5)*(1.-smoothstep(.03,.21,footprint));
    grass=grass*vec3(.86,.93,.81)+vec3(.063,.06,.035)*terrain+vec3(.112,.11,.06)*blades;
    // Pilot box on the west side.
    vec2 box_d = abs(p - vec2(-6.5, -3.0));
    float outline = max(stripe(box_d.x-1.1,0.035,px.x)*stripe(box_d.y,1.535,px.y),
                        stripe(box_d.y-1.5,0.035,px.y)*stripe(box_d.x,1.135,px.x));
    grass = mix(grass,vec3(1.0,0.89,0.59),outline);

    float paved = stripe(x,4.5,px.x) * stripe(p.y + 110.0,120.0,px.y);
    float side = stripe(x-4.2,0.0525,px.x);
    float dash = stripe(x,0.0575,px.x) * stripe(mod(p.y+7.0,6.0)-3.0,1.45,px.y)
               * stripe(p.y+112.0,102.0,px.y);
    float threshold = stripe(mod(x-0.78+0.425,0.85)-0.425,0.245,px.x)
                    * stripe(x-2.055,1.64,px.x) * stripe(abs(p.y+110.0)-116.,1.5,px.y);

    if(abs(abs(p.y+110.)-112.)<2.0 && x<2.) {
        vec2 q=vec2(p.x,p.y+110.);
        bool north=q.y>0.;
        if(!north) q=-q;
        q.y-=112.;
        float digits=max(number(q+vec2(.63,0.),px,north?3:1),number(q-vec2(.63,0.),px,north?6:8));
        threshold=max(threshold,digits);
    }
    float zone=stripe(x-2.8,.28,px.x)*stripe(abs(p.y+110.)-97.,2.8,px.y);
    threshold=max(threshold,zone);
    // Continuous, band-limited texture at ground level. Fade before aliasing.
    float detail = 1.0-smoothstep(0.004,0.018,max(px.x,px.y));
    float grain = sin(p.x*109.0+p.y*53.0)*sin(p.y*92.0-p.x*37.0);
    vec3 asphalt = vec3(0.34,0.37,0.408) + grain * 0.009 * detail;
    asphalt+=.023*(field_noise(p*.56)-.5)+.012*(field_noise(p*6.)-.5)*(1.-smoothstep(.04,.21,footprint));
    asphalt-=.034*stripe(x-.85,.24,px.x)*stripe(abs(p.y+110.)-86.,19.,px.y);
    vec3 runway = mix(asphalt,paint,max(side,max(dash,threshold)));
    ALBEDO = mix(grass,runway,paved);
    ROUGHNESS = 1.0;
    SPECULAR = 0.0;
}
