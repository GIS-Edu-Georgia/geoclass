import { iou } from './timelapse';

// A glacier as an area on the map: how far a touch is from it and how well a drawn outline fits.

/** A closed line of [lon, lat], as in GeoJSON, without the first point again at the end. */
export type Ring = [number, number][];

/** Overlap over union: all the points from the second number, none up to the first. An outline by finger is rough. */
const NONE = 0.1, FULL = 0.5;

/** Metres from a point to the nearest edge of the rings; 0 inside one. Flat, which over a few kilometres is enough. */
export function metresFrom(rings: Ring[], lat: number, lon: number): number {
  const ky = 111_200, kx = ky * Math.cos((lat * Math.PI) / 180);
  let best = Infinity;
  for (const ring of rings) {
    let inside = false;
    for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      const [ax, ay] = [(ring[j][0] - lon) * kx, (ring[j][1] - lat) * ky];
      const [bx, by] = [(ring[i][0] - lon) * kx, (ring[i][1] - lat) * ky];
      if (ay > 0 !== by > 0 && ax + ((0 - ay) / (by - ay)) * (bx - ax) > 0) inside = !inside;
      const [dx, dy] = [bx - ax, by - ay], long = dx * dx + dy * dy;
      const t = long === 0 ? 0 : Math.min(1, Math.max(0, -(ax * dx + ay * dy) / long));
      best = Math.min(best, Math.hypot(ax + t * dx, ay + t * dy));
    }
    if (inside) return 0;
  }
  return best;
}

/** How much of the points for the outline a drawn one earns, 0 to 1. */
export function drawnShare(rings: Ring[], drawn: Ring): number {
  const turned = (r: Ring) => r.map(([lon, lat]) => [lat, lon] as [number, number]);
  const fit = iou(rings.map(turned), [turned(drawn)], 400);
  return Math.min(1, Math.max(0, (fit - NONE) / (FULL - NONE)));
}
