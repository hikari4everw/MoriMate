import { test } from 'node:test';
import assert from 'node:assert/strict';
import { getDesktopHost, trackHostState, type HostState } from '../src/renderer/src/companion/desktop-host.ts';

test('ordinary browser has no native bridge or fake Electron API', () => {
  assert.equal(getDesktopHost({}), undefined);
  assert.equal(getDesktopHost({ companionHost: { version: 2 } }), undefined);
});

test('host state rejects malformed and stale revisions', () => {
  const seen: HostState[] = [];
  const accept = trackHostState(state => seen.push(state));
  assert.equal(accept({ version: 1, mode: 'pet', revision: 0 }), true);
  assert.equal(accept({ version: 1, mode: 'window', revision: 2 }), true);
  assert.equal(accept({ version: 1, mode: 'pet', revision: 1 }), false);
  assert.equal(accept({ version: 1, mode: 'pet', revision: 2 }), false);
  assert.equal(accept({ version: 1, mode: 'bad', revision: 3 }), false);
  assert.equal(accept({ version: 1, mode: 'window', revision: 3.5 }), false);
  assert.equal(seen.length, 2);
});

import { ownerClosePolicy } from '../src/renderer/src/companion/protocol.ts';
test('owner handoff never automatically reconnects or takes over', () => {
  assert.deepEqual(ownerClosePolicy(4409), { retry: false, takeover: true });
  assert.deepEqual(ownerClosePolicy(1008), { retry: false, takeover: false });
  assert.deepEqual(ownerClosePolicy(1006), { retry: true, takeover: false });
});
