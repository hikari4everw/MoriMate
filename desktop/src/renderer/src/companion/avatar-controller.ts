export type AvatarId = 'hiyori' | 'dafeyu' | 'fumino';
export type ParameterValues = Record<string, number>;
export type PresentationItem = { id: string; label: string; parameters: ParameterValues; group: string; relative?: boolean };
export type AvatarAction = { id: string; label: string; group: string; file: string; duration: number; loop: boolean; hold: ParameterValues; parameterIds?: string[]; closeAction?: string };
export type PresentationManifest = { actions: AvatarAction[]; expressions: PresentationItem[]; appearances: PresentationItem[]; poses: PresentationItem[]; angleIds?: string[]; hitAreas?: Record<string, string[]> };
type Snapshot = { expression: string | null; appearances: string[]; pose: string | null };

/** Every owned parameter is recomputed from defaults, never accumulated frame to frame. */
export class PresentationState {
  manifest: PresentationManifest;
  defaults: ParameterValues;
  expression: string | null = null;
  appearances = new Set<string>();
  pose: string | null = null;
  hold: ParameterValues = {};
  constructor(manifest: PresentationManifest, defaults: ParameterValues) {
    this.manifest = manifest;
    const owned = [...manifest.expressions, ...manifest.appearances, ...manifest.poses].flatMap(item => Object.keys(item.parameters));
    this.defaults = Object.fromEntries([...new Set(owned)].map(id => [id, defaults[id] ?? 0]));
  }
  setExpression(id: string | null) { this.expression = this.manifest.expressions.some(x => x.id === id) ? id : null; }
  setAppearance(id: string, enabled: boolean) {
    const item = this.manifest.appearances.find(x => x.id === id);
    if (!item) return;
    for (const other of this.manifest.appearances) if (other.group === item.group) this.appearances.delete(other.id);
    if (enabled) this.appearances.add(id);
  }
  setPose(id: string) { if (this.manifest.poses.some(x => x.id === id)) this.pose = id; }
  values(): ParameterValues {
    const values = { ...this.defaults, ...this.hold };
    const apply = (item?: PresentationItem) => { if(item) for(const [id,value] of Object.entries(item.parameters)) values[id] = value + (item.relative ? this.defaults[id] ?? 0 : 0); };
    for (const item of this.manifest.appearances) if (this.appearances.has(item.id)) apply(item);
    apply(this.manifest.poses.find(x => x.id === this.pose));
    apply(this.manifest.expressions.find(x => x.id === this.expression));
    return values;
  }
  snapshot(): Snapshot { return { expression: this.expression, appearances: [...this.appearances], pose: this.pose }; }
  restore(snapshot: Snapshot) { this.expression = snapshot.expression; this.appearances = new Set(snapshot.appearances); this.pose = snapshot.pose; this.hold = {}; }
  reset() { this.expression = null; this.appearances.clear(); this.pose = null; this.hold = {}; }
}

export class LatestSelection {
  private version = 0;
  async run<T>(load: () => Promise<T>): Promise<T | null> {
    const version = ++this.version;
    try {
      const result = await load();
      return version === this.version ? result : null;
    } catch(error) { if(version === this.version) throw error; return null; }
  }
  cancel() { this.version++; }
}

export const AVATARS: { id: AvatarId; label: string; path: string; scale: number }[] = [
  { id: 'hiyori', label: 'Hiyori', path: '/live2d-models/Hiyori/Hiyori.model3.json', scale: 1 },
  { id: 'dafeyu', label: '大肥鱼', path: '/live2d-models/dafeyu/avatar.model3.json', scale: 1 },
  { id: 'fumino', label: '文乃', path: '/live2d-models/fumino/avatar.model3.json', scale: 1 },
];
