// Inlined by publish.cjs so even a cached home-screen URL can discover a new build.
const initialVersionCheck=(()=>{
 const current='__GRILL_BUILD__';
 const root=document.documentElement;
 let checking=false,leaving=false,lastCheck=0;
 function safe(starting,returning){
  const phase=root.dataset.bout;
  return !document.hidden && ((starting&&!phase)||phase==='intro'||(returning&&phase==='end'));
 }
 async function check(starting=false,returning=false){
  if(checking||leaving||!safe(starting,returning))return false;
  if(!starting&&!returning&&Date.now()-lastCheck<15000)return false;
  checking=true;
  lastCheck=Date.now();
  const controller=new AbortController();
  const timer=setTimeout(()=>controller.abort(),starting?2200:6000);
  try{
   const response=await fetch('./version.json?check='+Date.now(),{
    cache:'no-store',signal:controller.signal
   });
   if(!response.ok)return false;
   const {build}=await response.json();
   if(typeof build!=='string'||!/^[a-f0-9]{16}$/.test(build)||build===current)return false;
   // The player might have started a round while the request was in flight.
   if(!safe(starting,returning))return false;
   const url=new URL('./',location.href);
   url.searchParams.set('build',build);
   if(location.href===url.href)return false;
   location.replace(url.href);
   leaving=true;
   return true;
  }catch{
   // A slow connection or missing version file must not block play.
   return false;
  }finally{
   clearTimeout(timer);
   checking=false;
  }
 }
 document.addEventListener('visibilitychange',()=>{
  if(!document.hidden)check(false,true);
 });
 window.addEventListener('pageshow',event=>{if(event.persisted)check(false,true)});
 window.addEventListener('online',()=>check(false,true));
 new MutationObserver(()=>{if(root.dataset.bout==='intro')check()})
  .observe(root,{attributes:true,attributeFilter:['data-bout']});
 setInterval(()=>check(),60000);
 return check(true);
})();
