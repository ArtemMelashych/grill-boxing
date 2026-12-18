process.chdir(__dirname);
const fs=require('fs'),read=n=>fs.readFileSync(n,'utf8');
const images=['stands.png','atlas.jpg','materials.png'].map(f=>'data:image/'+(f.endsWith('png')?'png':'jpeg')+';base64,'+fs.readFileSync(f).toString('base64'));
const main='(()=>{const T={};(function(exports){'+read(require.resolve('three'))+'\n})(T);(async()=>{const sourceMeshes='+read('meshes.json')+';const images='+JSON.stringify(images)+';\n'+['physics.js','detail.js','winter.js','potato.js','limbs.js','arena.js','touch.js','match.js'].map(read).join('\n')+'\n})().catch(e=>{console.error(e);document.querySelector("#load").textContent=e.message})})();';
const engine=read('node_modules/phaser/dist/phaser.min.js');
const voices=require('./lines.json');
for(const [key,lines] of Object.entries(voices))voices[key]=lines.map((_,i)=>{
 const b=fs.readFileSync('commentary/'+key+'-'+i+'.wav');
 if(b.readUInt32LE(24)!==22050||b.readUInt16LE(22)!==1||b.readUInt16LE(34)!==16)throw Error(key);
 const offset=b.indexOf('data')+8;
 let lo=offset,hi=b.length-2,peak=0;
 while(lo<hi&&Math.abs(b.readInt16LE(lo))<100)lo+=2;
 while(hi>lo&&Math.abs(b.readInt16LE(hi))<100)hi-=2;
 if(hi-lo<8000)throw Error(key);
 lo=Math.max(offset,lo-1400);hi=Math.min(b.length,hi+2800);
 for(let j=lo;j<hi;j+=2)peak=Math.max(peak,Math.abs(b.readInt16LE(j)));
 for(let j=lo;j<hi;j+=2)b.writeInt16LE(Math.round(b.readInt16LE(j)*28000/peak),j);
 return b.subarray(lo,hi).toString('base64')
});
const js=engine+';\n'+require('esbuild').transformSync(main.replace('const pads=', ()=>'const voices='+JSON.stringify(voices)+';'+read('commentator.js')+';const pads='),{minify:true,legalComments:'inline'}).code;
fs.writeFileSync('../index.html',read('index.html').replace('</style>',read('touch.css')+'</style>')+'<script>'+js.replaceAll('</script','<\\/script')+'</script><!--'+read('node_modules/three/LICENSE')+'--></html>');
