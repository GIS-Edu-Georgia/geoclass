import { env, exports } from 'cloudflare:workers';
import { beforeAll, describe, expect, it } from 'vitest';
import { tilePlace } from '../src/tiles';

const get = (path: string, method = 'GET') => exports.default.fetch(`https://geoclass.test${path}`, { method });

/** A pack as tool/tiles/pack_tiles.py writes it. */
function pack(tiles: Record<number, Uint8Array>): Uint8Array {
  const head = new DataView(new ArrayBuffer(2048));
  const parts: Uint8Array[] = [new Uint8Array(head.buffer)];
  let at = 2048;
  for (const [i, tile] of Object.entries(tiles)) {
    head.setUint32(Number(i) * 8, at, true);
    head.setUint32(Number(i) * 8 + 4, tile.length, true);
    parts.push(tile);
    at += tile.length;
  }
  const all = new Uint8Array(at);
  let p = 0;
  for (const part of parts) {
    all.set(part, p);
    p += part.length;
  }
  return all;
}

beforeAll(async () => {
  // x 638 = 39 * 16 + 14, y 380 = 23 * 16 + 12
  await env.AREAS.put('tiles/v1/10/39-23.pack', pack({ 3: new Uint8Array([9, 9]), [14 * 16 + 12]: new Uint8Array([1, 2, 3]) }));
});

describe('base map tiles', () => {
  it('cuts the tile out of its pack and lets it be kept for a year', async () => {
    for (let i = 0; i < 2; i++) {
      const res = await get('/tiles/v1/10/638/380.webp');
      expect(res.status).toBe(200);
      expect(res.headers.get('Content-Type')).toBe('image/webp');
      expect(res.headers.get('Cache-Control')).toBe('public, max-age=31536000, immutable');
      expect(res.headers.get('Access-Control-Allow-Origin')).toBe('*');
      expect(new Uint8Array(await res.arrayBuffer())).toEqual(new Uint8Array([1, 2, 3]));
    }
  });

  it('answers HEAD without a body', async () => {
    const res = await get('/tiles/v1/10/638/380.webp', 'HEAD');
    expect(res.status).toBe(200);
    expect(await res.text()).toBe('');
  });

  it('is a 404, not kept, for a tile that is not in the pack or whose pack does not exist', async () => {
    for (const path of ['/tiles/v1/10/638/381.webp', '/tiles/v1/10/1/1.webp', '/tiles/v2/10/638/380.webp']) {
      const res = await get(path);
      expect(res.status, path).toBe(404);
      expect(res.headers.get('Cache-Control')).toBe('no-store');
    }
  });

  it('takes only tile paths and only reading', async () => {
    expect(tilePlace('/tiles/v1/10/638/380.webp')).toEqual({ key: 'tiles/v1/10/39-23.pack', index: 236 });
    for (const path of ['/tiles/v1/10/39-23.pack', '/tiles/v1/10/1024/0.webp', '/tiles/v1/99/1/1.webp', '/tiles/../areas/catalog.json']) {
      expect(tilePlace(path), path).toBeNull();
    }
    expect((await get('/tiles/v1/10/638/380.webp', 'POST')).status).toBe(405);
  });
});
