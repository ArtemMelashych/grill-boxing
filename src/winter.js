function knitted(i){
 const cv=document.createElement('canvas');cv.width=1024;cv.height=256;
 const c=cv.getContext('2d');c.fillStyle=i?'#b90b22':'#104cbe';c.fillRect(0,0,1024,256);
 c.fillStyle='#ffebae';c.fillRect(0,16,1024,8);c.fillRect(0,222,1024,8);
 c.fillStyle='#fff9e6';c.fillRect(0,36,1024,11);c.fillRect(0,199,1024,11);
 for(let j=0;j<12;j++){
  c.save();c.translate((j+.5)*1024/12,128);
  if(j%2){
   c.fillStyle='#ffdf86';c.fillRect(-6,29,12,23);
   for(let h=0;h<3;h++){
    c.fillStyle=h===1?'#8dda98':'#30a469';
    c.beginPath();c.moveTo(0,-65+h*27);c.lineTo(-23-h*6,-17+h*27);c.lineTo(23+h*6,-17+h*27);c.fill()
   }
  }else{
   c.strokeStyle='#fff9ed';c.lineWidth=5;
   for(let k=0;k<6;k++){
    c.beginPath();c.moveTo(0,0);c.lineTo(0,-40);c.moveTo(-11,-31);c.lineTo(0,-19);c.lineTo(11,-31);c.stroke();c.rotate(PI/3)
   }
  }
  c.restore()
 }
 const map=new T.CanvasTexture(cv);map.colorSpace=T.SRGBColorSpace;map.anisotropy=8;
 return new T.MeshPhongMaterial({map,bumpMap:texture(13),bumpScale:.023,shininess:12})
}
function santa(p){
 const fur=mat(0xfff9ec,13,9),velvet=mat(0xc11927,15,17);
 const path=new T.CatmullRomCurve3([V(0,1.51,0),V(0,1.81,0),V(.01,2.025,-.11),V(.025,2.10,-.388),V(.035,1.92,-.65)]);
 const g=new T.TubeGeometry(path,34,1,44,false),pos=g.attributes.position;
 for(let j=0;j<=34;j++){
  const t=j/34,center=path.getPointAt(t);
  for(let k=0;k<=44;k++){
   const n=j*45+k,v=V().fromBufferAttribute(pos,n);
   v.sub(center).multiplyScalar((.449*(1-t)**1.39+.024)*(1+.028*Math.sin(k*1.14+t*5))).add(center);
   pos.setXYZ(n,v.x,v.y,v.z)
  }
 }
 pos.needsUpdate=true;g.computeVertexNormals();mesh(p,g,velvet);
 band(p,fur,1.51,.435,.099);
 for(let j=0;j<26;j++)ell(p,fur,Math.sin(j*PI/13)*.441,1.515,Math.cos(j*PI/13)*.441,.104,.115,.104);
 ell(p,fur,.035,1.89,-.65,.147);
 const beard=group(p);
 for(let j=-5;j<=5;j++){
  const f=j/5,x=.317*f;
  const h=.255-.105*Math.abs(f);
  ell(beard,fur,x,.478+.246*f*f,.449-.12*f*f,.108,h,.11).rotation.z=-f*.31
 }
 for(const s of [-1,1]){
  ell(beard,fur,s*.307,.838,.326,.086,.165,.093).rotation.z=-s*.48;
  ell(beard,fur,s*.12,.961,.472,.144,.047,.061).rotation.z=-s*.22;
 }
 return beard
}
function reindeer(p){
 const horn=mat(0x935026,0,13),red=mat(0xea0918,0,90);
 band(p,mat(0x9b2516),1.547,.47,.036);
 for(let s of [-1,1]){
  const branch=group(p,s*.29,1.60,0);
  branch.rotation.y=s*.48;
  const twig=(pts,r)=>{
   const xyz=pts.map(([x,y,z])=>[x*s,y,z]);line(branch,horn,xyz,r);
   ell(branch,horn,...xyz.at(-1),r)
  };
  twig([[0,0,0],[.15,.237,.024],[.27,.429,0],[.265,.622,-.033]],.054);
  twig([[.165,.26,.02],[.322,.305,.02],[.445,.455,.013]],.047);
  twig([[.249,.392,0],[.125,.495,0],[.095,.596,.03]],.043);
  ell(branch,0x985424,s*.194,.045,0,.165,.073,.085).rotation.z=s*.47;
  ell(branch,0xe9a17f,s*.192,.043,.058,.118,.043,.041).rotation.z=s*.47
 }
 ell(p,red,0,1.026,.528,.116,.106,.112);
 ell(p,0xffeee6,-.031,1.068,.625,.022,.015,.008)
}
function snowfall(){
 const c=document.createElement('canvas');c.width=c.height=64;
 const ctx=c.getContext('2d'),grad=ctx.createRadialGradient(32,32,1,32,32,32);
 grad.addColorStop(0,'white');grad.addColorStop(.4,'#e1f3ffee');grad.addColorStop(1,'#e3f7ff00');ctx.fillStyle=grad;ctx.fillRect(0,0,64,64);
 const map=new T.CanvasTexture(c),layers=[];
 for(let j=0;j<2;j++){
  const g=new T.BufferGeometry(),pts=new Float32Array((j?360:950)*3);
  for(let i=0;i<pts.length;i+=3){pts[i]=Math.random()*18-9;pts[i+1]=Math.random()*9;pts[i+2]=Math.random()*13-8}
  const attr=new T.BufferAttribute(pts,3);g.setAttribute('position',attr);
  const flakes=new T.Points(g,new T.PointsMaterial({map,size:j?.077:.047,opacity:j?.89:.76,transparent:true,depthWrite:false}));
  scene.add(flakes);layers.push(attr)
 }
 return (t,dt)=>layers.forEach((attr,j)=>{
  const p=attr.array;
  for(let i=0;i<p.length;i+=3){
   p[i]+=dt*(.063+.35*Math.cos(t*1.23+i));if(p[i]>9)p[i]-=18;
   p[i+1]-=dt*(.54+.33*j+(i%17)*.027);
   if(p[i+1]<0)p[i+1]+=9
  }
  attr.needsUpdate=true
 })
}
