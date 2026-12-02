"""Small contour guides in plate coordinates protect occluding rims and eyelids."""
from pathlib import Path
import json
root=Path(__file__).resolve().parents[1]
window=[(145,51),(147,35),(152,25),(162,19),(175,18),(399,46),(401,52),(405,57),(414,57),(420,55),(423,50),(577,72),(588,77),(593,85),(597,99),(598,291),(597,306),(591,315),(580,321),(179,363),(166,361),(155,354),(149,345),(146,332)]
glass=[(284,163),(288,143),(295,126),(306,110),(320,99),(338,90),(356,84),(376,80),(395,81),(413,85),(427,92),(441,102),(451,116),(457,131),(461,149),(464,170),(463,192),(460,211),(454,224),(444,234),(426,241),(404,246),(380,247),(354,246),(333,243),(317,239),(304,232),(295,224),(289,211),(285,193)]
eye=[(337,200),(347,194),(359,188),(376,183),(395,180),(414,177),(431,178),(446,180),(459,184),(467,189),(469,203),(469,225),(463,244),(456,258),(445,269),(431,276),(415,281),(399,282),(382,279),(366,273),(355,263),(345,249),(340,233),(336,218)]
def make(points):
 v=','.join(f'vec2({x}.,{y}.)' for x,y in points)
 return '''float plateBoundary(vec2 uv) {
    vec2 p=originalPosition(uv)*vec2(800.,450.);
    const vec2 points[]=vec2[]('''+v+''');
    bool inside=false;float best=1e12;
    for(int i=0;i<points.length();++i){
        vec2 a=points[i],b=points[(i+1)%points.length()],ab=b-a;
        vec2 d=p-a-ab*clamp(dot(p-a,ab)/dot(ab,ab),0.,1.);
        best=min(best,dot(d,d));
        if((a.y>p.y)!=(b.y>p.y) && p.x<a.x+ab.x*(p.y-a.y)/ab.y)inside=!inside;
    }
    return smoothstep(-.55,.55,(inside?1.:-1.)*sqrt(best));
}
'''
(root/'guards.json').write_text(json.dumps({k:make(v) for k,v in {'nightpassage':window,'rime':window,'borrowedsky':glass,'aperture':eye}.items()}))
