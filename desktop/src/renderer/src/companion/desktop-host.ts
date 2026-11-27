export type HostState = { version: 1; mode: 'pet' | 'window'; revision: number };
export interface CompanionHost {
  version: 1;
  ready(): Promise<HostState>;
  setMode(mode: HostState['mode']): Promise<HostState>;
  trackPointer?(active: boolean): Promise<void>;
  hide(): Promise<void>;
  subscribe(handler: (state: HostState) => void): () => void;
}

declare global { interface Window { companionHost?: CompanionHost } }

export function getDesktopHost(surface: { companionHost?: unknown }): CompanionHost | undefined {
  const host = surface.companionHost as Partial<CompanionHost> | undefined;
  return host?.version === 1 && ['ready', 'setMode', 'hide', 'subscribe'].every(key =>
    typeof host[key as keyof CompanionHost] === 'function') ? host as CompanionHost : undefined;
}

export function trackHostState(handler: (state: HostState) => void): (value: unknown) => boolean {
  let revision = -1;
  return value => {
    const state = value as Partial<HostState> | null;
    if (!state || state.version !== 1 || (state.mode !== 'pet' && state.mode !== 'window') ||
        !Number.isSafeInteger(state.revision) || state.revision! <= revision) return false;
    revision = state.revision!;
    handler(state as HostState);
    return true;
  };
}
