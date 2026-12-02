"""Bundle the complete darkroom for direct offline opening."""
import base64, json
from io import BytesIO
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
def data(kind, data):
    return f"data:{kind};base64," + base64.b64encode(data).decode()

def build():
    template = (ROOT/'editor/layout.html').read_text()
    shaders = {p.name:p.read_text()+'\n' for p in (ROOT/'shaders').iterdir() if p.suffix in ('.vert','.glsl')}
    extension = ROOT/'fieldwork'
    catalog = json.loads((extension/'catalog.json').read_text())
    shaders.update({p.name:p.read_text()+'\n' for p in (extension/'shaders').glob('*.glsl')})
    shaders['fieldwork-host.glsl'] = (extension/'host.glsl').read_text()+'\n'
    thumbs, plates = {}, {}
    for p in [*(ROOT/'originals').glob('*.png'), *(extension/'originals').glob('*.png')]:
        plates[p.stem] = data('image/png',p.read_bytes())
        im = Image.open(p).convert('RGB')
        im.thumbnail((240,135),Image.Resampling.LANCZOS)
        out = BytesIO(); im.save(out,format='JPEG',quality=88)
        thumbs[p.stem] = data('image/jpeg',out.getvalue())
    fonts = []
    for family,stem in [('IBM Plex Mono','ibm-plex-mono'),('Instrument Serif','instrument-serif')]:
        raw = (ROOT/'editor/fonts'/f'{stem}-normal.ttf').read_bytes()
        fonts.append("@font-face{font-family:'"+family+"';src:url("+data('font/ttf',raw)+") format('truetype');font-display:swap}")
    credits=(ROOT/'CREDITS.md').read_text() if (ROOT/'CREDITS.md').exists() else ''
    licenses={p.name:p.read_text() for p in (ROOT/'licenses').iterdir()}
    payload=json.dumps(dict(guards=json.loads((extension/"guards.json").read_text()),catalog=catalog,shaders=shaders,thumbs=thumbs,plates=plates,credits=credits,licenses=licenses),ensure_ascii=False).replace('<','\\u003c')
    html=template.replace('__FONTS__','\n'.join(fonts)).replace('__CSS__',(ROOT/'editor/style.css').read_text()).replace('__BUNDLE__',payload).replace('__JS__',(ROOT/'editor/fieldwork.js').read_text()+'\n'+(ROOT/'editor/renderer.js').read_text())
    (ROOT/'Afterglass.html').write_text(html)

if __name__ == '__main__': build()
