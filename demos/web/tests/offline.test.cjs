// Execute the worker's event handlers, without a browser or DOM.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const workerPath = path.join(__dirname, '../public/sw.js');

function worker({ failAsset = false } = {}) {
  const listeners = {}, stores = new Map();
  const caches = {
    async open(name) {
      if (!stores.has(name)) stores.set(name, new Map());
      const data = stores.get(name);
      return {
        async addAll(urls) {
          if (failAsset) throw Error('Missing photo');
          for (const url of urls) data.set(url, new Response('cached:' + url));
        },
        async match(url) { return data.get(typeof url === 'string' ? url : url.url)?.clone(); }
      };
    },
    async keys() { return [...stores.keys()]; },
    async delete(key) { return stores.delete(key); }
  };
  const self = { registration: { scope: 'https://team.example/demo/' }, addEventListener(name, fn) { listeners[name] = fn; } };
  vm.runInNewContext(fs.readFileSync(workerPath, 'utf8'), { self, caches, URL, Response, fetch: async () => { throw Error('offline'); } });
  return {
    stores,
    async event(name) { let pending; listeners[name]({ waitUntil(p) { pending = p; } }); await pending; },
    request(url, method = 'GET', mode = 'navigate') {
      let result;
      listeners.fetch({ request: { url, method, mode }, respondWith(p) { result = p; } });
      return result;
    }
  };
}

test('offline navigation and image resolve under a non-root hosting path', async () => {
  assert.ok(fs.existsSync(workerPath), 'An offline worker is required');
  const w = worker(); await w.event('install');
  assert.equal(await (await w.request('https://team.example/demo/')).text(), 'cached:https://team.example/demo/index.html');
  assert.equal(await (await w.request('https://team.example/demo/assets/prototype-oct14.jpg', 'GET', 'no-cors')).text(), 'cached:https://team.example/demo/assets/prototype-oct14.jpg');
  assert.equal(w.request('https://other.example/demo/index.html'), undefined);
  assert.equal(w.request('https://team.example/private.txt'), undefined);
  assert.equal(w.request('https://team.example/demo/missing.html'), undefined);
  assert.equal(w.request('https://team.example/demo/', 'POST'), undefined);
});

test('activation deletes only previous caches owned by this scope', async () => {
  assert.ok(fs.existsSync(workerPath), 'An offline worker is required');
  const w = worker(); await w.event('install');
  const current = [...w.stores.keys()][0];
  const old = current.replace(/[^:]+$/, 'old');
  w.stores.set(old, new Map());
  w.stores.set('another-app', new Map());
  w.stores.set('smartify-demo:https://team.example/other/:old', new Map());
  await w.event('activate');
  assert.ok(w.stores.has(current));
  assert.ok(!w.stores.has(old));
  assert.ok(w.stores.has('another-app'));
  assert.ok(w.stores.has('smartify-demo:https://team.example/other/:old'));
});

test('missing assets reject installation rather than replacing the working release', async () => {
  assert.ok(fs.existsSync(workerPath), 'An offline worker is required');
  const w = worker({ failAsset: true });
  w.stores.set('working-old-release', new Map());
  await assert.rejects(w.event('install'), /Missing photo/);
  assert.ok(w.stores.has('working-old-release'));
});
