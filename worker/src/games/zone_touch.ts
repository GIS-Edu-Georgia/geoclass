import worldFile from '../../../assets/zones/touch.bin';
import georgiaFile from '../../../assets/zones_ge/touch.bin';

/** The bits of a cell, in the order of COLOURS in tool/zones/build_zone_maps.py and of lib/zones/zones.dart. */
export const TOUCH_ZONES = [
  'taiga', 'tundra', 'mediterranean', 'rainforest', 'equatorial', 'desert', 'ice', 'reefs', 'savanna', 'steppe', 'wetlands',
  'broadleaf',
];

/** The same for the map of Georgia: tool/zones/build_georgia_zones.py and lib/zones/georgia.dart. */
export const GEORGIA_ZONES = ['ge_colchis', 'ge_dry', 'ge_forest', 'ge_msteppe', 'ge_subalpine', 'ge_alpine', 'ge_nival'];

/** A finger may miss by no more than this, in widths of the map; the same in the app (lib/zones/zone_touch.dart). */
export const MAX_NEAR = 0.025;

type Grid = { width: number; height: number; cells: DataView };
const read = new Map<ArrayBuffer, Grid>();

/** The app's own map of what lies where: width and height, then the cells compressed. */
async function grid(file: ArrayBuffer): Promise<Grid> {
  let known = read.get(file);
  if (!known) {
    const head = new DataView(file);
    const raw = new Response(file.slice(4)).body!.pipeThrough(new DecompressionStream('deflate'));
    const cells = new DataView(await new Response(raw).arrayBuffer());
    known = { width: head.getUint16(0, true), height: head.getUint16(2, true), cells };
    read.set(file, known);
  }
  return known;
}

/**
 * Whether [zone] lies no farther than [near] from the point, which is told from 0 to 1 from the north-west corner of
 * the map. The app works it out in the same way (ZoneTouch.hits), to explain the answer at once.
 */
export async function touches(zone: string, x: number, y: number, near: number): Promise<boolean> {
  const georgia = GEORGIA_ZONES.includes(zone);
  const { width, height, cells } = await grid(georgia ? georgiaFile : worldFile);
  const bit = (georgia ? GEORGIA_ZONES : TOUCH_ZONES).indexOf(zone);
  const has = (cx: number, cy: number) =>
    cx >= 0 && cy >= 0 && cx < width && cy < height && ((cells.getUint16((cy * width + cx) * 2, true) >> bit) & 1) === 1;
  const cx = x * width - 0.5;
  const cy = y * height - 0.5;
  const r = Math.max(0.5, Math.min(near, MAX_NEAR) * width);
  for (let j = Math.ceil(cy - r); j <= Math.floor(cy + r); j++) {
    for (let i = Math.ceil(cx - r); i <= Math.floor(cx + r); i++) {
      if ((i - cx) ** 2 + (j - cy) ** 2 <= r * r && has(i, j)) return true;
    }
  }
  return has(Math.floor(x * width), Math.floor(y * height));
}
