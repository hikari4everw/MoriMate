export type PetChatState = { open: boolean; draft: string };
export type PetChatAction = { type: 'open' | 'close' | 'toggle' } | { type: 'edit'; value: string } |
  { type: 'surface-click'; hit: boolean } |
  { type: 'key'; key: string; composing: boolean };
export const initialPetChat: PetChatState = { open: false, draft: '' };
export function petChatReducer(state: PetChatState, action: PetChatAction): PetChatState {
  if (action.type === 'edit') return { ...state, draft: action.value };
  if (action.type === 'open') return { ...state, open: true };
  if (action.type === 'toggle') return { ...state, open: !state.open };
  if (action.type === 'surface-click') return { ...state, open: action.hit && !state.open };
  if (action.type === 'close' || (action.type === 'key' && action.key === 'Escape' && !action.composing)) return { ...state, open: false };
  return state;
}

export function watchPetChatEvents(surface: EventTarget, dispatch: (action: PetChatAction) => void): () => void {
  const toggle = () => dispatch({ type: 'toggle' });
  const close = () => dispatch({ type: 'close' });
  surface.addEventListener('companion-toggle-chat', toggle);
  surface.addEventListener('companion-close-chat', close);
  surface.addEventListener('blur', close);
  return () => {
    surface.removeEventListener('companion-toggle-chat', toggle);
    surface.removeEventListener('companion-close-chat', close);
    surface.removeEventListener('blur', close);
  };
}
