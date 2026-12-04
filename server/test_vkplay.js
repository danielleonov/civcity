'use strict';
// Проверка входа через VK Play: node server/test_vkplay.js (без сети — ответы VK Play подменены)
const assert = require('assert');
const { DatabaseSync } = require('node:sqlite');
const vkplay = require('./vkplay');

// подпись — как в калькуляторе подписей VK Play (documentation.vkplay.ru/calc, «Проверка авторизации»)
assert.strictEqual(vkplay.sign({ appid: '222', hash: 'hh', ip: '1.2.3.4', uid: '111' }, 'sec'), '538241f3721d5fded13556c0ec432a45');

class Fail extends Error { constructor(status, msg) { super(msg); this.status = status; } }
const db = new DatabaseSync(':memory:');
db.exec(`PRAGMA foreign_keys = ON;
  CREATE TABLE users (id INTEGER PRIMARY KEY, email TEXT NOT NULL UNIQUE, pass TEXT NOT NULL, created INTEGER NOT NULL, last_seen INTEGER);`);
const users = {
  add: email => {
    const u = db.prepare('SELECT id FROM users WHERE email = ?').get(email);
    if (u) return Number(u.id);
    return Number(db.prepare('INSERT INTO users (email, pass, created) VALUES (?, ?, ?)').run(email, '!', Date.now()).lastInsertRowid);
  },
  seen: () => {},
};
let asked = [];
let answer = { status: 'ok' };
const env = { VKPLAY_APP: '52488', VKPLAY_SECRET: 'sec' };
const routes = {};
let sessions = 0;
vkplay.install({
  db, routes, Fail, env,
  json: async req => req.body,
  limited: () => false,
  ipOf: req => req.ip,
  openSession: uid => `tok${uid}-${++sessions}`,
  users,
  fetchImpl: async url => { asked.push(new URL(url)); return { json: async () => answer }; },
});
const login = (body, ip = '5.6.7.8') => routes['POST /api/vkplay/login']({ body, ip, headers: { 'user-agent': 'Godot' } });

(async () => {
  // первый вход — аккаунт заводится сам, запрос к VK Play подписан
  const a = await login({ uid: '111', token: 'hh' }, '1.2.3.4');
  assert.strictEqual(a.email, 'vkplay:111');
  assert.ok(a.token.startsWith('tok1-'));
  const u = asked[0];
  assert.strictEqual(u.origin + u.pathname, 'https://vkplay.ru/app/52488/gas');
  assert.strictEqual(u.searchParams.get('uid'), '111');
  assert.strictEqual(u.searchParams.get('hash'), 'hh');
  assert.strictEqual(u.searchParams.get('ip'), '1.2.3.4');
  assert.strictEqual(u.searchParams.get('sign'), vkplay.sign({ appid: '52488', hash: 'hh', ip: '1.2.3.4', uid: '111' }, 'sec'));
  // тот же игрок снова — тот же аккаунт, новая сессия
  const b = await login({ uid: 111, token: 'h2' });
  assert.ok(b.token.startsWith('tok1-') && b.token !== a.token);
  // другой игрок — другой аккаунт
  const c = await login({ uid: '222', token: 'h3' });
  assert.ok(c.token.startsWith('tok2-'));
  assert.strictEqual(db.prepare('SELECT COUNT(*) AS n FROM users').get().n, 2);
  // адрес не IPv4 — без ip, подпись без него
  await login({ uid: '222', token: 'h4' }, '2a00::1');
  assert.ok(!asked.at(-1).searchParams.has('ip'));
  assert.strictEqual(asked.at(-1).searchParams.get('sign'), vkplay.sign({ appid: '52488', hash: 'h4', uid: '222' }, 'sec'));
  // ошибки VK Play
  answer = { status: 'error', errcode: 10, errmsg: 'gas_otp_error' };
  await assert.rejects(login({ uid: '111', token: 'old' }), e => e.status === 401 && /перезапустите/.test(e.message));
  answer = { status: 'error', errcode: 40, errmsg: 'ban' };
  await assert.rejects(login({ uid: '111', token: 'x' }), e => e.status === 403);
  answer = { status: 'error', errcode: 0, errmsg: 'gas_invalid_sign' };
  await assert.rejects(login({ uid: '111', token: 'x' }), e => e.status === 502);
  // кривой запрос — до VK Play не доходит
  const n = asked.length;
  await assert.rejects(login({ uid: 'abc', token: 'x' }), e => e.status === 400);
  await assert.rejects(login({ uid: '1', token: '' }), e => e.status === 400);
  assert.strictEqual(asked.length, n);
  // VK Play не отвечает
  vkplay.install({ db, routes, Fail, env, json: async r => r.body, limited: () => false, ipOf: r => r.ip, openSession: () => 't', users,
    fetchImpl: async () => { throw new Error('timeout'); } });
  await assert.rejects(login({ uid: '111', token: 'x' }), e => e.status === 502 && /не отвечает/.test(e.message));
  // нет настроек на сервере
  vkplay.install({ db, routes, Fail, env: {}, json: async r => r.body, limited: () => false, ipOf: r => r.ip, openSession: () => 't', users, fetchImpl: async () => ({}) });
  await assert.rejects(login({ uid: '111', token: 'x' }), e => e.status === 503);
  console.log('vkplay OK');
})().catch(e => { console.error(e); process.exit(1); });
