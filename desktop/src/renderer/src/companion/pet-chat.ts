export type PetChatState = { open: boolean; draft: string };
export type PetChatAction = { type: 'open' | 'close' } | { type: 'edit'; value: string } |
  { type: 'key'; key: string; composing: boolean };
export const initialPetChat: PetChatState = { open: false, draft: '' };
export function petChatReducer(state: PetChatState, action: PetChatAction): PetChatState {
  if (action.type === 'edit') return { ...state, draft: action.value };
  if (action.type === 'open') return { ...state, open: true };
  if (action.type === 'close' || (action.type === 'key' && action.key === 'Escape' && !action.composing)) return { ...state, open: false };
  return state;
}
