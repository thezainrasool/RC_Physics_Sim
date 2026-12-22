shader_type sky;
// Static sky so pausing flight also freezes the environment.
float hash2(vec2 p) {
    vec3 q=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float noise2(vec2 p) {
    vec2 a=floor(p), f=fract(p);
    f=f*f*(3.-2.*f);
    return mix(mix(hash2(a),hash2(a+vec2(1,0)),f.x),
               mix(hash2(a+vec2(0,1)),hash2(a+vec2(1,1)),f.x),f.y);
}
void sky(){
    float h=max(EYEDIR.y,0.);
    vec3 sun=normalize(vec3(-.55,.67,.48));
    float beam=max(dot(sun,EYEDIR),0.0);
    vec3 clear=mix(vec3(.77,.86,.93),vec3(.13,.39,.72),pow(smoothstep(.0,.78,h),.44));
    clear+=vec3(.27,.24,.19)*pow(beam,14.)+vec3(.98,.94,.75)*smoothstep(.99982,.99995,beam);
    vec2 p=EYEDIR.xz/(h+.066)*vec2(1.9,2.9)+vec2(1.28,3.7);
    float f=.50*noise2(p)+.25*noise2(2.1*p)+.15*noise2(4.2*p)+.07*noise2(8.7*p)+.03*noise2(17.7*p);
    vec3 cloud=mix(vec3(.98,.99,1.),vec3(.72,.79,.86),smoothstep(.54,.83,f));
    float coverage=smoothstep(.48,.63,f)*smoothstep(.025,.19,h);
    COLOR=mix(clear,cloud,coverage*.91);
}
