// Render the existing v13 mesh directly through native Canvas, without a browser.
const fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const root=path.resolve(__dirname,'..');
const deps=process.env.SMARTIFY_NODE_MODULES||path.join(os.homedir(),'.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules');
const {createCanvas}=require(path.join(deps,'@napi-rs/canvas'));
const B=require(path.resolve(root,'../../demos/iphone-demo/bracelet.js'));
const assets=path.join(root,'Resources/Assets.xcassets');
function writeAsset(name,png,contents){const dir=path.join(assets,name);fs.mkdirSync(dir,{recursive:true});fs.writeFileSync(path.join(dir,'image.png'),png);fs.writeFileSync(path.join(dir,'Contents.json'),JSON.stringify({...contents,info:{version:1,author:'xcode'}},null,2));}
const hero=createCanvas(1050,720),ctx=hero.getContext('2d');
ctx.scale(3,3);B.renderFrame(ctx,350,240,B.normalizeView(),{scene:'night'});
writeAsset('BraceletHero.imageset',hero.toBuffer('image/png'),{images:[{filename:'image.png',idiom:'universal',scale:'3x'}]});
const icon=createCanvas(1024,1024),i=icon.getContext('2d');i.fillStyle='#0c0e12';i.fillRect(0,0,1024,1024);
i.save();i.scale(1024/350,1024/350);B.renderFrame(i,350,350,B.normalizeView(),{scene:'night'});i.restore();
// renderFrame clears its surface. Composite the icon background after drawing the mesh.
i.globalCompositeOperation='destination-over';i.fillStyle='#0c0e12';i.fillRect(0,0,1024,1024);i.globalCompositeOperation='source-over';
writeAsset('AppIcon.appiconset',icon.toBuffer('image/png'),{images:[{filename:'image.png',idiom:'universal',platform:'ios',size:'1024x1024'}]});
fs.writeFileSync(path.join(assets,'Contents.json'),JSON.stringify({info:{author:'xcode',version:1}}));
console.log('Rendered existing screenless mesh as native hero and app icon.');
