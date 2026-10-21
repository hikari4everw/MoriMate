import { test } from 'node:test';
import assert from 'node:assert/strict';
import { LAppGlManager } from '../src/renderer/WebSDK/src/lappglmanager.ts';

test('Live2D preserves the rendered buffer when an alpha mask also reads the frame', () => {
  const previous = Object.getOwnPropertyDescriptor(globalThis, 'document');
  const previousWindow = Object.getOwnPropertyDescriptor(globalThis, 'window');
  Object.defineProperty(globalThis, 'window', { configurable: true, value: { companionHost: { version: 1 } } });
  let attributes: WebGLContextAttributes | undefined;
  Object.defineProperty(globalThis, 'document', { configurable: true, value: {
    getElementById: () => ({ getContext: (_kind: string, options: WebGLContextAttributes) => { attributes = options; return {}; } }),
  } });
  try {
    new LAppGlManager();
    assert.equal(attributes?.alpha, true);
    assert.equal(attributes?.preserveDrawingBuffer, true);
  } finally {
    if (previous) Object.defineProperty(globalThis, 'document', previous);
    else Reflect.deleteProperty(globalThis, 'document');
    if (previousWindow) Object.defineProperty(globalThis, 'window', previousWindow);
    else Reflect.deleteProperty(globalThis, 'window');
  }
});
