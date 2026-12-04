'use strict';
/* Вход через VK Play (сборка игры для магазина VK Play, godot/scripts/store.gd).
   Игровой центр VK Play запускает игру с --sz_pers_id=<ID игрока> --sz_token=<одноразовый код> («проброс авторизации»
   в кабинете, раздел «Дистрибутивы»). Игра шлёт их сюда (POST /api/vkplay/login), мы спрашиваем VK Play, настоящие ли они
   (GAS: https://vkplay.ru/app/<ID игры>/gas — documentation.vkplay.ru, «Авторизация ИЦ»), и пускаем игрока в его
   аккаунт CivCity. Аккаунт заводится сам при первом входе: почты и пароля у него нет (в поле почты — vkplay:<ID>,
   по нему нельзя войти паролем или сбросить пароль), город, бои, друзья и союзы — как у всех.
   Одноразовый код VK Play проверяет только один раз: второй вопрос с тем же кодом — ошибка.

   Настройки — в /etc/civcity.env: VKPLAY_APP (ID игры, GMRID из «Системных свойств» кабинета) и VKPLAY_SECRET
   («Секрет для API игр» там же). Без них вход отвечает 503. VKPLAY_GAS — другой адрес проверки (только для проверок). */
const crypto = require('crypto');

// подпись запроса к VK Play: параметры по алфавиту «имя=значение» подряд, в конце секрет, md5 (калькулятор подписей VK Play)
function sign(params, secret) {
  const s = Object.keys(params).sort().map(k => `${k}=${params[k]}`).join('');
  return crypto.createHash('md5').update(s + secret, 'utf8').digest('hex');
}

const IPV4 = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/;
const ipv4 = ip => {
  const s = String(ip || '').replace(/^::ffff:/, '');
  return IPV4.test(s) ? s : '';
};

function install({ db, routes, json, limited, Fail, ipOf, openSession, users, env = process.env, fetchImpl = (...a) => fetch(...a), timeoutMs = 10e3 }) {
  db.exec(`CREATE TABLE IF NOT EXISTS vkplay_users (
    uid TEXT PRIMARY KEY,
    user_id INTEGER NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
    created INTEGER NOT NULL
  )`);
  const byUid = db.prepare('SELECT user_id FROM vkplay_users WHERE uid = ?');
  const link = db.prepare('INSERT OR IGNORE INTO vkplay_users (uid, user_id, created) VALUES (?, ?, ?)');

  // спросить VK Play, настоящий ли вход; true — да, иначе Fail с понятной игроку причиной
  async function check(app, secret, uid, hash, ip) {
    const params = { appid: app, hash, uid };
    if (ip) params.ip = ip;
    const qs = new URLSearchParams({ uid, hash });
    if (ip) qs.set('ip', ip);
    qs.set('sign', sign(params, secret));
    const base = String(env.VKPLAY_GAS || 'https://vkplay.ru').replace(/\/+$/, '');
    let d;
    try {
      const r = await fetchImpl(`${base}/app/${encodeURIComponent(app)}/gas?${qs}`, { signal: AbortSignal.timeout(timeoutMs) });
      d = await r.json();
    } catch (e) {
      console.error('vkplay gas:', e.message);
      throw new Fail(502, 'VK Play сейчас не отвечает — попробуйте ещё раз через минуту');
    }
    if (d && d.status === 'ok') return true;
    const code = Number(d && d.errcode), msg = String((d && d.errmsg) || '');
    console.error('vkplay gas error:', code, msg);
    if (code === 10) throw new Fail(401, 'Вход через VK Play устарел — перезапустите игру из Игрового центра VK Play');
    if (code === 40) throw new Fail(403, 'Аккаунт VK Play заблокирован');
    throw new Fail(502, 'VK Play не подтвердил вход — перезапустите игру из Игрового центра VK Play');
  }

  routes['POST /api/vkplay/login'] = async (req) => {
    const app = String(env.VKPLAY_APP || '').trim(), secret = String(env.VKPLAY_SECRET || '').trim();
    if (!app || !secret) throw new Fail(503, 'Вход через VK Play на сервере ещё не включён');
    const ip = ipOf(req);
    if (limited('vkplay:' + ip, 30, 600e3)) throw new Fail(429, 'Слишком много попыток, подождите 10 минут');
    const b = await json(req);
    const uid = String(b.uid == null ? '' : b.uid).trim();
    const hash = String(b.token == null ? '' : b.token).trim();
    if (!/^\d{1,20}$/.test(uid) || !/^[\x21-\x7e]{1,512}$/.test(hash)) throw new Fail(400, 'Неверный вход VK Play');
    await check(app, secret, uid, hash, ipv4(ip));
    let row = byUid.get(uid);
    if (!row) {
      // первый вход: аккаунт без почты и пароля (users.add вернёт уже заведённый, если два входа пришли разом)
      link.run(uid, users.add(`vkplay:${uid}`), Date.now());
      row = byUid.get(uid);
    }
    const userId = Number(row.user_id);
    users.seen(userId);
    return { token: openSession(userId, req.headers['user-agent']), email: `vkplay:${uid}`, vkplay: true };
  };
}

module.exports = { install, sign };
