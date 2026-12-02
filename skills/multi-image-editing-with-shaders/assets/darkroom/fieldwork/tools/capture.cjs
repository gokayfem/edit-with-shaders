// Capture genuine GPU frames and exercise the same decoder, texture units,
// selection pass and compositor used by the offline editor.
const fs=require('node:fs'),path=require('node:path'),{pathToFileURL}=require('node:url');
const {chromium}=require(process.env.PLAYWRIGHT_CORE||'playwright-core');
const lab=path.resolve(__dirname,'..'),root=path.dirname(lab),temp=process.argv[2];
const ids=process.argv.slice(3),catalog=JSON.parse(fs.readFileSync(path.join(lab,'catalog.json')));
if(!temp)throw Error('Supply a temporary capture directory.');
fs.mkdirSync(temp,{recursive:true});
fs.mkdirSync(path.join(lab,'edits'),{recursive:true});
async function run(){
 const browser=await chromium.launch({executablePath:process.env.BROWSER_PATH||(process.platform==='darwin'?'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome':undefined),args:process.platform==='darwin'?['--use-angle=metal']:[]});
 try{
 const page=await browser.newPage({viewport:{width:1480,height:1000}});
 const external=[],errors=[];page.on('request',r=>{if(/^https?:/.test(r.url()))external.push(r.url())});page.on('pageerror',e=>errors.push(e.message));
 const url=pathToFileURL(path.join(root,'Afterglass.html')).href;
 await page.goto(url+'#'+(ids[0]||'stormfigure'));await page.evaluate(()=>window.afterglassReady);
 for(const scene of catalog.filter(x=>!ids.length||ids.includes(x.id))){
   await page.evaluate(id=>loadScene(scenes.findIndex(x=>x.id===id)),scene.id);
   const save=async (kind,dest)=>{
     const data=await page.evaluate(v=>{draw(v);return canvas.toDataURL('image/png').split(',')[1]},kind);
     fs.writeFileSync(dest,Buffer.from(data,'base64'));
   };
   const scratch=key=>path.join(temp,scene.id+'-'+key+'.png');
   await save(0,path.join(lab,'edits',scene.id+'.png'));await save(3,scratch('mask'));await save(1,scratch('base'));
   await page.evaluate(()=>{s().mix=0;});await save(0,scratch('zero'));await page.evaluate(()=>{s().mix=100;s().phase=12;rebuild();});await save(0,scratch('parameter'));
   await page.evaluate(async id=>{
     s().phase=scenes[current].initial;rebuild();
     // Change only the bound donor photograph; preserve mattes, projection,
     // geometry and calibration. Even one-image scenes get the alternate binding.
     const name=id==='nightpassage'?'forest':'aurora';
     const im=await decode(bundle.plates[name]);
     gl.activeTexture(gl.TEXTURE2);gl.bindTexture(gl.TEXTURE_2D,donorTex);
     gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA8,gl.RGBA,gl.UNSIGNED_BYTE,im);
     rebuild();
   },scene.id);
   await save(0,scratch('swapped'));await save(3,scratch('swapped-matte'));
   const error=await page.evaluate(()=>gl.getError());
   if(error)throw Error(scene.id+' GPU error '+error);
   console.log(scene.id,'captured and source-swapped');
 }
 if(external.length||errors.length)throw Error(JSON.stringify({errors,external}));
 }finally{await browser.close();}
}
run().catch(e=>{console.error(e);process.exitCode=1});
