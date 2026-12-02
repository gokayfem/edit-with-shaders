const bundle = JSON.parse(document.querySelector('#bundle').textContent);
const byId = id => document.getElementById(id);
const canvas = byId('canvas');
const gl = canvas.getContext('webgl2', {alpha:false, antialias:false, preserveDrawingBuffer:true, powerPreference:'high-performance'});
const scenes = [
  {id:'reliquary', name:'Reliquary', category:'Sculpture', material:'Obsidian & gold', phase:'Fracture growth', desc:'Recast carved marble in polished obsidian. Gold catches the light along the fracture lines.'},
  {id:'perihelion', name:'Perihelion', category:'Optics', material:'Accretion disk', phase:'Orbit', desc:'Turn the suspended sphere into a dark star. A tilted accretion disk bends around its silhouette.'},
  {id:'nocturne', name:'Nocturne', category:'Structural color', material:'Morpho scales', phase:'Iridescence', desc:'Shift the amber wing cells through cobalt and turquoise while keeping their veins and surface detail.'},
];
scenes.push(...bundle.catalog);
const initialPhase = [77,37,44,...bundle.catalog.map(x=>x.initial)];
function sceneStates(custom=null) {
  return scenes.map((scene,i)=>({mix:100,phase:initialPhase[i],center:[.4999,.4777],radius:.13,custom,strokes:[],donorOverride:null,shift:[0,0],scale:1}));
}
const studies=sceneStates();
let state=studies, userStates=null;
let current=0, mode=0, tool='view', split=.5, brushRadius=.04, pending=null, loadId=0, ready=false;
let programs=[], selection, brush, pictureTex, matteTex=[], framebuffer, active=0;
const locations=new WeakMap(), imageCache=new Map();
const s=()=>state[current];
function report(message) {byId('issue').textContent=message;byId('issue').hidden=!message;}
function compile(type,source){
  const shader=gl.createShader(type);
  gl.shaderSource(shader,source);gl.compileShader(shader);
  if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(shader));
  return shader;
}
function program(fragment){
  const p=gl.createProgram(), v=compile(gl.VERTEX_SHADER,bundle.shaders['fullscreen.vert']), f=compile(gl.FRAGMENT_SHADER,fragment);
  gl.attachShader(p,v);gl.attachShader(p,f);gl.linkProgram(p);
  gl.deleteShader(v);gl.deleteShader(f);
  if(!gl.getProgramParameter(p,gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(p));
  const loc={};
  for(let i=0;i<gl.getProgramParameter(p,gl.ACTIVE_UNIFORMS);i++){const n=gl.getActiveUniform(p,i).name;loc[n]=gl.getUniformLocation(p,n);}
  locations.set(p,loc);return p;
}
function texture(){
  const t=gl.createTexture();gl.bindTexture(gl.TEXTURE_2D,t);
  for(const key of [gl.TEXTURE_WRAP_S,gl.TEXTURE_WRAP_T])gl.texParameteri(gl.TEXTURE_2D,key,gl.CLAMP_TO_EDGE);
  for(const key of [gl.TEXTURE_MIN_FILTER,gl.TEXTURE_MAG_FILTER])gl.texParameteri(gl.TEXTURE_2D,key,gl.LINEAR);
  return t;
}
function setPass(p, target=null){
  gl.bindFramebuffer(gl.FRAMEBUFFER,target ? framebuffer : null);
  if(target) gl.framebufferTexture2D(gl.FRAMEBUFFER,gl.COLOR_ATTACHMENT0,gl.TEXTURE_2D,target,0);
  gl.viewport(0,0,canvas.width,canvas.height);gl.useProgram(p);
  const u=locations.get(p);
  gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,pictureTex);gl.uniform1i(u.uPlate??null,0);
  gl.activeTexture(gl.TEXTURE1);gl.bindTexture(gl.TEXTURE_2D,matteTex[active]===target?null:matteTex[active]);gl.uniform1i(u.uMatte??null,1);
  gl.uniform2f(u.uSize??null,canvas.width,canvas.height);gl.uniform2fv(u.uLensCenter??null,s().center);
  gl.uniform1f(u.uLensRadius??null,s().radius);gl.uniform1i(u.uCustom??null,Number(!!s().custom));
  gl.uniform1f(u.uPhase??null,s().phase/100);
  configureStudy(u);
  return u;
}
function paint(a,b,ink,radius){
  const next=1-active, u=setPass(brush,matteTex[next]);
  gl.uniform2fv(u.uStart,a);gl.uniform2fv(u.uEnd,b);
  gl.uniform1f(u.uBrushSize,radius);gl.uniform1f(u.uInk,ink);
  gl.drawArrays(gl.TRIANGLES,0,3);active=next;
}
function rebuild(){
  if(!ready)return;
  active=0;const u=setPass(fieldSelections.get(current)||selection,matteTex[0]);
  gl.uniform1i(u.uScene??null,current);gl.uniform1i(u.uCustom??null,Number(!!s().custom));gl.drawArrays(gl.TRIANGLES,0,3);
  for(const line of s().strokes){
    let previous=line.points[0];
    for(const point of line.points){paint(previous,point,line.ink,line.radius);previous=point;}
  }
  draw();
}
function draw(view=mode){
  if(!ready)return;
  const u=setPass(view===4?donorViewProgram:programs[current]);
  gl.uniform1i(u.uView??null,view);gl.uniform1f(u.uWipe??null,split);
  gl.uniform1f(u.uPhase??null,s().phase/100);gl.uniform1f(u.uMix??null,s().mix/100);
  gl.drawArrays(gl.TRIANGLES,0,3);
}
async function decode(source){
  if(imageCache.has(source))return imageCache.get(source);
  const image=new Image();image.src=source;await image.decode();
  imageCache.set(source,image);return image;
}
async function loadScene(index){
  ready=false;pending=null;const token=++loadId;current=index;tool='view';mode=0;showGroup(sceneGroup(scenes[index]));sync();
  const scene=scenes[index],source=s().custom?.url||bundle.plates[scene.base||scene.id];
  const second=scene.donor?(s().donorOverride?.url||bundle.plates[scene.donor]):null;
  try{
    buildStudyPrograms(index);
    const [image,donorImage]=await Promise.all([decode(source),second?decode(second):null]);
    if(token!==loadId)return;
    const limit=Math.min(gl.getParameter(gl.MAX_TEXTURE_SIZE),4096);
    const [base,donorUpload]=await Promise.all([fitUpload(image,limit),donorImage?fitUpload(donorImage,limit):null]);
    if(token===loadId)loadInputs(base,donorUpload,scene);
    if(base!==image)base.close();if(donorUpload&&donorUpload!==donorImage)donorUpload.close();
    if(token!==loadId)return;
    gl.activeTexture(gl.TEXTURE1);
    for(const t of matteTex){gl.bindTexture(gl.TEXTURE_2D,t);gl.texImage2D(gl.TEXTURE_2D,0,gl.R8,canvas.width,canvas.height,0,gl.RED,gl.UNSIGNED_BYTE,null);}
    ready=true;report('');rebuild();sync();
  }catch(e){if(token===loadId)report('Unable to open this image. '+e.message);throw e;}
}
function chooseView(v){mode=v;if(v===1||v===2||v===4)tool='view';sync();draw();}
function chooseTool(t){
  tool=t;if(tool!=='view' && (mode===1||mode===2||mode===4))mode=0;
  sync();draw();
}
function sync(){
  const scene=scenes[current], settings=s();
  byId('name').textContent=scene.name;byId('category').textContent=scene.category;
  const customDescriptions=['Brush obsidian and branching gold seams onto your image.','Place a lensed accretion disk in your image, then adjust its size.','Paint angle-dependent cobalt and turquoise scales onto your image.'];
  byId('effectControls').hidden=!settings.custom;byId('effectChoice').value=current;
  byId('desc').textContent=(settings.custom&&customDescriptions[current])||scene.desc;byId('phaseLabel').textContent=scene.phase;
  byId('strength').value=settings.mix;byId('phase').value=settings.phase;
  byId('mixval').textContent=settings.mix+'%';byId('phaseval').textContent=settings.phase+'%';
  byId('size').textContent=canvas.width+' × '+canvas.height;
  byId('sourceLabel').textContent=(settings.custom?settings.custom.name:'Seedream 5.5 original')+' · Local WebGL2 edit';
  document.querySelectorAll('[data-view]').forEach(el=>el.setAttribute('aria-pressed',+el.dataset.view===mode));
  document.querySelectorAll('[data-tool]').forEach(el=>el.setAttribute('aria-pressed',el.dataset.tool===tool));
  document.querySelectorAll('[data-scene]').forEach(el=>el.setAttribute('aria-pressed',+el.dataset.scene===current && !settings.custom));
  byId('place').hidden=current!==1;
  byId('brushControls').hidden=tool!=='add'&&tool!=='erase';
  byId('lensControls').hidden=tool!=='place';byId('lensRadius').value=settings.radius*100;
  byId('lensval').textContent=(settings.radius*100).toFixed(1)+'%';
  byId('undo').disabled=!settings.strokes.length;
  byId('wipeline').hidden=mode!==2;byId('wipeControl').hidden=mode!==2;
  positionWipe();byId('wipe').value=split*100;
  byId('cursor').hidden=true;
  canvas.style.cursor=mode===2?'ew-resize':(tool==='place'||tool==='position')?'crosshair':tool==='view'?'default':'none';
  byId('hint').textContent=tool==='place'?'Click the image to set the lens center.':tool==='add'||tool==='erase'?'Drag on the image. Matte shows the exact selection.':mode===2?'Drag across the image to compare.':settings.custom&&current!==1?'Choose Paint and brush over the subject.':'Paint or erase to refine the selected area.';
  syncStudy(scene,settings);
}
function positionWipe(){
  if(mode!==2)return;
  const frame=byId('picture').getBoundingClientRect(), r=visibleBounds(), line=byId('wipeline');
  line.style.left=(r.left-frame.left+split*r.width-1)+'px';
  line.style.top=(r.top-frame.top-1)+'px';line.style.height=r.height+'px';
}
window.addEventListener('resize',positionWipe);
function uvAt(e){
  const r=visibleBounds();
  return [Math.max(0,Math.min(1,(e.clientX-r.left)/r.width)),Math.max(0,Math.min(1,(e.clientY-r.top)/r.height))];
}
function visibleBounds(){
  const r=canvas.getBoundingClientRect(), scale=Math.min(r.width/canvas.width,r.height/canvas.height);
  const width=canvas.width*scale,height=canvas.height*scale;
  return {left:r.left+(r.width-width)/2,top:r.top+(r.height-height)/2,width,height};
}
function showBrush(e){
  if(tool!=='erase'&&tool!=='add')return;
  const c=byId('cursor'), diameter=2*brushRadius*visibleBounds().height;
  c.hidden=false;c.style.width=c.style.height=diameter+'px';c.style.left=e.clientX+'px';c.style.top=e.clientY+'px';
}
function setSplit(x){split=x;sync();draw();}
function startStroke(e){
  if(!ready||e.button!==0)return;
  const pt=uvAt(e);canvas.setPointerCapture(e.pointerId);
  if(mode===2){setSplit(pt[0]);return;}
  if(tool==='position'){const z=scenes[current].zone;s().shift=[pt[0]-z[0],pt[1]-z[1]];rebuild();return;}
  if(tool==='place'){s().center=pt;rebuild();return;}
  if(tool==='view')return;
  pending={points:[pt],ink:tool==='add'?1:0,radius:brushRadius};
  s().strokes.push(pending);paint(pt,pt,pending.ink,pending.radius);draw();byId('undo').disabled=false;
}
function moveStroke(e){
  showBrush(e);if(!ready||!canvas.hasPointerCapture(e.pointerId))return;
  const pt=uvAt(e);
  if(mode===2){setSplit(pt[0]);return;}
  if(!pending)return;
  const last=pending.points[pending.points.length-1];
  pending.points.push(pt);paint(last,pt,pending.ink,pending.radius);draw();
}
function wire(){
  for(const [i,entry] of scenes.entries()){
    const scene=scenes[i];const card=document.createElement('button');card.className='card';card.dataset.scene=i;card.dataset.groupType=sceneGroup(scene);
    const img=new Image();img.src=bundle.thumbs[scene.base||scene.id];img.alt='';
    const box=document.createElement('div'),name=document.createElement('strong'),mat=document.createElement('small');
    name.textContent=scene.name;mat.textContent=scene.material;box.append(name,mat);card.append(img,box);byId('cards').append(card);
    card.onclick=()=>{state=studies;loadScene(i);};
    if(scene.base){const option=document.createElement('option');option.value=i;option.textContent=scene.name;byId('effectChoice').append(option);}
  }
  document.querySelectorAll('[data-view]').forEach(el=>el.onclick=()=>chooseView(+el.dataset.view));
  document.querySelectorAll('[data-tool]').forEach(el=>el.onclick=()=>chooseTool(el.dataset.tool));
  byId('strength').oninput=e=>{s().mix=+e.target.value;sync();draw();};
  byId('phase').oninput=e=>{s().phase=+e.target.value;sync();if(scenes[current].base)rebuild();else draw();};
  byId('radius').oninput=e=>{brushRadius=+e.target.value/100;byId('radiusval').textContent=e.target.value+'%';};
  byId('lensRadius').oninput=e=>{s().radius=+e.target.value/100;sync();rebuild();};
  byId('wipe').oninput=e=>setSplit(+e.target.value/100);
  byId('undo').onclick=()=>{s().strokes.pop();rebuild();sync();};
  byId('reset').onclick=()=>{s().strokes=[];s().center=[.4999,.4777];s().radius=.13;s().shift=[0,0];s().scale=1;rebuild();sync();};
  byId('effectChoice').onchange=async e=>{await loadScene(+e.target.value);chooseTool(scenes[current].base?'position':current===1?'place':'add');};
  byId('returnImage').onclick=()=>{state=userStates;loadScene(current);};
  byId('file').onchange=async e=>{
    const file=e.target.files[0];if(!file)return;e.target.value='';
    const url=URL.createObjectURL(file);
    try{await decode(url);}catch(err){URL.revokeObjectURL(url);report('This image format could not be opened. Try PNG, JPEG or WebP.');return;}
    if(userStates){userStates.forEach(clearOverride);const old=userStates[0].custom.url;imageCache.delete(old);URL.revokeObjectURL(old);}
    userStates=sceneStates({url,name:file.name});state=userStates;byId('returnImage').hidden=false;
    await loadScene(current);chooseTool(scenes[current].base?'position':current===1?'place':'add');
  };
  byId('export').onclick=()=>{if(!ready)return;const filename='afterglass-'+scenes[current].id+'.png';draw(0);canvas.toBlob(blob=>{
    if(!blob){report('PNG export failed.');return;}
    const url=URL.createObjectURL(blob),a=document.createElement('a');a.href=url;a.download=filename;a.click();setTimeout(()=>URL.revokeObjectURL(url),3000);
  },'image/png');draw();};
  canvas.onpointerdown=startStroke;canvas.onpointermove=moveStroke;
  canvas.onpointerup=canvas.onpointercancel=canvas.onlostpointercapture=()=>{pending=null;};
  canvas.onpointerleave=()=>byId('cursor').hidden=true;
}
async function init(){
  if(!gl){report('This editor needs WebGL2. Enable graphics acceleration or open it in another browser.');return;}
  gl.disable(gl.DITHER);gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL,gl.NONE);
  gl.bindVertexArray(gl.createVertexArray());
  const source=bundle.shaders,common=source['common.glsl'];
  donorViewProgram=program(common+source['fieldwork-host.glsl']+`
    void main(){vec2 dimensions=uDonorSize*min(uSize.x/uDonorSize.x,uSize.y/uDonorSize.y);
    vec2 uv=(vUV-0.5)*uSize/dimensions+0.5;
    bool inside=all(greaterThanEqual(uv,vec2(0)))&&all(lessThanEqual(uv,vec2(1)));
    vec4 d=texture(uDonor,uv);
    outputColor=vec4(inside?mix(vec3(.08),d.rgb,d.a):vec3(.035),1.0);}`);
  selection=program(common+source['selection.glsl']);brush=program(common+source['brush.glsl']);
  pictureTex=texture();matteTex=[texture(),texture()];donorTex=texture();bustTex=texture();
  for(const tex of [donorTex,bustTex]){
    gl.bindTexture(gl.TEXTURE_2D,tex);gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA8,1,1,0,gl.RGBA,gl.UNSIGNED_BYTE,new Uint8Array([0,0,0,255]));
  }framebuffer=gl.createFramebuffer();
  wire();wireFieldwork();const id=location.hash.slice(1)||'stormfigure';await loadScene(Math.max(0,scenes.findIndex(scene=>scene.id===id)));
}
window.afterglassReady=init().catch(e=>{report('The shader could not start. '+e.message);throw e;});
