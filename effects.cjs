// Render the original Web Audio envelopes into native mono PCM.
const fs=require("fs"),rate=22050;
fs.mkdirSync("mobile/fx",{recursive:true});
let seed=1912;
const rand=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296);
function wav(key,d,sample){
 const n=Math.floor(rate*d),b=Buffer.alloc(44+2*n);
 b.write("RIFF");b.writeUInt32LE(36+n*2,4);b.write("WAVEfmt ",8);b.writeUInt32LE(16,16);
 b.writeUInt16LE(1,20);b.writeUInt16LE(1,22);b.writeUInt32LE(rate,24);b.writeUInt32LE(rate*2,28);
 b.writeUInt16LE(2,32);b.writeUInt16LE(16,34);b.write("data",36);b.writeUInt32LE(n*2,40);
 for(let i=0;i<n;i++)b.writeInt16LE(30000*Math.tanh(sample(i/rate,i/n)),44+i*2);
 fs.writeFileSync("mobile/fx/"+key+".wav",b)
}
function effect(key,...notes){
 wav(key,Math.max(...notes.map(n=>n[2]+(n[4]||0))),t=>notes.reduce((sum,n)=>{
  const [a,z,d,v,delay=0]=n,x=t-delay;
  if(x<0||x>d)return sum;
  const f=a*Math.pow(z/a,x/d);
  n.phase=(n.phase||0)+(a?2*Math.PI*f/rate:0);
  n.noise=(n.noise||0)+(rand()*2-1-(n.noise||0))*(1-Math.exp(-6.28*z/rate));
  return sum+(a?Math.sin(n.phase):n.noise)*(x<.006?x/.006:Math.pow(.0001/v,(x-.006)/(d-.006)))*v
 },0))
}
effect("gong",...[[535,.23],[809,.123],[1230,.09],[1620,.05],[2185,.025]].map(([f,v])=>[f,f*.996,2.1,v]),[0,3200,.12,.43]);
effect("beep",[520,510,.17,.22]);effect("rope",[142,54,.36,.15]);effect("swing",[0,1100,.22,.145,.05]);
effect("step",[0,370,.078,.115]);effect("block",[0,1250,.19,.52],[224,85,.142,.16]);
effect("clear",[0,1480,.37,.31]);effect("land",[117,29,.57,.84],[0,480,.46,.74]);
for(const h of [0,1])effect(h?"power":"hit",[0,h?2200:3600,.154,.75],[h?132:181,43,.245,.47],[0,940,.29,.26,.038]);
let bands=[290,539,788,1037].map(f=>[2*Math.sin(Math.PI*f/rate),0,0]);
wav("crowd",3,()=>bands.reduce((s,b)=>{b[1]+=b[0]*b[2];b[2]+=b[0]*(rand()*2-1-b[1]-.65*b[2]);return s+b[2]*.36},0));
for(const [k,pitch] of [261,313,226].entries())for(const h of [0,1,2]){
 let cycle=0,filters=[[h?730:550,330,4,1.9],[1210,878,6,1.26],[2430,2160,8,.53]];
 wav('grunt'+k+h,[.28,.42,.73][h],(t,u)=>{
  cycle=(cycle+pitch*(1.15+.22*Math.sin(Math.PI*Math.min(1,u*3))-.49*u+.047*Math.sin(39*u))/rate)%1;
  let input=(2*cycle-1)*(.83+.17*Math.sin(25*u))+.16*(rand()-.5);
  return filters.reduce((s,b)=>{
   let [a,z,q,g]=b,f=2*Math.sin(Math.PI*a*1.41*Math.pow(z/a,Math.min(1,u/.85))/rate);
   b.lo=(b.lo||0)+f*(b.hi||0);b.hi=(b.hi||0)+f*(input-b.lo-(b.hi||0)/q);
   return s+b.hi*g/q
  },0)*Math.min(t/.027,1)*(.83+.17*Math.sin(12*u))*Math.exp(-16*Math.max(0,u-.64))
 })
}