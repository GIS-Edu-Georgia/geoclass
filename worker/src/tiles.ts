// GeoClass's own base map of Georgia (tool/tiles), kept in R2 as packs of 16 x 16 tiles.
//
//   GET /tiles/v1/<z>/<x>/<y>.webp
//
// A pack starts with 256 pairs of little-endian uint32: offset and length of the tile (x & 15) * 16 + (y & 15),
// length 0 where there is none. A redrawn map gets a new version, so a tile never changes and is cached for a year.

const TILE = /^\/tiles\/v(\d{1,3})\/(\d{1,2})\/(\d{1,6})\/(\d{1,6})\.webp$/;
const HEAD = 256 * 8;
const KEPT = 64;

/** Heads of the packs asked for lately, so that most tiles take one read of R2 and not two. */
const heads = new Map<string, DataView>();

function notFound(): Response {
  return new Response('not found', {
    status: 404,
    headers: {
      'Content-Type': 'text/plain',
      'Cache-Control': 'no-store',
      'X-Content-Type-Options': 'nosniff',
      'Access-Control-Allow-Origin': '*',
    },
  });
}

/** Where a tile is kept, or null when the path isn't a tile's. */
export function tilePlace(pathname: string): { key: string; index: number } | null {
  const m = TILE.exec(pathname);
  if (!m) return null;
  const [version, z, x, y] = m.slice(1).map(Number);
  if (z > 20 || x >= 2 ** z || y >= 2 ** z) return null;
  return { key: `tiles/v${version}/${z}/${x >> 4}-${y >> 4}.pack`, index: (x & 15) * 16 + (y & 15) };
}

async function head(env: Env, key: string): Promise<DataView | null> {
  const kept = heads.get(key);
  if (kept) return kept;
  const object = await env.AREAS.get(key, { range: { offset: 0, length: HEAD } });
  if (!object) return null;
  const view = new DataView(await object.arrayBuffer());
  if (view.byteLength < HEAD) return null;
  if (heads.size >= KEPT) heads.delete(heads.keys().next().value!);
  heads.set(key, view);
  return view;
}

export async function serveTile(request: Request, env: Env, url: URL): Promise<Response> {
  if (request.method !== 'GET' && request.method !== 'HEAD') {
    return new Response(null, { status: 405, headers: { Allow: 'GET, HEAD' } });
  }
  const place = tilePlace(url.pathname);
  if (!place) return notFound();
  const list = await head(env, place.key);
  if (!list) return notFound();
  const offset = list.getUint32(place.index * 8, true);
  const length = list.getUint32(place.index * 8 + 4, true);
  if (!length) return notFound();
  const object = await env.AREAS.get(place.key, { range: { offset, length } });
  if (!object) return notFound();
  return new Response(request.method === 'HEAD' ? null : object.body, {
    headers: {
      'Content-Type': 'image/webp',
      'Content-Length': String(length),
      'Cache-Control': 'public, max-age=31536000, immutable',
      'X-Content-Type-Options': 'nosniff',
      // The Android app reads these too; nothing here is private.
      'Access-Control-Allow-Origin': '*',
      ETag: `"${place.key}-${place.index}"`,
    },
  });
}
