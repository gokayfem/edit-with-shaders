const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),{pathToFileURL}=require('node:url');
const {chromium}=require(process.env.PLAYWRIGHT_CORE||'playwright-core');
const lab=path.resolve(__dirname,'..'),root=path.dirname(lab),out=process.argv[2];
if(!out)throw Error('Supply a scratch folder.');
fs.mkdirSync(out,{recursive:true});
async function run(){
 const browser=await chromium.launch({executablePath:process.env.BROWSER_PATH||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',args:process.platform==='darwin'?['--use-angle=metal']:[]});
 try{
 const page=await browser.newPage({viewport:{width:1440,height:900}});
 const errors=[],network=[];page.on('pageerror',e=>errors.push(e.message));page.on('request',r=>{if(/^https?:/.test(r.url()))network.push(r.url())});
 await page.goto(pathToFileURL(path.join(root,'Afterglass.html')).href);await page.evaluate(()=>window.afterglassReady);
 // Make a non-square transparent replacement from the first edition's real
 // shader output and matte. This is a test fixture, separate from all edits.
 const cutout=await page.evaluate(async()=>{
   await loadScene(scenes.findIndex(x=>x.id==='reliquary'));
   const temp=document.createElement('canvas');temp.width=495;temp.height=670;
   const ctx=temp.getContext('2d',{willReadFrequently:true});
   const read=view=>{draw(view);ctx.drawImage(canvas,695,74,685,928,0,0,495,670);return ctx.getImageData(0,0,495,670);};
   const color=read(0),mask=read(3);
   for(let i=0;i<color.data.length;i+=4)color.data[i+3]=mask.data[i];
   ctx.putImageData(color,0,0);
   await loadScene(scenes.findIndex(x=>x.id==='stormfigure'));
   return temp.toDataURL().split(',')[1];
 });
 fs.writeFileSync(path.join(out,'rgba-bust.png'),Buffer.from(cutout,'base64'));
 const pixels=async()=>await page.evaluate(async()=>{
   const rgba=new Uint8Array(canvas.width*canvas.height*4);gl.bindFramebuffer(gl.FRAMEBUFFER,null);
   gl.readPixels(0,0,canvas.width,canvas.height,gl.RGBA,gl.UNSIGNED_BYTE,rgba);
   return Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',rgba))).join('-');
 });
 const select=async(group,id)=>{
   await page.locator('[data-group="'+group+'"]').click();
   const index=await page.evaluate(n=>scenes.findIndex(s=>s.id===n),id);
   await page.locator('[data-scene="'+index+'"]').click();
   await page.waitForFunction(i=>ready&&current===i,index);
 };
 assert.equal(await page.locator('#name').innerText(),'Storm Figure');
 assert.equal(await page.locator('.card:visible').count(),5);
 const storm=await pixels();await page.screenshot({path:path.join(out,'editor-desktop.jpg'),type:'jpeg',quality:85});
 await page.locator('#baseView').click();const original=await pixels();assert.notEqual(storm,original);
 await page.locator('#donorView').click();const d=await pixels();assert.notEqual(d,original);assert.notEqual(d,storm);
 const dl=page.waitForEvent('download');await page.locator('#export').click();const download=await dl;
 assert.equal(download.suggestedFilename(),'afterglass-stormfigure.png');await download.saveAs(path.join(out,'actual-export.png'));
 await page.locator('[data-view="2"]').click();await page.locator('#wipe').fill('0');assert.equal(await pixels(),storm);
 await page.locator('#wipe').fill('100');assert.equal(await pixels(),original);
 await page.locator('[data-tool="position"]').click();const rect=await page.locator('#canvas').boundingBox();
 await page.mouse.click(rect.x+.64*rect.width,rect.y+.52*rect.height);assert.notEqual(await pixels(),storm);
 await page.locator('#reset').click();assert.equal(await pixels(),storm);
 await page.locator('[data-tool="erase"]').click();await page.mouse.click(rect.x+.52*rect.width,rect.y+.53*rect.height);assert.notEqual(await pixels(),storm);
 await page.locator('#undo').click();assert.equal(await pixels(),storm);
 await page.locator('#donorFile').setInputFiles(path.join(out,'rgba-bust.png'));
 await page.waitForFunction(()=>ready&&s().donorOverride?.name==='rgba-bust.png');
 assert.notEqual(await pixels(),storm);await page.locator('#restoreDonor').click();
 await page.waitForFunction(()=>ready&&!s().donorOverride);assert.equal(await pixels(),storm);
 await select('multi','nightpassage');const night=await pixels();
 await page.locator('#donorFile').setInputFiles(path.join(lab,'originals','forest.png'));
 await page.waitForFunction(()=>ready&&s().donorOverride?.name==='forest.png');assert.notEqual(await pixels(),night);
 await page.locator('#restoreDonor').click();await page.waitForFunction(()=>ready&&!s().donorOverride);assert.equal(await pixels(),night);
 await select('single','aperture');assert.equal(await page.locator('.card:visible').count(),5);assert(await page.locator('#donorView').isHidden());
 await select('original','reliquary');assert.equal(await page.locator('.card:visible').count(),3);assert(await page.locator('#inputPair').isHidden());
 await page.locator('#file').setInputFiles(path.join(out,'rgba-bust.png'));await page.waitForFunction(()=>ready&&!!s().custom);
 await page.locator('#effectChoice').selectOption({label:'Night Passage'});await page.waitForFunction(()=>ready&&scenes[current].id==='nightpassage');
 assert(await page.locator('#inputPair').isVisible());
 await page.setViewportSize({width:390,height:844});await select('multi','stormfigure');
 assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));await page.screenshot({path:path.join(out,'editor-mobile.jpg'),type:'jpeg',fullPage:true});
 assert.deepEqual(errors,[]);assert.deepEqual(network,[]);
 console.log('Passed source A/B inspection, 5/5/3 studies, PNG export, wipe endpoints, reposition, reset, brush, undo, transparent donor, photographic donor, restore, custom base, original studies, mobile width and offline operation.');
 }finally{await browser.close();}
}
run().catch(e=>{console.error(e);process.exitCode=1;});
