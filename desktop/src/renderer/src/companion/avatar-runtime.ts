import { PresentationState, type PresentationManifest, type AvatarId, type ParameterValues } from './avatar-controller.ts';

import { easeGaze, gazeTarget, type Point } from './fumino-gaze.ts';

export type RuntimeModel = any;
const pause = (ms: number) => new Promise<void>(resolve => setTimeout(resolve, ms));
export class AvatarRuntime {
  model: RuntimeModel;
  state: PresentationState;
  id: AvatarId;
  private generation = 0;
  private disposed = false;
  private preview = false;
  private touching = false;
  private chatEmotion = 'neutral';
  private restorePoint: ReturnType<PresentationState['snapshot']> | null = null;
  private defaults: ParameterValues;
  private activeMotion = new Set<string>();
  private motionParameters = new Set<string>();
  private transition: { start: number; from: ParameterValues; to: ParameterValues } | null = null;
  onStatus: (label: string) => void;
  private pointer: Point | null = null;
  setPointer(point: Point | null) { this.pointer = point; }

  constructor(model: RuntimeModel, manifest: PresentationManifest, id: AvatarId, onStatus: (label: string) => void) {
    this.model = model; this.id = id; this.onStatus = onStatus;
    const core = model._model;
    this.defaults = Object.fromEntries(Array.from({length:core.getParameterCount()}, (_,i) => [core.getParameterId(i).getString().s, core.getParameterDefaultValue(i)]));
    this.state = new PresentationState(manifest, this.defaults);
    if (manifest.angleIds) {
      [model._idParamAngleX, model._idParamAngleY, model._idParamAngleZ] = manifest.angleIds.map(id => core.getParameterId(this.parameterIndex(id)));
    }
    // Use the two iris meshes from the private Fumino rig. Their projected
    // midpoint follows the rendered face through zoom, drag and head motion.
    const eyeMeshes: number[] = [];
    if (id === 'fumino') {
      for (let i = 0; i < core.getDrawableCount(); i++) {
        if (['ArtMesh52', 'ArtMesh46'].includes(core.getDrawableId(i).getString().s)) eyeMeshes.push(i);
      }
    }
    let gaze = { x: 0, y: 0 };
    let lastFrame = performance.now();
    model.presentationUpdate = () => {
      const values = this.state.values();
      if (this.transition) {
        const t = Math.min(1, (performance.now() - this.transition.start) / 250);
        for (const key of Object.keys(this.transition.to)) values[key] = (this.transition.from[key] ?? 0) * (1-t) + this.transition.to[key] * t;
        if (t === 1) this.transition = null;
      }
      if (eyeMeshes.length === 2) {
        const now = performance.now();
        let target = { x: 0, y: 0 };
        const rect = this.pointer && document.getElementById('canvas')?.getBoundingClientRect();
        if (rect && this.pointer) {
          const matrix = model.getRenderer().getMvpMatrix();
          let x = 0, y = 0;
          for (const index of eyeMeshes) {
            const vertices = core.getDrawableVertices(index);
            for (let i = 0; i < vertices.length; i += 2) {
              x += vertices[i] / vertices.length;
              y += vertices[i + 1] / vertices.length;
            }
          }
          const eyes = {
            x: rect.left + (1 + matrix.transformX(x)) * rect.width / 2,
            y: rect.top + (1 - matrix.transformY(y)) * rect.height / 2,
          };
          const width = Math.abs(matrix.getScaleX()) * core.getCanvasWidth() * rect.width / 2;
          target = gazeTarget(this.pointer, eyes, width);
        }
        gaze = easeGaze(gaze, target, now - lastFrame);
        lastFrame = now;
        values.ParamEyeBallX = this.defaults.ParamEyeBallX + gaze.x;
        values.ParamEyeBallY = this.defaults.ParamEyeBallY + gaze.y;
      }
      for (const [key, value] of Object.entries(values)) {
        if (this.activeMotion.has(key)) continue;
        if (/^ParamEye[LR]Open$/.test(key) && !this.state.manifest.expressions.find(x=>x.id===this.state.expression)?.parameters.hasOwnProperty(key)) continue;
        const index = this.parameterIndex(key);
        if (index >= 0) core.setParameterValueByIndex(index, value);
      }
    };
  }
  private parameterIndex(id: string): number {
    const core = this.model._model;
    for (let i=0;i<core.getParameterCount();i++) if (core.getParameterId(i).getString().s === id) return i;
    return -1;
  }
  private resetMotion() {
    this.model._motionManager.stopAllMotions();
    for (const id of new Set([...this.motionParameters, ...Object.keys(this.state.hold)])) {
      const index = this.parameterIndex(id);
      if (index >= 0) this.model._model.setParameterValueByIndex(index, this.defaults[id] ?? 0);
    }
    this.model._model.saveParameters();
    this.state.hold = {}; this.activeMotion.clear(); this.motionParameters.clear();
  }
  stop() {
    this.generation++; this.transition = null; this.resetMotion(); this.touching = false;
    if (this.restorePoint) { this.state.restore(this.restorePoint); this.restorePoint = null; }
    this.onStatus('已停止');
  }
  dispose() { this.stop(); this.disposed = true; this.model.presentationUpdate = null; }
  setPreview(active: boolean) { this.stop(); this.preview = active; if (!active) this.applyEmotion(); }
  chat(emotion: string) { this.chatEmotion = emotion; if (!this.preview && !this.touching) this.applyEmotion(); }
  private applyEmotion() {
    const map: Record<string,string> = this.id === 'fumino' ? {joy:'smile',smirk:'smile'} : {smirk:'屑屑眼',sadness:'流泪',anger:'黑脸',surprise:'圈圈眼'};
    this.state.setExpression(map[this.chatEmotion] ?? null);
    if (this.id === 'hiyori') this.model.setExpression(this.chatEmotion);
  }
  setExpression(id: string | null) { this.stop(); this.state.setExpression(id); this.onStatus(this.state.manifest.expressions.find(x => x.id === id)?.label ?? '中性'); }
  setAppearance(id: string, enabled: boolean) { this.state.setAppearance(id,enabled); }
  async setPose(id: string) {
    this.stop(); const from = this.state.values(); this.state.setPose(id);
    this.transition = {start:performance.now(),from,to:this.state.values()}; await pause(250);
  }
  resetPresentation() { this.stop(); this.transition = null; this.state.reset(); this.onStatus('已恢复默认'); }
  private async perform(id: string, token: number) {
    const action = this.state.manifest.actions.find(x=>x.id===id);
    if (!action || this.disposed || token !== this.generation) return;
    this.resetMotion(); this.motionParameters = new Set(action.parameterIds ?? Object.keys(action.hold)); this.activeMotion = new Set(this.motionParameters);
    this.onStatus(action.label);
    this.model.startMotion(action.group,0,3);
    await pause(action.loop ? 5000 : action.duration*1000);
    if (this.disposed || token !== this.generation) return;
    this.activeMotion.clear(); this.state.hold = {...action.hold};
  }
  async playAction(id: string) { this.stop(); await this.perform(id,this.generation); }
  async tour() {
    this.stop(); const token=this.generation; this.restorePoint=this.state.snapshot();
    const entries=[...this.state.manifest.actions.map(x=>({id:x.id,action:true})),...this.state.manifest.expressions.map(x=>({id:x.id,action:false}))];
    for (const entry of entries) {
      if (token!==this.generation || this.disposed) return;
      this.state.setExpression(null);
      if (entry.action) {
        await this.perform(entry.id,token);
        if (token!==this.generation) return;
        const action=this.state.manifest.actions.find(x=>x.id===entry.id)!;
        if(action.closeAction) {
          await pause(2000);
          if(token!==this.generation) return;
          await this.perform(action.closeAction,token);
        }
      }
      else { this.resetMotion(); this.state.setExpression(entry.id); this.onStatus(entry.id); await pause(2000); }
    }
    if(token===this.generation) { this.stop(); this.onStatus('轮播完成'); }
  }
  async touch(x: number, y: number) {
    if(this.preview || this.touching || this.disposed) return;
    const areas=this.state.manifest.hitAreas ?? {};
    const visibleHit=(id:string)=>{const core=this.model._model; let index=-1; for(let i=0;i<core.getDrawableCount();i++) if(core.getDrawableId(i).getString().s===id){index=i;break;} return index>=0 && core.getDrawableOpacity(index)>.1 && this.model.isHit(core.getDrawableId(index),x,y);};
    const head=(areas.Head ?? []).some(visibleHit);
    const hands=(areas.Hands ?? []).some(visibleHit);
    if(!head && !hands) return;
    this.stop(); this.touching=true; const token=this.generation; this.restorePoint=this.state.snapshot();
    if (this.id==='dafeyu' && hands && !head) {
      await this.perform('默认手切举手',token); await pause(2000);
      if(token===this.generation) await this.perform('举手切默认手',token);
    } else if (this.id==='fumino') {
      await this.perform(head?'HeadTouch':'HandTouch',token);
    } else { this.state.setExpression('脸红'); await pause(2000); }
    if(token===this.generation) { this.stop(); this.applyEmotion(); }
  }
}

export const avatarChat = { handler: null as ((emotion:string)=>void) | null };
export function applyChatExpression(emotion: string) {
  if(avatarChat.handler) avatarChat.handler(emotion);
  else (window as any).getLive2DManager?.()?.getModel(0)?.setExpression?.(emotion);
}
