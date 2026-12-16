// Builds assets/world.json, the world map of the map duel.
//
//   node tool/build_world.mjs ne_10m_admin_0_countries_ukr.geojson ne_50m_admin_0_countries.geojson
//
// Both files are Natural Earth's (public domain), from
// https://github.com/nvkelso/natural-earth-vector/tree/master/geojson
//
// The first is the map. Natural Earth's default file shows who holds a territory, so Crimea is in Russia there.
// It also publishes its data by the point of view of single countries; of these the Ukrainian one follows
// international recognition (checked 2026-12-16): Georgia and Ukraine whole, Transnistria in Moldova, one Cyprus,
// one Somalia. The ISO one leaves Crimea, Kashmir and others out altogether.
// The borders are the source's own: no shape is moved, cut, joined, simplified or left out. Coordinates are
// only rounded to 0.001 degree (about 100 m; the source is drawn for 1:10 000 000).
//
// The Golan Heights and Abyei are in no country of that file, and would show as sea. The two shapes of the
// default file that hold them are put under the map as plain land, without a border or a name.
//
// Which shapes are asked as countries is the source's answer too: those it classifies as countries by ISO 3166
// (FCLASS_ISO) and that are not part of another state. Two sovereign countries with an ISO code have a wrong
// class there (Norway, Saint Vincent and the Grenadines), so a "Sovereign country" with its own code counts as
// well. Everything else is drawn but not asked. Names are those of assets/countries.json.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';

const here = dirname(new URL(import.meta.url).pathname);
const [file, defaultFile] = process.argv.slice(2);
if (!file || !defaultFile) {
  console.error('usage: node tool/build_world.mjs ne_10m_admin_0_countries_ukr.geojson ne_50m_admin_0_countries.geojson');
  process.exit(1);
}
const names = JSON.parse(readFileSync(resolve(here, '../assets/countries.json'), 'utf8'));
const read = (path) => JSON.parse(readFileSync(path, 'utf8')).features;

const UNDER = ['ISR', 'SDN'];

const isCountry = (p) =>
  p.ADMIN === p.SOVEREIGNT &&
  (p.FCLASS_ISO === 'Admin-0 country' ||
  (p.TYPE === 'Sovereign country' && p.ISO_A2_EH !== '-99' && (p.ISO_A2 === '-99' || p.ISO_A2 === p.ISO_A2_EH)));

/** Whole thousandths of a degree: the first point, then steps. */
function pack(ring) {
  const out = [];
  let [px, py] = [0, 0];
  ring.forEach(([lon, lat], i) => {
    const [x, y] = [Math.round(lon * 1000), Math.round(lat * 1000)];
    if (i > 0 && x === px && y === py) return;
    out.push(x - px, y - py);
    [px, py] = [x, y];
  });
  return out;
}

/** Square kilometres on a sphere; holes are negative because they run the other way. */
function area(ring) {
  const rad = Math.PI / 180;
  let a = 0;
  for (let i = 1; i < ring.length; i++) {
    a += (ring[i][0] - ring[i - 1][0]) * rad * (2 + Math.sin(ring[i][1] * rad) + Math.sin(ring[i - 1][1] * rad));
  }
  return Math.abs((a * 6371 ** 2) / 2);
}

const polygonsOf = (g) => (g.type === 'MultiPolygon' ? g.coordinates : [g.coordinates]);

const world = read(file).map(({ properties: p, geometry: g }) => {
  const polygons = polygonsOf(g);
  const km2 = polygons.reduce((sum, [outer, ...holes]) => sum + area(outer) - holes.reduce((h, r) => h + area(r), 0), 0);
  const entry = { id: p.ADM0_A3, continent: p.CONTINENT, rings: polygons.flat().map(pack) };
  if (isCountry(p)) {
    const name = names[p.ISO_A2_EH];
    if (!name) throw new Error(`no name for ${p.ADMIN}`);
    Object.assign(entry, { en: name[0], ka: name[1], km2: Math.round(km2) });
  }
  return entry;
});
for (const { properties: p, geometry: g } of read(defaultFile)) {
  if (!UNDER.includes(p.ADM0_A3)) continue;
  world.push({ id: `under_${p.ADM0_A3}`, continent: p.CONTINENT, under: true, rings: polygonsOf(g).flat().map(pack) });
}
const out = resolve(here, '../assets/world.json');
writeFileSync(out, JSON.stringify(world));
console.log(`${world.length} shapes, ${world.filter((w) => w.en).length} countries`);
