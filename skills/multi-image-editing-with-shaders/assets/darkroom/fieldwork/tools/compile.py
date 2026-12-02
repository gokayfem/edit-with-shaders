from pathlib import Path
from tempfile import NamedTemporaryFile
import subprocess, json, sys
root=Path(__file__).resolve().parents[1]
base=root.parent/'shaders'
host=(base/'common.glsl').read_text()+'\n'+(root/'host.glsl').read_text()
guards=json.loads((root/'guards.json').read_text())
for p in sorted((root/'shaders').glob('*.glsl')):
 op=host+'\n'+p.read_text()+'\n'
 for suffix in [(base/'composite.glsl').read_text(),guards.get(p.stem,'float plateBoundary(vec2 uv){return 1.0;}')+'\nvoid main(){outputColor=vec4(selection(vUV)*plateBoundary(vUV));}']:
  with NamedTemporaryFile('w',suffix='.frag') as f:
   f.write(op+suffix);f.flush()
   run=subprocess.run(['glslangValidator','-S','frag',f.name],text=True,capture_output=True)
   if run.returncode: sys.exit(p.name+' '+run.stdout)
 print(p.name,'OK')
