uniform sampler2D uDonor;
uniform sampler2D uBustMatte;
uniform vec2 uDonorSize;
uniform int uNativeBust;
uniform vec4 uZone;
uniform mat3 uPanelMap;
uniform vec2 uShift;
uniform float uScale;
vec3 donor(vec2 uv) { return texture(uDonor,clamp(uv,0.,1.)).rgb; }
vec2 zone(vec2 uv) { return (uv-uZone.xy)/uZone.zw; }
vec2 originalPosition(vec2 uv) { return (uv-uZone.xy)/uScale+uZone.xy-uShift; }
vec2 panelUV(vec2 uv) {
    vec3 h=uPanelMap*vec3(originalPosition(uv),1.);
    return h.xy/(abs(h.z)<.00001?.00001:h.z);
}
float panelMask(vec2 q) {
    vec2 d=min(q,1.-q);
    return smoothstep(0.,.0015,min(d.x,d.y));
}
vec2 bustUV(vec2 uv) {
    vec2 q=0.5+0.5*zone(uv);
    if(uNativeBust==1) return mix(vec2(353./960.,43./540.),vec2(684./960.,495./540.),q);
    vec2 bounds=uZone.zw*uSize;
    vec2 fit=bounds/(uDonorSize*min(bounds.x/uDonorSize.x,bounds.y/uDonorSize.y));
    return .5+(q-.5)*fit;
}
float bustAlpha(vec2 q) {
    if(any(lessThan(q,vec2(0.)))||any(greaterThan(q,vec2(1.))))return 0.;
    if(uNativeBust==1){
        float a=texture(uBustMatte,vec2(q.x,1.-q.y)).r;
        vec2 p=q*vec2(960.,540.);
        // On the original dark wooden stand the contact edge has nearly
        // identical colors on both sides. Use the carved base profile here.
        if(p.y>472.0){
            float x=p.x-528.;
            float bottom=492.7-.00038*x*x-.012*x;
            float left=389.+.67*(p.y-472.);
            float right=679.-.24*(p.y-472.);
            float shape=smoothstep(-.35,.35,min(min(p.x-left,right-p.x),bottom-p.y));
            a=mix(a,shape,smoothstep(472.,481.,p.y));
        }
        return a;
    }
    return texture(uDonor,q).a;
}
float fwDescending(float upper,float lower,float x){return 1.-smoothstep(lower,upper,x);}
