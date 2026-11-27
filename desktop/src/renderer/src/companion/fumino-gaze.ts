export type Point = { x: number; y: number };

export function gazeTarget(pointer: Point, eyes: Point, width: number): Point {
  if (!(width > 0)) return { x: 0, y: 0 };
  const dx = (pointer.x - eyes.x) / width;
  const dy = (eyes.y - pointer.y) / width;
  const distance = Math.hypot(dx, dy);
  const fade = Math.max(0, Math.min(1, (1.5 - distance) / .4));
  const gain = fade * fade * (3 - 2 * fade) / Math.max(.55, distance);
  return { x: .45 * dx * gain, y: .30 * dy * gain };
}

export function easeGaze(current: Point, target: Point, elapsedMs: number): Point {
  const blend = -Math.expm1(-Math.max(0, elapsedMs) / 115);
  return { x: current.x + blend * (target.x - current.x), y: current.y + blend * (target.y - current.y) };
}

type BrowserFrame = { screenX: number; screenY: number; outerWidth: number; innerWidth: number; outerHeight: number; innerHeight: number };

// Calibrate the browser chrome inset in desktop points while the pointer is in the page.
export function viewportMapping(frame: BrowserFrame, event?: MouseEvent) {
  const scale = frame.outerWidth / frame.innerWidth || 1;
  const left = event ? event.screenX - frame.screenX - event.clientX * scale : 0;
  const top = event ? event.screenY - frame.screenY - event.clientY * scale
    : frame.outerHeight - frame.innerHeight * scale;
  return (point: Point, current: BrowserFrame) => ({
    x: (point.x - current.screenX - left) / scale,
    y: (point.y - current.screenY - top) / scale,
  });
}
