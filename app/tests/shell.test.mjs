// Node 24 host tests. Load the app's ArkTS logic with only the platform network layer substituted.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { registerHooks, stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

registerHooks({
  resolve(specifier, context, next) {
    if (specifier === '@kit.NetworkKit') {
      return { url: 'data:text/javascript,export const {webSocket,http}=globalThis.kit;', shortCircuit: true };
    }
    if (context.parentURL?.endsWith('.ets') && specifier.startsWith('.')) {
      return next(specifier + '.ets', context);
    }
    return next(specifier, context);
  },
  load(url, context, next) {
    if (!url.endsWith('.ets')) return next(url, context);
    const source = stripTypeScriptTypes(readFileSync(new URL(url), 'utf8'), { mode: 'transform' });
    return { format: 'module', shortCircuit: true, source };
  }
});

const sockets = [];
let respond;
class Socket {
  handlers = new Map();
  on(type, cb) { this.handlers.set(type, cb); }
  off(type) { this.handlers.delete(type); }
  emit(type, value) { this.handlers.get(type)?.(undefined, value); }
  async connect(url, options) { this.url = url; this.options = options; return true; }
  async close() { this.closed = true; }
}
globalThis.kit = {
  webSocket: { createWebSocket() { const s = new Socket(); sockets.push(s); return s; } },
  http: {
    RequestMethod: { GET: 'GET', POST: 'POST' }, HttpDataType: { STRING: 'string' },
    createHttp() { return { request: (url, options) => respond(url, options), destroy() {} }; }
  }
};
const { routes, caption, Page, roomLabel } = await import('../entry/src/main/ets/shell/Routes.ets');
const { Api } = await import('../entry/src/main/ets/core/Api.ets');
const { signIn } = await import('../entry/src/main/ets/account/Account.ets');

test('role and room determine permitted routes, including accounts without a room', () => {
  for (const role of ['STUDENT', 'LEADER']) {
    assert.deepEqual(routes(role, 'd-403'), ['home', 'devices', 'tickets', 'inbox', 'profile']);
    assert.deepEqual(routes(role, null), ['home', 'inbox', 'profile']);
  }
  for (const role of ['MANAGER', 'TECHNICIAN']) {
    assert.deepEqual(routes(role, null), ['home', 'tickets', 'inbox', 'profile']);
  }
  assert.equal(caption(Page.Tickets, 'MANAGER'), '派单');
  assert.equal(caption(Page.Tickets, 'TECHNICIAN'), '工单');
  assert.deepEqual(routes('ADMIN', null), ['home', 'inbox', 'profile']);
  assert.deepEqual(routes('UNRECOGNIZED', 'd-403'), ['home', 'profile']);
  assert.equal(roomLabel('d-403'), '403 室');
  assert.equal(roomLabel(null), '暂未绑定宿舍');
});

test('late response from an old login cannot sign out the next account', async () => {
  let release;
  let expired = 0;
  const old = new Api('http://localhost', () => expired++);
  old.setToken('old', 3600);
  respond = () => new Promise(resolve => { release = resolve; });
  const pending = old.get('/me');
  old.close();
  const current = new Api('http://localhost', () => expired++);
  current.setToken('new', 3600);
  try {
    release({ responseCode: 401, result: '' });
    await assert.rejects(pending, { status: 401 });
    assert.equal(expired, 0);
    respond = async () => ({ responseCode: 401, result: '' });
    await assert.rejects(current.get('/me'), { status: 401 });
    await assert.rejects(current.get('/me'), { status: 401 });
    assert.equal(expired, 1);
  } finally {
    current.close();
  }
});

test('one authorized socket, scoped subscriptions, deduplication, reconnect and expiry', async t => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] });
  let expired = 0;
  const api = new Api('https://example.invalid/', () => expired++);
  api.setToken('sandbox', 10);
  const status = [];
  const updates = [];
  api.events.onStatus(value => status.push(value));
  const remove = api.events.subscribe(event => updates.push(event.eventId));
  api.resume();
  api.resume();
  const socket = sockets[0];
  assert.equal(sockets.length, 1);
  assert.equal(socket.url, 'wss://example.invalid/ws/v1');
  assert.equal(socket.options.header.Authorization, 'Bearer sandbox');
  socket.emit('open');
  const packet = { type: 'device.updated', eventId: 'a', resourceId: 'dev-01', occurredAt: '2026-12-30T00:00:00Z' };
  socket.emit('message', '{');
  socket.emit('message', JSON.stringify(packet));
  socket.emit('message', JSON.stringify(packet));
  socket.emit('close');
  t.mock.timers.tick(2000);
  assert.equal(sockets.length, 2);
  sockets[1].emit('open');
  sockets[1].emit('message', JSON.stringify(packet));
  remove();
  sockets[1].emit('message', JSON.stringify({ ...packet, eventId: 'b' }));
  assert.deepEqual(updates, ['a']);
  assert.deepEqual(status, [false, true, false, true]);
  sockets[1].emit('error');
  api.events.disconnect();
  t.mock.timers.tick(9000);
  assert.equal(expired, 1);
  assert.equal(sockets.length, 2);
  assert.equal(sockets[1].closed, true);
});

test('unavailable cloud service never produces mock data', async () => {
  const api = new Api('http://localhost', () => {});
  respond = async () => ({ responseCode: 404, result: '<html/>' });
  await assert.rejects(api.get('/devices'), { status: 404 });
  api.close();
});

test('sandbox: six real logins and identity requests through shared API', {
  skip: !process.env.DORMLINK_TEST_PORT || !process.env.DORMLINK_DEMO_PASSWORD
}, async () => {
  const port = Number(process.env.DORMLINK_TEST_PORT);
  assert.ok(Number.isInteger(port) && port > 0 && port < 65536);
  respond = async (url, { method, header, extraData }) => {
    const response = await fetch(url, { method, headers: header, body: extraData, redirect: 'error' });
    return { responseCode: response.status, result: await response.text() };
  };
  for (const [name, role, dorm] of [
    ['stu403','STUDENT','d-403'], ['manager','MANAGER',null], ['lead403','LEADER','d-403'],
    ['repair','TECHNICIAN',null], ['admin','ADMIN',null], ['stu404','STUDENT','d-404']
  ]) {
    const api = new Api('http://127.0.0.1:' + port, () => {});
    try {
      const user = await signIn(api, name, process.env.DORMLINK_DEMO_PASSWORD);
      assert.deepEqual(user.roles, [role]);
      assert.equal(user.dormId, dorm);
      assert.equal(routes(role, dorm).includes(Page.Devices), !!dorm);
    } finally {
      api.close();
    }
  }
});
