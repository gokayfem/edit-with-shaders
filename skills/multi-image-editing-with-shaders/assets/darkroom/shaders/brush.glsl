uniform vec2 uStart;
uniform vec2 uEnd;
uniform float uBrushSize;
uniform float uInk;
void main() {
    vec2 a = (vUV-uStart)*uSize;
    vec2 b = (uEnd-uStart)*uSize;
    float h=clamp(dot(a,b)/max(dot(b,b),1e-8),0.,1.);
    float distancePx=length(a-h*b);
    float radius = uSize.y*uBrushSize;
    float ink=1.-smoothstep(radius*0.78,radius,distancePx);
    float value=mix(matte(vUV),uInk,ink);
    outputColor=vec4(vec3(value),1.);
}
