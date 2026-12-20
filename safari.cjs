// Serve only this test export. No project or parent directories are exposed.
const http=require('node:http'), fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const root=fs.existsSync(path.join(__dirname,'index.wasm'))?__dirname:path.join(__dirname,'mobile','build','web');
const types={'.html':'text/html; charset=utf-8','.wasm':'application/wasm','.js':'application/javascript','.png':'image/png','.pck':'application/octet-stream'};
const local=process.argv.includes('--local');
const prefix=local?'/':'/'+require('node:crypto').randomBytes(12).toString('hex')+'/';
const files=new Set(fs.readdirSync(root).filter(n=>/^index[.][a-z.]+$/.test(n)&&types[path.extname(n)]));
if(!files.has('index.html'))throw Error("Export Web to mobile/build/web first");
const server=http.createServer((req,res)=>{
 const url=req.url.split('?')[0], file=url.slice(prefix.length)||'index.html';
 if(!url.startsWith(prefix)||!files.has(file)||!['GET','HEAD'].includes(req.method)){res.writeHead(404);res.end();return}
 const src=path.join(root,file);
 res.writeHead(200,{'Content-Type':types[path.extname(file)],'Content-Length':fs.statSync(src).size,'Cache-Control':'no-store','X-Content-Type-Options':'nosniff'});
 if(req.method==='HEAD')res.end();else fs.createReadStream(src).pipe(res)
});
server.listen(8798,local?'127.0.0.1':'0.0.0.0',()=>{
 console.log('Grill Boxing   |   Safari   |   Wi-Fi');
 for(const item of Object.values(os.networkInterfaces()).flat()){
  if(item.family==='IPv4'&&(local?item.internal:/^(192\.168\.|10\.|172\.(1[6-9]|2\d|3[01])\.)/.test(item.address)))console.log('http://'+item.address+':8798'+prefix)
 }
 console.log('Ctrl+C to stop')
});
module.exports=server;