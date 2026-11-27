import { useEffect, useMemo, useRef, useState } from 'react';
import { AVATARS, LatestSelection, type AvatarId, type PresentationManifest } from './avatar-controller';
import { AvatarRuntime, avatarChat } from './avatar-runtime';

const EMPTY: PresentationManifest = {actions:[],expressions:[],appearances:[],poses:[]};
export function useAvatar(base: string, preview: boolean) {
  const [id, setId] = useState<AvatarId>(() => {
    try { const saved=localStorage.getItem('companion-avatar'); return AVATARS.find(x=>x.id===saved)?.id ?? 'hiyori'; } catch { return 'hiyori'; }
  });
  const [manifest,setManifest]=useState(EMPTY);
  const [message,setMessage]=useState('正在加载形象…');
  const [error,setError]=useState('');
  const [ready,setReady]=useState(false);
  const runtime=useRef<AvatarRuntime|null>(null);
  const selection=useRef(new LatestSelection());
  const desiredPreview=useRef(preview); desiredPreview.current=preview;
  const avatar=AVATARS.find(x=>x.id===id)!;
  const modelInfo=useMemo(()=>({url:base+avatar.path,kScale:avatar.scale,initialXshift:0,initialYshift:0,emotionMap:{},pointerInteractive:true,scrollToResize:true}),[base,avatar]);
  useEffect(()=>{
    let cancelled=false; const abort=new AbortController(); let timer:ReturnType<typeof setTimeout>;
    setReady(false);setError('');setManifest(EMPTY);setMessage('正在加载形象…');
    const load=async()=>{
      let data=EMPTY;
      if(id!=='hiyori') {
        const response=await fetch(new URL('presentation.json',modelInfo.url),{signal:abort.signal});
        if(!response.ok) throw new Error('此形象尚无可用运行包');
        data=await response.json();
      }
      const started=Date.now();
      const poll=()=>{
        if(cancelled) return;
        const model=(window as any).getLive2DManager?.()?.getModel(0);
        const expected=new URL('.',modelInfo.url).href;
        if(model?._modelHomeDir===expected && model.presentationError) {setError(model.presentationError);return;}
        if(model?._modelHomeDir===expected && model.presentationReady) {
          const next=new AvatarRuntime(model,data,id,setMessage);runtime.current=next;
          next.setPreview(desiredPreview.current);
          avatarChat.handler=emotion=>next.chat(emotion);
          (window as any).companionAvatarTouch=(x:number,y:number)=>void next.touch(x,y);
          setManifest(data);setReady(true);setMessage('就绪');
          try {localStorage.setItem('companion-avatar',id);} catch { /* Session remains usable when storage is unavailable. */ }
          return;
        }
        if(Date.now()-started>30000) {setError('形象加载超时，请重试或返回 Hiyori');return;}
        timer=setTimeout(poll,100);
      };
      poll();
    };
    void load().catch(reason=>{if(!cancelled)setError(String(reason));});
    return ()=>{cancelled=true;abort.abort();clearTimeout(timer);runtime.current?.dispose();runtime.current=null;avatarChat.handler=null;delete (window as any).companionAvatarTouch;};
  },[id,modelInfo.url]);
  useEffect(()=>{runtime.current?.setPreview(preview);},[preview]);
  const selectAvatar=async(nextId:AvatarId)=>{
    setError('');setMessage('检查形象资源…');
    try {
      const result=await selection.current.run(async()=>{
        const next=AVATARS.find(x=>x.id===nextId)!;
        const response=await fetch(base+next.path);
        if(!response.ok) throw new Error(`${next.label}运行包尚未准备好`);
        return nextId;
      });
      if(result) {runtime.current?.stop();setId(result);}
    } catch(reason) {setError(String(reason));}
  };
  useEffect(()=>()=>selection.current.cancel(),[]);
  return {id,manifest,modelInfo,message,error,ready,runtime,selectAvatar};
}
export function AvatarPanel({avatar}:{avatar:ReturnType<typeof useAvatar>}) {
  const [,refresh]=useState(0);
  const call=(fn:(r:AvatarRuntime)=>unknown)=>{const r=avatar.runtime.current;if(r){void fn(r);refresh(x=>x+1);}};
  return <section className="avatar-panel settings scroll" aria-label="形象与动作">
    <label>桌宠形象<select aria-label="选择桌宠形象" value={avatar.id} onChange={e=>void avatar.selectAvatar(e.target.value as AvatarId)}>{AVATARS.map(x=><option key={x.id} value={x.id}>{x.label}</option>)}</select></label>
    <small>只改变当前客户端的形象；人格、记忆和音色保持不变。</small>
    {avatar.error && <div role="alert" className="error">{avatar.error}<button onClick={()=>void avatar.selectAvatar('hiyori')}>返回 Hiyori</button></div>}
    <p role="status">{avatar.message}</p>
    <fieldset disabled={!avatar.ready}>
      <div className="avatar-buttons"><button onClick={()=>call(r=>r.tour())}>轮播动作与表情</button><button onClick={()=>call(r=>r.stop())}>停止</button><button onClick={()=>call(r=>r.resetPresentation())}>恢复默认</button></div>
      {avatar.manifest.poses.length>0 && <><h3>姿态</h3><div className="avatar-buttons">{avatar.manifest.poses.map(x=><button key={x.id} onClick={()=>call(r=>r.setPose(x.id))}>{x.label}</button>)}</div></>}
      <h3>动作</h3><div className="avatar-buttons">{avatar.manifest.actions.map(x=><button key={x.id} onClick={()=>call(r=>r.playAction(x.id))}>{x.label}</button>)}</div>
      <h3>表情</h3><div className="avatar-buttons"><button onClick={()=>call(r=>r.setExpression(null))}>中性</button>{avatar.manifest.expressions.map(x=><button key={x.id} onClick={()=>call(r=>r.setExpression(x.id))}>{x.label}</button>)}</div>
      <h3>外观</h3><div className="avatar-buttons">{avatar.manifest.appearances.map(x=><button key={x.id} aria-pressed={avatar.runtime.current?.state.appearances.has(x.id) ?? false} onClick={()=>call(r=>r.setAppearance(x.id,!r.state.appearances.has(x.id)))}>{x.label}</button>)}</div>
    </fieldset>
    <small>预览时由你控制表现。返回聊天页后恢复情绪和触摸互动。</small>
    {avatar.id==='dafeyu' && <small>原画及拆分：神宫凉子 · Live2D 建模：霓虹猫_NeonNeko</small>}
  </section>;
}
