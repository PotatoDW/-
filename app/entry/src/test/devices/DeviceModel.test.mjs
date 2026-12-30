// Node 24. Run the production model without loading HarmonyOS native kits.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';

const read = path => readFileSync(new URL('../../main/ets/' + path, import.meta.url), 'utf8');
const source = read('core/Api.ets').replace(/^import .*$/gm, '') +
  '\nconst util = { generateRandomUUID: () => crypto.randomUUID() };\n' +
  read('devices/DeviceModel.ets').replace(/^import .*$/gm, '');
const { deviceModel, ApiError } = await import('data:text/javascript;base64,' +
  Buffer.from(stripTypeScriptTypes(source)).toString('base64'));
const flush = () => new Promise(resolve => setImmediate(resolve));
const device = { deviceId: 'dev-01', dormId: 'd-403', name: '403 宿舍网关', online: true,
  temperatureC: 26.5, stale: false, lampStatus: false, reportedAt: '2026-12-30T14:10:00+08:00' };
const command = { commandId: 'cmd-01', deviceId: device.deviceId, status: 'PENDING',
  targetOn: true, updatedAt: device.reportedAt, reason: null };

async function setup(t) {
  const api = {
    rows: [device], posts: [], gets: [], result: command,
    async get(path) {
      this.gets.push(path);
      if (path === '/dorms/d-403/devices') return this.rows;
      assert.equal(path, '/commands/cmd-01');
      return this.result;
    },
    async post(path, body) {
      assert.equal(path, '/devices/dev-01/commands');
      this.posts.push({ ...body });
      if (this.fail) throw this.fail;
      return this.result;
    }
  };
  const model = deviceModel(api, 'd-403');
  t.after(() => model.leave());
  model.enter(() => {});
  await flush();
  return { api, model, action: () => model.actions.get(device.deviceId) };
}

test('empty, nullable, offline, stale and changed readings', async t => {
  const { api, model } = await setup(t);
  api.rows = [];
  model.refresh();
  await flush();
  assert.deepEqual(model.devices, []);
  assert.equal(model.error, '');
  for (const online of [null, false]) {
    api.rows = [{ ...device, online, temperatureC: null, reportedAt: null, lampStatus: null }];
    model.refresh();
    await flush();
    model.send(device.deviceId, true);
    assert.deepEqual(model.devices, api.rows);
    assert.equal(api.posts.length, 0);
  }
  api.rows = [{ ...device, stale: true, temperatureC: 29 }];
  model.refresh();
  await flush();
  assert.equal(model.devices[0].reportedAt, device.reportedAt);
  assert.equal(model.devices[0].temperatureC, 29);
  assert.equal(model.devices[0].stale, true);
});

test('network failure preserves old data, forbidden clears it, no fallback', async t => {
  const { api, model } = await setup(t);
  api.get = async () => { throw new ApiError(0, '断网'); };
  model.refresh();
  await flush();
  assert.equal(model.error, '断网');
  assert.equal(model.devices[0].lampStatus, false);
  api.get = async () => { throw new ApiError(403, 'Forbidden'); };
  model.refresh();
  await flush();
  assert.match(model.error, /无权/);
  assert.deepEqual(model.devices, []);
});

test('duplicate tap blocked, uncertain POST retries with identical ID and target', async t => {
  const { api, model, action } = await setup(t);
  api.fail = new ApiError(0, '断网');
  model.send(device.deviceId, true);
  model.send(device.deviceId, false);
  await flush();
  model.send(device.deviceId, false);
  assert.equal(api.posts.length, 1);
  assert.equal(action().retry, true);
  api.fail = null;
  model.retry(device.deviceId);
  model.retry(device.deviceId);
  await flush();
  assert.equal(api.posts.length, 2);
  assert.deepEqual(api.posts[1], api.posts[0]);
  assert.ok(api.posts[0].clientRequestId);
  assert.equal(api.posts[0].commandName, 'switchLamp');
  assert.equal(api.posts[0].onOff, true);
  assert.match(action().label(), /执行中/);
  assert.equal(model.devices[0].lampStatus, false);
});

test('ACK alone stays pending, confirmed re-reads the device', async t => {
  const { api, model, action } = await setup(t);
  model.send(device.deviceId, true);
  await flush();
  api.result = { ...command, status: 'ACKED' };
  model.refresh();
  await flush();
  assert.match(action().label(), /状态待确认/);
  assert.equal(model.devices[0].lampStatus, false);
  assert.ok(action().locked());
  api.rows = [{ ...device, lampStatus: true }];
  api.result = { ...command, status: 'CONFIRMED' };
  model.refresh();
  await flush();
  assert.match(action().label(), /已确认/);
  assert.equal(model.devices[0].lampStatus, true);
  assert.equal(action().locked(), false);
});

for (const status of ['TIMEOUT', 'FAILED']) {
  test(status + ' keeps the reported value and releases controls', async t => {
    const { api, model, action } = await setup(t);
    model.send(device.deviceId, true);
    await flush();
    api.result = { ...command, status, reason: status === 'FAILED' ? '拒绝' : null };
    model.refresh();
    await flush();
    assert.match(action().label(), status === 'FAILED' ? /失败.*拒绝/ : /超时/);
    assert.equal(action().locked(), false);
    assert.equal(model.devices[0].lampStatus, false);
  });
}

test('exit cancels polling, same session resumes, different session isolates', async t => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const { api, model } = await setup(t);
  model.send(device.deviceId, true);
  await flush();
  t.mock.timers.tick(2000);
  await flush();
  assert.equal(api.gets.length, 2);
  model.leave();
  t.mock.timers.tick(60000);
  assert.equal(api.gets.length, 2);
  assert.equal(deviceModel(api, 'd-403'), model);
  assert.notEqual(deviceModel({ ...api }, 'd-403'), model);
  model.enter(() => {});
  await flush();
  assert.equal(api.gets.at(-1), '/commands/cmd-01');
  assert.equal(api.posts.length, 1);
});

test('early report does not confirm, events deduplicate and match business IDs', async t => {
  const { api, model, action } = await setup(t);
  model.send(device.deviceId, true);
  await flush();
  api.rows = [{ ...device, lampStatus: true }];
  const event = { eventId: 'e1', resourceId: device.deviceId, type: 'device.updated' };
  model.onEvent(event);
  model.onEvent(event);
  model.onEvent({ ...event, eventId: 'e2', resourceId: 'other' });
  await flush();
  assert.equal(api.gets.length, 2);
  assert.equal(model.devices[0].lampStatus, true);
  assert.ok(action().pending());
  api.result = { ...command, status: 'CONFIRMED' };
  model.onEvent({ eventId: 'e3', type: 'command.updated', resourceId: 'cmd-01' });
  await flush();
  assert.match(action().label(), /已确认/);
});

test('409 refreshes device and does not repeat POST', async t => {
  const { api, model, action } = await setup(t);
  api.fail = new ApiError(409, 'Conflict');
  model.send(device.deviceId, true);
  await flush();
  assert.match(action().error, /冲突/);
  assert.equal(api.gets.length, 2);
  assert.equal(api.posts.length, 1);
});

test('mismatched command cannot confirm another device', async t => {
  const { api, model, action } = await setup(t);
  api.result = { ...command, deviceId: 'other', status: 'CONFIRMED' };
  model.send(device.deviceId, true);
  await flush();
  assert.equal(action().command, null);
  assert.match(action().error, /不匹配/);
});
