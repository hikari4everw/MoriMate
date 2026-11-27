export function maskBufferCount(masks: readonly Int32Array[]): number {
  const groups = new Set(masks.filter(mask => mask.length > 0)
    .map(mask => Array.from(mask).sort((a, b) => a - b).join(',')));
  // Cubism packs 36 groups in one buffer, or 32 per buffer when using several.
  return groups.size <= 36 ? 1 : Math.ceil(groups.size / 32);
}
