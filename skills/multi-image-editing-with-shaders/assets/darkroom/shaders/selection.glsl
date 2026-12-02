uniform int uScene;

// Hand-placed guide around the marble, in half-resolution reference pixels.
// Along the contour the GPU snaps the matte to the strongest local colour edge.
const vec2 outline[] = vec2[](
    vec2(402,127),vec2(404,112),vec2(412,94),vec2(418,81),vec2(429,74),
    vec2(442,64),vec2(466,55),vec2(486,49),vec2(504,44),vec2(527,43),
    vec2(546,46),vec2(567,51),vec2(583,58),vec2(603,70),vec2(617,84),
    vec2(630,102),vec2(640,121),vec2(646,136),vec2(657,138),vec2(664,146),
    vec2(663,153),vec2(671,160),vec2(675,177),vec2(673,188),vec2(670,195),
    vec2(670,209),vec2(664,221),vec2(659,226),vec2(649,232),vec2(647,243),
    vec2(639,253),vec2(627,258),vec2(612,261),vec2(607,267),vec2(609,275),
    vec2(604,282),vec2(602,293),vec2(601,306),vec2(596,312),vec2(594,326),
    vec2(595,345),vec2(599,359),vec2(612,364),vec2(630,376),vec2(643,389),
    vec2(652,399),vec2(669,409),vec2(678,420),vec2(683,436),vec2(683,451),
    vec2(678,477),vec2(675,484),vec2(643,488),vec2(596,491),vec2(534,494),
    vec2(464,495),vec2(424,492),vec2(398,488),vec2(387,472),vec2(378,453),
    vec2(367,427),vec2(357,405),vec2(353,388),vec2(356,382),vec2(369,377),
    vec2(371,371),vec2(390,364),vec2(400,359),vec2(413,356),vec2(430,348),
    vec2(446,343),vec2(457,341),vec2(460,336),vec2(463,317),vec2(453,315),
    vec2(443,309),vec2(440,302),vec2(437,291),vec2(431,279),vec2(425,261),
    vec2(423,251),vec2(418,235),vec2(414,231),vec2(414,223),vec2(417,210),
    vec2(418,192),vec2(413,180),vec2(410,168),vec2(406,156),vec2(405,138)
);
const vec2 refSize = vec2(960.0,540.0);
float bustSelection(vec2 uv) {
    vec2 p = uv * refSize;
    if (p.x < 343.0 || p.x > 695.0 || p.y < 32.0 || p.y > 506.0) return 0.0;
    bool inside = false;
    float best = 1e8;
    vec2 nearPoint = p, inward = vec2(1.,0.);
    for (int i = 0; i < outline.length(); ++i) {
        vec2 a = outline[i], b = outline[(i+1)%outline.length()];
        vec2 ab = b-a;
        vec2 closest = a + ab*clamp(dot(p-a,ab)/dot(ab,ab),0.,1.);
        float dist2 = dot(p-closest,p-closest);
        if (dist2 < best) { best=dist2; nearPoint=closest; inward=normalize(vec2(-ab.y,ab.x)); }
        if ((a.y > p.y) != (b.y > p.y)) {
            if (p.x < a.x + ab.x*(p.y-a.y)/ab.y) inside = !inside;
        }
    }
    float signedDist = sqrt(best) * (inside ? 1.0 : -1.0);
    if (abs(signedDist) > 7.5) return inside ? 1.0 : 0.0;
    float score = 0.0, shift=0.0;
    for (int i=-12;i<=12;++i) {
        float s=float(i)*0.5;
        vec3 a=plate((nearPoint+(s-1.0)*inward)/refSize);
        vec3 b=plate((nearPoint+(s+1.0)*inward)/refSize);
        vec3 edge = b-a;
        float strength = length(edge)*(1.0-0.065*abs(s));
        if (strength > score) {score=strength;shift=s;}
    }
    return smoothstep(-0.70,0.70,signedDist-shift*smoothstep(0.025,0.10,score));
}

// A soft spatial gate and a warm-pigment key protect veins, moss and twigs.
float wingSelection(vec2 uv) {
    vec2 p = uv * refSize;
    float spread = length((p-vec2(484.,260.))/vec2(332.,151.));
    float region = 1.0-smoothstep(0.97,1.05,spread);
    vec3 c=plate(uv);
    float orange = min(c.r-c.b,(c.r-c.g)*1.9);
    return region*smoothstep(0.025,0.12,orange);
}
void main() {
    float value=0.0;
    if (uScene == 1) {
        vec2 p=lensCoord(vUV);
        float extent = length(vec2(p.x/5.6, (p.y + 0.18*p.x)/2.60));
        value=1.0-smoothstep(0.78,1.0,extent);
    } else if (uCustom == 0) {
        value = uScene == 0 ? bustSelection(vUV) : wingSelection(vUV);
    }
    outputColor=vec4(vec3(value),1.);
}
