// Second-image storage and the geometry measured on the new plates.
const panelIdentity=[1,0,0,0,1,0,0,0,1];
const sceneGroup=scene=>scene.donor?'multi':scene.base?'single':'original';
let group='multi',donorTex,bustTex,donorViewProgram,bustReady=false,donorWidth=1,donorHeight=1;
const fieldSelections=new Map();
function buildStudyPrograms(index){
  if(programs[index])return;
  const scene=scenes[index],files=bundle.shaders,common=files['common.glsl'];
  const source=common+(scene.base?files['fieldwork-host.glsl']:'')+files[scene.id+'.glsl'];
  programs[index]=program(source+files['composite.glsl']);
  if(scene.base){
    const guard=bundle.guards[scene.id]||'float plateBoundary(vec2 uv){return 1.0;}';
    fieldSelections.set(index,program(source+guard+'\nvoid main(){float a=clamp(selection(vUV),0.0,1.0)*plateBoundary(vUV);outputColor=vec4(vec3(a),1.0);}\n'));
  }
}
function configureStudy(u){
  const scene=scenes[current],set=s(),z=scene.zone||[.5,.5,.5,.5];
  gl.uniform4f(u.uZone??null,z[0]+set.shift[0],z[1]+set.shift[1],z[2]*set.scale,z[3]*set.scale);
  gl.uniformMatrix3fv(u.uPanelMap??null,false,scene.panel||panelIdentity);
  gl.uniform2fv(u.uShift??null,set.shift);gl.uniform1f(u.uScale??null,set.scale);
  gl.uniform2f(u.uDonorSize??null,donorWidth,donorHeight);
  gl.uniform1i(u.uNativeBust??null,Number(!set.donorOverride));
  gl.activeTexture(gl.TEXTURE2);gl.bindTexture(gl.TEXTURE_2D,donorTex);gl.uniform1i(u.uDonor??null,2);
  gl.activeTexture(gl.TEXTURE3);gl.bindTexture(gl.TEXTURE_2D,bustTex);gl.uniform1i(u.uBustMatte??null,3);
}
function makeBustMatte(){
  if(bustReady)return;
  gl.activeTexture(gl.TEXTURE3);gl.bindTexture(gl.TEXTURE_2D,bustTex);
  gl.texImage2D(gl.TEXTURE_2D,0,gl.R8,donorWidth,donorHeight,0,gl.RED,gl.UNSIGNED_BYTE,null);
  gl.bindFramebuffer(gl.FRAMEBUFFER,framebuffer);
  gl.framebufferTexture2D(gl.FRAMEBUFFER,gl.COLOR_ATTACHMENT0,gl.TEXTURE_2D,bustTex,0);
  gl.viewport(0,0,donorWidth,donorHeight);gl.useProgram(selection);
  const u=locations.get(selection);
  gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,donorTex);
  gl.uniform1i(u.uPlate,0);gl.uniform1i(u.uScene,0);gl.uniform1i(u.uCustom,0);
  gl.drawArrays(gl.TRIANGLES,0,3);bustReady=true;
}
async function fitUpload(image,limit){
  const k=Math.min(1,limit/Math.max(image.width,image.height));
  if(k===1)return image;
  return createImageBitmap(image,{resizeWidth:Math.max(1,Math.round(image.width*k)),resizeHeight:Math.max(1,Math.round(image.height*k)),resizeQuality:'high'});
}
function loadInputs(base,second,scene){
  canvas.width=base.width;canvas.height=base.height;
  gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,pictureTex);
  gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA8,gl.RGBA,gl.UNSIGNED_BYTE,base);
  if(second){
    donorWidth=second.width;donorHeight=second.height;
    gl.activeTexture(gl.TEXTURE2);gl.bindTexture(gl.TEXTURE_2D,donorTex);
    gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA8,gl.RGBA,gl.UNSIGNED_BYTE,second);
    if(scene.id==='stormfigure'&&!s().donorOverride)makeBustMatte();
  }
}
function showGroup(value){
  group=value;
  document.querySelectorAll('[data-group]').forEach(el=>el.setAttribute('aria-pressed',el.dataset.group===group));
  document.querySelectorAll('[data-group-type]').forEach(el=>el.hidden=el.dataset.groupType!==group);
}
const inputNames={storm:'Lightning',reliquary:'Marble bust',rime:'Sleeper car',aurora:'Aurora',visor:'Helmet',fault:'Volcano',profile:'Portrait',forest:'Forest',paper:'Paper',fern:'Fern'};
function syncStudy(scene,settings){
  byId('donorView').hidden=!scene.donor;byId('inputPair').hidden=!scene.donor;
  byId('baseView').textContent=scene.donor?'Base':'Original';
  byId('position').hidden=!scene.base;byId('zoneControls').hidden=tool!=='position';
  byId('zoneScale').value=Math.round(settings.scale*100);byId('scaleOut').textContent=byId('zoneScale').value+'%';
  if(tool==='position')byId('hint').textContent='Click to reposition the study. Scale changes its footprint.';
  if(scene.donor){
    byId('baseThumb').src=settings.custom?.url||bundle.thumbs[scene.base];
    byId('donorThumb').src=settings.donorOverride?.url||bundle.thumbs[scene.donor];
    byId('baseName').textContent=settings.custom?.name||inputNames[scene.base];
    byId('donorName').textContent=settings.donorOverride?.name||inputNames[scene.donor];
    byId('restoreDonor').hidden=!settings.donorOverride;
    if(scene.id==='stormfigure'&&tool==='view'&&mode!==2)byId('hint').textContent='Use Position to move the bust. Replace B accepts a transparent cutout.';
  }
}
function clearOverride(set){
  if(!set.donorOverride)return;
  const url=set.donorOverride.url;imageCache.delete(url);URL.revokeObjectURL(url);set.donorOverride=null;
}
function wireFieldwork(){
  document.querySelectorAll('[data-group]').forEach(el=>el.onclick=()=>showGroup(el.dataset.group));
  byId('zoneScale').oninput=e=>{s().scale=Number(e.target.value)/100;rebuild();sync();};
  byId('restoreDonor').onclick=()=>{clearOverride(s());loadScene(current);};
  byId('donorFile').onchange=async e=>{
    const file=e.target.files[0];e.target.value='';if(!file)return;
    const sceneIndex=current,set=s(),url=URL.createObjectURL(file);
    try{await decode(url);}catch(err){URL.revokeObjectURL(url);report('Choose a PNG, JPEG or WebP image.');return;}
    clearOverride(set);set.donorOverride={url,name:file.name};
    if(current===sceneIndex&&s()===set)await loadScene(current);
  };
}
