"""Shot geometry is authored in an 800 × 450 reference frame."""
import json
from pathlib import Path
import numpy as np

root=Path(__file__).resolve().parents[1]
glass=[(145,15),(598,73),(598,322),(145,367)]
sheet=[(111,122),(570,36),(766,274),(202,424)]
shots=[
 ("stormfigure","Storm Figure","storm","reliquary","Sculpture transplant","Lightning","Set the original marble bust on the empty plinth and relight the stone under the lightning.",(417,210,90,123),None,65),
 ("nightpassage","Night Passage","rime","aurora","Window replacement","Glass reflection","Carry the aurora through the sleeper-car window. The compartment stays in its own light.",(370,190,225,170),glass,58),
 ("borrowedsky","Borrowed Sky","visor","fault","Curved reflection","Reflection angle","Reflect the volcanic landscape in the astronaut’s curved visor, under its existing scratches and highlights.",(372,164,95,86),None,61),
 ("double","Treeline","profile","forest","Double exposure","Exposure","Expose a misty spruce forest inside the portrait silhouette.",(428,233,223,219),None,72),
 ("cyanotype","Contact Print","paper","fern","Botanical printing","Development","Contact-print the fern in Prussian blue on the paper, retaining its grain and the shadow across the desk.",(430,230,270,165),sheet,78),
 ("copperline","Copperline","copperline",None,"Automotive finish","Burnish","Trade the coupe’s cobalt lacquer for hammered copper while retaining the garage reflections.",(400,247,284,85),None,69),
 ("rime","Rime","rime",None,"Crystal growth","Frost growth","Grow branching crystals inward from the edges of the train window.",(370,190,225,170),glass,68),
 ("fault","Fault Line","fault",None,"Volcanic flow","Heat","Open a branching lava channel down the volcanic slope, with a hot core and a cooling crust.",(389,227,280,116),None,76),
 ("tideline","Living Tide","tideline",None,"Bioluminescence","Emission","Light the breaking wave crests with blue-green bioluminescence.",(400,251,418,181),None,75),
 ("aperture","Aperture","aperture",None,"Optical mechanism","Iris opening","Replace the iris with overlapping brass aperture blades underneath the original catchlights.",(402,216,64,66),None,52),
]
def projective(corners):
 a=[]; b=[]
 for (x,y),(s,t) in zip(corners,[(0,0),(1,0),(1,1),(0,1)]):
  x/=800;y/=450
  a.extend([[x,y,1,0,0,0,-s*x,-s*y],[0,0,0,x,y,1,-t*x,-t*y]])
  b.extend([s,t])
 matrix=np.append(np.linalg.solve(a,b),1).reshape(3,3)
 return matrix.T.flatten().round(9).tolist()
def build():
 data=[]
 for key,name,base,donor,material,control,desc,zone,quad,phase in shots:
  x,y,w,h=zone
  data.append(dict(id=key,name=name,base=base,donor=donor,material=material,phase=control,desc=desc,zone=[x/800,y/450,w/800,h/450],panel=projective(quad or [(0,0),(800,0),(800,450),(0,450)]),initial=phase,category='Two-image study' if donor else 'Single-image study'))
 (root/'catalog.json').write_text(json.dumps(data,indent=2)+'\n')
if __name__=='__main__':build()
