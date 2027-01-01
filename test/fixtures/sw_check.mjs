// Runs web/sw.js with a stand-in for the browser (test/map_page_test.dart).
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const origin = 'https://geoclass.test';
const kept = new Map([
  ['geoclass-v2', new Map([`${origin}/main.dart.js`, `${origin}/tiles/v1/7/79/47.webp`].map((u) => [u, new Response('old')]))],
]);
const urlOf = (r) => (typeof r === 'string' ? r : r.url);
const open = async (name) => {
  if (!kept.has(name)) kept.set(name, new Map());
  const files = kept.get(name);
  return {
    match: async (r) => files.get(urlOf(r)),
    put: async (r, response) => void files.set(urlOf(r), response),
    keys: async () => [...files.keys()].map((url) => ({ url })),
    delete: async (r) => files.delete(urlOf(r)),
  };
};
let reloads = 0;
const on = {};
const self = {
  location: { origin },
  skipWaiting() {},
  addEventListener: (type, fn) => (on[type] = fn),
  clients: { claim: async () => {}, matchAll: async () => [{ url: origin, navigate: async () => void reloads++ }] },
};
vm.runInNewContext(readFileSync('web/sw.js', 'utf8'), {
  self,
  URL,
  Promise,
  setTimeout: (fn, ms) => setTimeout(fn, ms).unref(),
  fetch: async () => new Response('new'),
  caches: { open, keys: async () => [...kept.keys()], delete: async (name) => kept.delete(name) },
});

async function send(type, event = {}) {
  const waits = [];
  let answer;
  on[type]({ ...event, waitUntil: (p) => waits.push(p), respondWith: (p) => (answer = p) });
  const response = await answer;
  await Promise.all(waits);
  await new Promise((r) => setTimeout(r));
  return response;
}
const get = (path) => send('fetch', { request: { method: 'GET', url: origin + path } });

await send('activate');
const files = kept.get('geoclass-v2');
assert.ok(files.has(`${origin}/main.dart.js`), 'the app stays available offline');
assert.ok(!files.has(`${origin}/tiles/v1/7/79/47.webp`), 'tiles kept by the older worker are cleared');
assert.equal(reloads, 0, 'open pages are not reloaded for that');

assert.equal(await (await get('/version.json')).text(), 'new');
assert.ok(files.has(`${origin}/version.json`));
assert.equal(await get('/tiles/v1/8/159/95.webp'), undefined, 'a tile is left to the browser');
assert.ok(!files.has(`${origin}/tiles/v1/8/159/95.webp`));
