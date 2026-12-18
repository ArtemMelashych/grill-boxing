const touchMode=matchMedia('(any-pointer:coarse)').matches||navigator.maxTouchPoints>0;
const fingers=new Map(),padsTouch=[];
function clearTouch(){
 for(const id of [...fingers.keys()])releaseTouch(id)
}
function releaseTouch(id){
 const input=fingers.get(id);
 if(!input)return;
 fingers.delete(id);
 const {el,i,j}=input;
 el.classList.remove('pressed');
 if(j===-1){
  padsTouch[i].x=padsTouch[i].z=0;
  el.firstElementChild.style.transform=''
 }else if(j===3)padsTouch[i].block=false;
}
function dragStick(e){
 const input=fingers.get(e.pointerId);
 if(!input||input.j!==-1)return;
 const {el,i,rect}=input;
 const r=rect.width/2,dx=e.clientX-rect.left-r,dz=e.clientY-rect.top-r;
 const length=Math.hypot(dx,dz)||.001,limit=r*.64;
 const x=dx/length,z=dz/length,span=Math.min(limit,length);
 const strength=sat((length/limit-.13)/.87);
 padsTouch[i].x=x*strength;padsTouch[i].z=z*strength;
 el.firstElementChild.style.transform='translate('+x*span+'px,'+z*span+'px)'
}
function initTouch(){
 if(!touchMode)return;
 document.body.classList.add('mobile');
 if(!document.fullscreenEnabled)$('#full').hidden=true;
 for(let i=0;i<2;i++){
  const pad=document.createElement('section');
  pad.className='touchPad';pad.id='player'+i;
  pad.setAttribute('aria-label','Игрок '+(i+1));
  pad.innerHTML='<div class="stick" aria-label="Движение"><span>P'+(i+1)+'</span></div><div class="hits"><button aria-label="Левый прямой">Л</button><button aria-label="Правый хук">П</button><button aria-label="Апперкот">А</button><button>Блок</button></div>';
  document.body.append(pad);
  padsTouch.push({x:0,z:0,block:false});
  pad.addEventListener('contextmenu',e=>e.preventDefault());
  pad.querySelectorAll('.stick,button').forEach((el,k)=>{
   const j=k-1;
   el.addEventListener('pointerdown',e=>{
    e.preventDefault();
    if(el.classList.contains('pressed')||!['count','fight'].includes(phase))return;
    el.setPointerCapture(e.pointerId);
    fingers.set(e.pointerId,{el,i,j,rect:el.getBoundingClientRect()});
    el.classList.add('pressed');
    if(j===-1)dragStick(e);
    else if(j===3)padsTouch[i].block=true;
    else if(phase==='fight')pair[i].queue={hand:j,until:now+.18}
   });
   el.addEventListener('pointermove',dragStick);
   for(const name of ['pointerup','pointercancel','lostpointercapture'])el.addEventListener(name,e=>releaseTouch(e.pointerId))
  })
 }
 held.pads=padsTouch;
 const clear=held.clear.bind(held);
 held.clear=()=>{clearTouch();clear()};
 window.addEventListener('orientationchange',clearTouch);
 document.addEventListener('visibilitychange',()=>{if(document.hidden)blurGame()});
 $('#center p').textContent='Выберите бойцов · Двое на одном экране';
 $('#go').textContent='НАЧАТЬ БОЙ'
}
function touchPhase(){
 if(!touchMode)return;
 document.body.classList.toggle('playing',phase==='fight'||phase==='count');
 document.body.classList.toggle('activeMatch',!['intro','end','pause'].includes(phase))
}
