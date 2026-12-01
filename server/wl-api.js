// Сервер синхронизации «Журнала тренировок» (Этап 5).
// Отдельный сервис: порт 3020, НЕ трогает taro-api (3010) и taro-bot.
// Хранит ТОЛЬКО зашифрованные blob — ключ (код группы) серверу неизвестен.
// Конфликт: побеждает более свежая запись (больше updatedAt).

const http = require('http');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const PORT = Number(process.env.PORT || 3020);
const DATA = process.env.WL_DATA || '/opt/wl/data';
const MAX_BODY = 2 * 1024 * 1024; // 2 МБ зашифрованного JSON

fs.mkdirSync(DATA, { recursive: true, mode: 0o700 });

// Имя файла — хэш кода группы. Сервер не знает сам код.
function fileFor(gid) {
  if (!/^[a-f0-9]{64}$/.test(gid || '')) return null;
  return path.join(DATA, gid + '.json');
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let raw = '';
    req.on('data', (c) => {
      raw += c.toString();
      if (raw.length > MAX_BODY) {
        reject(new Error('payload too large'));
        req.destroy();
      }
    });
    req.on('end', () => resolve(raw));
    req.on('error', reject);
  });
}

function json(res, code, obj) {
  const body = JSON.stringify(obj);
  res.writeHead(code, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    'Cache-Control': 'no-store',
  });
  res.end(body);
}

const server = http.createServer(async (req, res) => {
  try {
    const url = new URL(req.url, 'http://localhost');
    if (url.pathname === '/wl/health') {
      return json(res, 200, { ok: true, service: 'workoutlog-sync' });
    }

    if (req.method === 'POST' && url.pathname === '/wl/push') {
      const raw = await readBody(req);
      const reqJson = JSON.parse(raw);
      const gid = reqJson.gid;
      const file = fileFor(gid);
      if (!file) return json(res, 400, { error: 'bad gid' });
      const updated = Number(reqJson.updated) || 0;
      const blob = typeof reqJson.blob === 'string' ? reqJson.blob : '';
      const member = typeof reqJson.member === 'string' ? reqJson.member.slice(0, 100) : '';
      if (!blob) return json(res, 400, { error: 'empty blob' });

      let stored = null;
      if (fs.existsSync(file)) {
        try { stored = JSON.parse(fs.readFileSync(file, 'utf8')); } catch (_) {}
      }
      // Конфликт: свежая запись побеждает.
      if (stored && stored.updated > updated) {
        return json(res, 409, {
          error: 'newer-on-server',
          blob: stored.blob,
          updated: stored.updated,
        });
      }
      const rec = { blob, updated, member, pushedAt: new Date().toISOString() };
      fs.writeFileSync(file, JSON.stringify(rec), { mode: 0o600 });
      return json(res, 200, { ok: true, updated });
    }

    if (req.method === 'GET' && url.pathname === '/wl/pull') {
      const file = fileFor(url.searchParams.get('gid'));
      if (!file) return json(res, 400, { error: 'bad gid' });
      if (!fs.existsSync(file)) return json(res, 404, { error: 'not-found' });
      const stored = JSON.parse(fs.readFileSync(file, 'utf8'));
      return json(res, 200, {
        blob: stored.blob,
        updated: stored.updated,
        member: stored.member,
      });
    }

    return json(res, 404, { error: 'unknown-path' });
  } catch (e) {
    return json(res, 500, { error: String(e && e.message ? e.message : e) });
  }
});

server.listen(PORT, '127.0.0.1', () => {
  console.log('workoutlog-sync listening on 127.0.0.1:' + PORT);
});
