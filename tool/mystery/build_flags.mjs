// Draws the flags of the countries of the "mystery country" game small: node tool/mystery/build_flags.mjs <flag-icons>/flags/4x3
// flag-icons 7.10.0, MIT. Needs sharp, which is there with the Worker's packages (NODE_PATH or a link to worker/node_modules).
import { mkdirSync, readFileSync, readdirSync, unlinkSync } from 'node:fs';
import { createRequire } from 'node:module';
const sharp = createRequire(process.env.SHARP_FROM ?? import.meta.url)('sharp');
const root = new URL('../../assets/mystery/', import.meta.url).pathname;
const { countries } = JSON.parse(readFileSync(root + 'countries.json', 'utf8'));
mkdirSync(root + 'flags', { recursive: true });
const wanted = new Set(countries.map((c) => c.id + '.webp'));
for (const f of readdirSync(root + 'flags')) if (!wanted.has(f)) unlinkSync(`${root}flags/${f}`);
for (const c of countries) {
	const svg = readFileSync(`${process.argv[2]}/${c.iso.toLowerCase()}.svg`);
	await sharp(svg, { density: 72 }).resize(240, 180).webp({ quality: 85 }).toFile(`${root}flags/${c.id}.webp`);
}
console.log(countries.length, 'flags');
