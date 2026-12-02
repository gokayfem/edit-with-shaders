"""Create source comparisons and independently compare browser readbacks with fal PNGs."""
import argparse, hashlib, json
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

root=Path(__file__).resolve().parents[1]
catalog=json.loads((root/'catalog.json').read_text())
mono=root.parent/'editor/fonts/ibm-plex-mono-normal.ttf'
serif=root.parent/'editor/fonts/instrument-serif-normal.ttf'
def pathof(key):
 p=root/'originals'/(key+'.png')
 return p if p.exists() else root.parent/'originals'/(key+'.png')
def read(p):
 return np.asarray(Image.open(p).convert('RGB'))
def render_group(items,multi):
 margin,gap,cell=38,14,650 if multi else 815
 pic_h=round(cell*9/16)
 columns=3 if multi else 2
 w=margin*2+columns*cell+(columns-1)*gap
 rowh=pic_h+81
 sheet=Image.new('RGB',(w,149+rowh*len(items)+32),(20,21,19))
 d=ImageDraw.Draw(sheet)
 d.text((margin,14),'Afterglass',font=ImageFont.truetype(str(serif),62),fill='#f0eee7')
 d.text((w-margin,48),'TWO-IMAGE STUDIES' if multi else 'SINGLE-IMAGE STUDIES',font=ImageFont.truetype(str(mono),20),anchor='ra',fill='#dfb99a')
 labels=['BASE IMAGE','SOURCE B','SHADER EDIT'] if multi else ['ORIGINAL','SHADER EDIT']
 for j,label in enumerate(labels):
  d.text((margin+j*(cell+gap),106),label,font=ImageFont.truetype(str(mono),19),fill='#c5c1b7')
 for i,scene in enumerate(items):
  y=142+i*rowh
  files=[pathof(scene['base'])]
  if multi:files.append(pathof(scene['donor']))
  files.append(root/'edits'/(scene['id']+'.png'))
  for j,p in enumerate(files):
   im=Image.open(p).convert('RGB').resize((cell,pic_h),Image.Resampling.LANCZOS)
   sheet.paste(im,(margin+j*(cell+gap),y))
  d.text((margin,y+pic_h+7),scene['name'],font=ImageFont.truetype(str(serif),40),fill='#f0eee7')
  d.text((w-margin,y+pic_h+26),scene['material'],font=ImageFont.truetype(str(mono),19),anchor='ra',fill='#c7bbaa')
 sheet.save(root/('Two-image comparisons.jpg' if multi else 'Single-image comparisons.jpg'),quality=94,subsampling=0)
def audit(temp,scene):
 k=scene['id']; scratch=lambda suffix:temp/(k+'-'+suffix+'.png')
 src=read(pathof(scene['base']));edit=read(root/'edits'/(k+'.png'));alt=read(scratch('swapped'));z=read(scratch('zero'));b=read(scratch('base'));param=read(scratch('parameter'))
 assert np.array_equal(b,src) and np.array_equal(z,src),k+' base/zero-mix mismatch'
 m=read(scratch('mask'))[:,:,0];m_alt=read(scratch('swapped-matte'))[:,:,0]
 changed=np.any(edit!=src,axis=2);swap=np.any(alt!=edit,axis=2)
 outside=int(changed[m==0].sum());swapoutside=int(swap[(m==0)&(m_alt==0)].sum()); impact=int(swap.sum())
 assert not outside and not swapoutside and changed.sum()>750,k+' ineffective edit or spill'
 assert (impact>500 if scene['donor'] else impact==0),k+' donor dependency failed'
 assert (param!=edit).any(),k+' unresponsive parameter'
 return dict(changed_pixels=int(changed.sum()),outside_selection_changed=outside,alternate_source_B_changed_pixels=impact,swap_outside_both_selections_changed=swapoutside,parameter_changes_pixels=True,zero_mix_equals_original=True,decoded_base_equals_fal=True)
if __name__=='__main__':
 ap=argparse.ArgumentParser();ap.add_argument('capture',type=Path);ap.add_argument('ids',nargs='*');args=ap.parse_args()
 report={}
 for sc in catalog:
  if args.ids and sc['id'] not in args.ids:continue
  report[sc['id']]=audit(args.capture,sc)
  print(sc['id'],report[sc['id']]['changed_pixels'],report[sc['id']]['alternate_source_B_changed_pixels'])
 if not args.ids:
  for p in (root/'originals').glob('*.png'):
   assert hashlib.sha256(p.read_bytes()).hexdigest()==json.loads(p.with_suffix('.json').read_text())['sha256']
  (root/'verification.json').write_text(json.dumps(report,indent=2)+'\n')
  for multi in (False,True):render_group([sc for sc in catalog if bool(sc['donor'])==multi],multi)
