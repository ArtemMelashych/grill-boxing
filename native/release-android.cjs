// Run from the repository root after signing, verifying and pushing the Android build commit.
// node native/release-android.cjs path/to/GrillBoxing-Android.apk "Release notes" [--publish]
const fs=require('node:fs'), path=require('node:path'), crypto=require('node:crypto');
const {execFileSync}=require('node:child_process');
const [apk,input,flag]=process.argv.slice(2);
const repo='ArtemMelashych/grill-boxing';
const git=(args,options={})=>execFileSync('git',['-c','safe.directory='+process.cwd().replaceAll('\\','/'),...args],{encoding:'utf8',...options}).trim();
async function run(){
  const changes=input==='--changes' ? require('./changes.json') : null;
  const format=(title,lines)=>title+'\n'+lines.map(line=>'• '+line).join('\n');
  const notes=changes ? format('Что нового',changes.ru) : input;
  const notes_en=changes ? format("What's new",changes.en) : undefined;
  if(!notes || notes.length>800 || path.basename(apk)!=='GrillBoxing-Android.apk') throw Error('Missing APK or release notes');
  const dir=path.dirname(apk);
  const preset=fs.readFileSync('mobile/export_presets.cfg','utf8');
  const version=preset.match(/^version\/name="(\d+\.\d+\.\d+)"/m)[1];
  const code=Number(preset.match(/^version\/code=(\d+)/m)[1]);
  const minProtocol=Number(fs.readFileSync('mobile/netplay.gd','utf8').match(/^const PROTOCOL=(\d+)/m)[1]);
  const tag='android-v'+version;
  const bytes=fs.readFileSync(apk);
  const sha256=crypto.createHash('sha256').update(bytes).digest('hex');
  if(changes && (version!==changes.version || notes_en.length>800 || !changes.ru.length || changes.ru.length!==changes.en.length)) throw Error('Check release notes for '+version);
  const manifest=JSON.stringify({version,code,minProtocol,size:bytes.length,sha256,notes,notes_en},null,2)+'\n';
  fs.writeFileSync(path.join(dir,'android.json'),manifest);
  console.log(manifest);
  if(flag!=='--publish') return;
  if(git(['remote','get-url','origin'])!=='https://github.com/'+repo+'.git') throw Error('Unexpected origin');
  if(git(['status','--porcelain','--','mobile','native'])) throw Error('Commit release sources first');
  const commit=git(['rev-parse','HEAD']);
  // Use Git's configured credential helper only for GitHub, never log or persist credentials.
  const credential=git(['credential','fill'],{input:'protocol=https\nhost=github.com\npath='+repo+'.git\n\n',stdio:['pipe','pipe','ignore'],env:{...process.env,GIT_TERMINAL_PROMPT:'0',GCM_INTERACTIVE:'never'}});
  const token=credential.match(/^password=(.+)$/m)?.[1];
  if(!token) throw Error('GitHub sign-in needed');
  async function api(route,method,data,mime){
    const base=mime?'https://uploads.github.com':'https://api.github.com';
    const response=await fetch(base+'/repos/'+repo+'/releases'+route,{
      method,redirect:'error',headers:{Authorization:'Bearer '+token,'Content-Type':mime||'application/json','User-Agent':'GrillBoxing-release'},
      body:mime?data:JSON.stringify(data),signal:AbortSignal.timeout(240000)
    });
    if(!response.ok) throw Error(method+' '+route+' HTTP '+response.status);
    return response.json();
  }
  const draft=await api('','POST',{tag_name:tag,target_commitish:commit,draft:true,name:'Grill Boxing Android '+version,body:notes});
  for(const [name,body,mime] of [['GrillBoxing-Android.apk',bytes,'application/vnd.android.package-archive'],['android.json',Buffer.from(manifest),'application/json']]){
    const asset=await api('/'+draft.id+'/assets?name='+name,'POST',body,mime);
    if(asset.state!=='uploaded'||asset.size!==body.length||asset.digest!=='sha256:'+crypto.createHash('sha256').update(body).digest('hex')) throw Error('Asset verification failed');
    console.log('Verified',name);
  }
  const release=await api('/'+draft.id,'PATCH',{draft:false,make_latest:'true'});
  console.log(release.html_url);
}
run().catch(e=>{console.error(e.message);process.exitCode=1});
