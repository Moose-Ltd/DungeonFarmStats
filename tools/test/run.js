// node run.js test [name part] | node run.js shots <outdir> [names]
// Runs the addon's real files in a browser against a mock of the game. livenow.lua (the owner's saved runs, used by
// the import tests) and assets (pictures and a font from the game client) are kept out of git and out of the release.
const http=require('http'),fs=require('fs'),path=require('path');
const {chromium}=require('C:/Code/wowaddons/opulenceguild.com/node_modules/playwright');
const here=__dirname,root=path.join(here,'assets'),addon=process.env.DFS_SRC||path.join(here,'../..'),mode=process.argv[2];
const spec=require(mode==='test'?'./tests.js':'./scenes.js');
const FILES=['Data', 'Dungeons/BlackrockDepths', 'Dungeons/ZulFarrak', 'Dungeons/Maraudon', 'Record', 'Stats', 'Widgets', 'Views', 'Window', 'Hud', 'Import'];
(async()=>{
 const types={'.html':'text/html','.js':'text/javascript','.json':'application/json','.png':'image/png'};
 const local={'index.html':1,'mock.lua':1,'ext.lua':1,'sim.lua':1,'livenow.lua':1};
 const srv=http.createServer((q,r)=>{const u=decodeURIComponent(q.url.slice(1));const f=local[u]?path.join(here,u):u==='atlas.json'||u==='items.json'?path.join(here,'assets',u):path.join(root,u);fs.readFile(f,(e,b)=>{if(e){r.statusCode=404;return r.end()}r.setHeader('content-type',types[path.extname(f)]||'application/octet-stream');r.end(b)})}).listen(0,'127.0.0.1');
 await new Promise(r=>srv.on('listening',r));const url='http://127.0.0.1:'+srv.address().port+'/index.html';
 const SRC=Object.fromEntries(FILES.map(f=>[f,fs.readFileSync(addon+'/'+f+'.lua','utf8')]));
 const tga=f=>{const b=fs.readFileSync(f),w=b.readUInt16LE(12),h=b.readUInt16LE(14),px=[];for(let y=h-1;y>=0;y--)for(let x=0;x<w;x++){const o=18+(y*w+x)*4;px.push(b[o+2],b[o+1],b[o],b[o+3])}return{w,h,px}};
 const ART=Object.fromEntries(fs.readdirSync(addon+'/Art').map(f=>['interface/addons/dungeonfarmstats/art/'+f.replace('.tga',''),tga(addon+'/Art/'+f)]));
 const art=Object.fromEntries(fs.readdirSync(root+'/img').map(f=>[f.replace('.png',''),+f.replace('.png','')]));
 const b=await chromium.launch();let bad=0,ok=0;const want=mode==='shots'?(process.argv[4]||'').split(',').filter(Boolean):null,part=mode==='test'&&process.argv[3];
 for(const[name,body]of Object.entries(spec)){if(want&&want.length&&!want.includes(name)||part&&!name.includes(part))continue;
  const p=await b.newPage({viewport:{width:2280,height:1380}});p.on('pageerror',e=>{bad++;console.log(name,'PAGE ERROR',e.message)});
  await p.goto(url);await p.evaluate(([a,t])=>{own(t);return boot(['mock.lua','ext.lua','sim.lua','livenow.lua'],a)},[art,ART]);
  const r=await p.evaluate(([body,shots,SRC])=>{try{lua(src_mock_lua);lua(src_ext_lua);window.SRC=SRC;lua(src_sim_lua);lua(src_livenow_lua);lua(body);
    if(shots)lua('for i = 1, 60 do Tick(0.02) end DrawList()');return lua('local t = {} for k in pairs(TRUNCATED or {}) do t[#t+1] = k end return "ok " .. table.concat(t, " / ")')}catch(e){return 'LUA '+(e&&e.message||e)}},[body,mode==='shots',SRC]);
  if(!r.startsWith('ok')){bad++;console.log('FAIL',name,'\n    ',r)}else{ok++;if(mode==='test')console.log('pass',name+(r==='ok '?'':'  [cut short: '+r.slice(3)+']'));else if(r!=='ok ')console.log(name,'cut short:',r.slice(3))}
  if(mode==='shots')await p.locator('#c').screenshot({path:process.argv[3]+'/'+name+'.png'});await p.close()}
 await b.close();srv.close();console.log(ok,'ok',bad,'bad')})();
