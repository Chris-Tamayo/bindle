// Nightly rotation through a source's sets, shared by the ingest functions.

/**
 * Offset of today's rotation slice. With parts=k, the day's slice is split
 * over k calls (part=0..k-1) so each stays well inside the edge function time
 * limit: call `part` of day d covers items (d*k + part)*rotate onwards.
 */
export function rotationOffset(params: URLSearchParams, rotate: number, now = Date.now()): number {
  const whole = (name: string) => {
    const value = Number(params.get(name));
    return Number.isInteger(value) && value >= 0 ? value : 0;
  };
  const parts = Math.max(1, whole("parts"));
  const part = Math.min(whole("part"), parts - 1);
  return (Math.floor(now / 86_400_000) * parts + part) * rotate;
}
