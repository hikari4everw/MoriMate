type HitRect = { left: number; top: number; width: number; height: number };
type AlphaMask = { width: number; height: number; pixels: Uint8ClampedArray };

declare global { interface Window { __hiyoriHitTest?: (x: number, y: number) => boolean } }

export function rectHit(rect: HitRect, x: number, y: number): boolean {
  return x >= rect.left && y >= rect.top && x < rect.left + rect.width && y < rect.top + rect.height;
}

export function alphaHit(mask: AlphaMask | null, rect: HitRect, x: number, y: number): boolean {
  if (!mask || !rectHit(rect, x, y)) return false;
  const column = Math.floor((x - rect.left) / rect.width * mask.width);
  const row = Math.floor((y - rect.top) / rect.height * mask.height);
  return mask.pixels[(row * mask.width + column) * 4 + 3] > 16;
}

// Capture before WebGL's drawing buffer is discarded; never read a screen or another app.
export function installPetHitTest(canvas: HTMLCanvasElement): () => void {
  const document = canvas.ownerDocument;
  const surface = document.defaultView!;
  const scratch = document.createElement('canvas');
  const context = scratch.getContext('2d', { willReadFrequently: true });
  let mask: AlphaMask | null = null;
  let sampledAt = -Infinity;
  const sample = () => {
    const now = performance.now();
    if (!context || now - sampledAt < 100 || !document.querySelector('.companion.pet')) return;
    sampledAt = now;
    const rect = canvas.getBoundingClientRect();
    if (!canvas.width || !canvas.height || !rect.width || !rect.height) { mask = null; return; }
    const width = Math.max(1, Math.ceil(rect.width / 2)), height = Math.max(1, Math.ceil(rect.height / 2));
    if (scratch.width !== width || scratch.height !== height) { scratch.width = width; scratch.height = height; }
    try {
      context.clearRect(0, 0, width, height);
      context.drawImage(canvas, 0, 0, width, height);
      mask = { width, height, pixels: context.getImageData(0, 0, width, height).data };
    } catch { mask = null; }
  };
  const hit = (x: number, y: number) => {
    const panel = document.querySelector<HTMLElement>('.companion.pet .panel:not([hidden])');
    return !!panel && rectHit(panel.getBoundingClientRect(), x, y) || alphaHit(mask, canvas.getBoundingClientRect(), x, y);
  };
  const previous = surface.__hiyoriHitTest;
  surface.__hiyoriHitTest = hit;
  canvas.addEventListener('companion-frame-rendered', sample);
  return () => {
    canvas.removeEventListener('companion-frame-rendered', sample);
    if (surface.__hiyoriHitTest === hit) surface.__hiyoriHitTest = previous;
  };
}
