// A mountain range as a line on the map: how far a touch is from it and how well a drawn line follows it.

/** An open line of [lon, lat], as in GeoJSON. A range may have several, with gaps between them. */
export type Line = [number, number][];

/** Metres beside a range that still count as on it: the most, and for a shorter range this part of its length. */
const BAND = 5000, PART = 1 / 6;
/** Into how many steps a line is cut to be compared; enough for the longest range at 2 km. */
const STEPS = 400;

export const bandOf = (metres: number) => Math.min(BAND, metres * PART);

/** Kilometres don't matter for the shape: flat metres around one latitude, which within Georgia is near enough. */
const flat = (lat: number) => {
  const ky = 111_200, kx = ky * Math.cos((lat * Math.PI) / 180);
  return ([lon, la]: [number, number]): [number, number] => [lon * kx, la * ky];
};

function toSegments(lines: Line[], x: number, y: number): number {
  let best = Infinity;
  for (const line of lines) {
    for (let i = 1; i < line.length; i++) {
      const ax = line[i - 1][0] - x, ay = line[i - 1][1] - y;
      const dx = line[i][0] - line[i - 1][0], dy = line[i][1] - line[i - 1][1], long = dx * dx + dy * dy;
      const t = long === 0 ? 0 : Math.min(1, Math.max(0, -(ax * dx + ay * dy) / long));
      best = Math.min(best, Math.hypot(ax + t * dx, ay + t * dy));
    }
  }
  return best;
}

/** Metres from a point to the nearest place of the line. */
export function metresToLines(lines: Line[], lat: number, lon: number): number {
  const m = flat(lat);
  return toSegments(lines.map((l) => l.map(m)), ...m([lon, lat]));
}

const lengthOf = (lines: Line[]) =>
  lines.reduce((sum, l) => sum + l.reduce((n, p, i) => (i ? n + Math.hypot(p[0] - l[i - 1][0], p[1] - l[i - 1][1]) : 0), 0), 0);

/** The share of [lines], by length, that lies within [band] of [others]. */
function shareNear(lines: Line[], others: Line[], band: number, length: number): number {
  const step = length / STEPS;
  let near = 0, all = 0;
  for (const line of lines) {
    for (let i = 1; i < line.length; i++) {
      const [ax, ay] = line[i - 1], [bx, by] = line[i], long = Math.hypot(bx - ax, by - ay);
      const n = Math.ceil(long / step);
      for (let k = 0; k < n; k++) {
        const t = (k + 0.5) / n;
        all += long / n;
        if (toSegments(others, ax + t * (bx - ax), ay + t * (by - ay)) <= band) near += long / n;
      }
    }
  }
  return all === 0 ? 0 : near / all;
}

/**
 * How well a drawn line follows a range, 0 to 1: 2PR / (P + R), where P is the share of the drawn line that is by the
 * range and R the share of the range that is by the drawn line. So neither a short piece nor a line across the whole
 * map earns everything. The direction doesn't matter.
 */
export function lineShare(range: Line[], drawn: Line): number {
  const m = flat(range[0][0][1]);
  const own = range.map((l) => l.map(m)), given = [drawn.map(m)];
  const length = lengthOf(own), said = lengthOf(given);
  if (said === 0) return 0;
  const band = bandOf(length);
  const p = shareNear(given, own, band, said), r = shareNear(own, given, band, length);
  return p + r === 0 ? 0 : (2 * p * r) / (p + r);
}
