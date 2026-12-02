// Бот отзывов «Журнала тренировок» (02.12.2026).
// Опрос -> общее впечатление -> пожелания -> благодарность + код разблокировки.
// Отзывы пишет Паше в ТГ (чат ADMIN_CHAT, если задан); код выдаётся из списка.
// Отдельный сервис, НЕ трогает taro-api/taro-bot.

const https = require('https');
const fs = require('fs');
const path = require('path');

const TOKEN = process.env.WLB_TOKEN || '';
const ADMIN_ID = process.env.WLB_ADMIN_ID || '';
const API = 'https://api.telegram.org/bot' + TOKEN;
const DATA = process.env.WLB_DATA || '/opt/wlb/data';
const STATE_FILE = path.join(DATA, 'state.json');
const CODE_FILE = path.join(DATA, 'codes.json');

fs.mkdirSync(DATA, { recursive: true, mode: 0o700 });

// Коды разблокировки. Должны совпадать с Trial._codes в приложении.
// Выдаём по одному, по очереди; каждый код выдаётся один раз.
function loadCodes() {
  try {
    return JSON.parse(fs.readFileSync(CODE_FILE, 'utf8'));
  } catch (_) {
    return [
      { code: 'WSL-2026', used: false },
      { code: 'WL-TPOLOVO-2026', used: false },
      { code: 'WL-DIMA-2026', used: false },
      { code: 'WL-ANTON-2026', used: false },
      { code: 'WL-REVIEW-2026', used: false },
    ];
  }
}
function saveCodes(codes) {
  fs.writeFileSync(CODE_FILE, JSON.stringify(codes, null, 2), { mode: 0o600 });
}

function loadState() {
  try { return JSON.parse(fs.readFileSync(STATE_FILE, 'utf8')); }
  catch (_) { return {}; }
}
function saveState(s) {
  fs.writeFileSync(STATE_FILE, JSON.stringify(s, null, 2), { mode: 0o600 });
}

function tg(method, body) {
  return new Promise((resolve, reject) => {
    const data = JSON.stringify(body || {});
    const r = https.request(API + '/' + method, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Content-Length': Buffer.byteLength(data),
      },
    }, (res) => {
      let out = '';
      res.on('data', c => out += c);
      res.on('end', () => {
        try { resolve(JSON.parse(out)); }
        catch (e) { reject(e); }
      });
    });
    r.on('error', reject);
    r.write(data);
    r.end();
  });
}

function kb(rows) {
  return { keyboard: rows, resize_keyboard: true, one_time_keyboard: true };
}
function removeKb() { return { remove_keyboard: true }; }

const QUESTIONS = [
  '1. Пользуешься ли журналом с друзьями (втроём/вдвоём)?',
  '2. Что важнее — подсчёт подходов, статистика или тренер?',
  '3. Как часто заходишь в зал?',
];
const OPTS = [
  ['Да, с друзьями', 'Один'],
  ['Подходы', 'Статистика', 'Тренер'],
  ['2 раза', '3 раза', '4+ раза'],
];

async function send(chatId, text, replyMarkup) {
  const body = { chat_id: chatId, text };
  if (replyMarkup) body.reply_markup = replyMarkup;
  return tg('sendMessage', body);
}

async function nextCode() {
  const codes = loadCodes();
  const free = codes.find(c => !c.used);
  if (!free) return 'WSL-2026'; // запасной, если все разобрали
  free.used = true;
  saveCodes(codes);
  return free.code;
}

async function notifyAdmin(text) {
  if (!ADMIN_ID) return;
  try { await send(ADMIN_ID, text); } catch (_) {}
}

async function handle(msg) {
  const chatId = msg.chat.id;
  console.log('CHAT_ID=' + chatId + ' FROM=@' + (msg.from.username || msg.from.id) + ' TEXT=' + (msg.text || '').slice(0, 40));
  const text = (msg.text || '').trim();
  const state = loadState();
  const s = state[chatId] || { step: 0, answers: [] };

  if (text === '/start') {
    state[chatId] = { step: 0, answers: [] };
    saveState(state);
    await send(chatId,
      'Привет! «Журнал тренировок» рад, что ты попробовал его 🙂\n' +
      'Короткий опрос — 3 вопроса. Потом спрошу общее впечатление и ' +
      'пожелания, и дам код разблокировки.',
      kb([OPTS[0]]));
    await send(chatId, QUESTIONS[0], kb([OPTS[0]]));
    return;
  }

  if (s.step < 3) {
    s.answers.push(text);
    s.step++;
    saveState({ ...state, [chatId]: s });
    if (s.step < 3) {
      await send(chatId, QUESTIONS[s.step], kb([OPTS[s.step]]));
    } else {
      await send(chatId, '4. Какое общее впечатление о приложении? Напиши своими словами.', removeKb());
    }
    return;
  }

  if (s.step === 3) {
    s.impression = text;
    s.step = 4;
    saveState({ ...state, [chatId]: s });
    await send(chatId, 'Спасибо! Что хочешь добавить или улучшить? (пожелания)', removeKb());
    return;
  }

  if (s.step === 4) {
    s.wishes = text;
    s.step = 5;
    saveState({ ...state, [chatId]: s });
    const code = await nextCode();
    await notifyAdmin(
      'Отзыв по Журналу тренировок:\n' +
      s.answers.map((a, i) => `${i + 1}) ${a}`).join('\n') +
      '\nВпечатление: ' + s.impression +
      '\nПожелания: ' + s.wishes +
      '\nВыдан код: ' + code +
      '\nОт: @' + (msg.from.username || msg.from.id));
    await send(chatId,
      'Спасибо за отзыв! 🙏 Обязательно посмотрю пожелания.\n\n' +
      'Твой код разблокировки: ' + code + '\n' +
      'Введи его в приложении — оно останется разблокированным навсегда.',
      removeKb());
    delete state[chatId];
    saveState(state);
    return;
  }

  state[chatId] = { step: 0, answers: [] };
  saveState(state);
  await send(chatId, 'Напиши /start, чтобы пройти опрос заново.', removeKb());
}

let offset = 0;
async function loop() {
  try {
    const res = await tg('getUpdates', { offset, timeout: 25, allowed_updates: ['message'] });
    for (const u of (res.result || [])) {
      offset = Math.max(offset, u.update_id + 1);
      if (u.message && u.message.text) {
        try { await handle(u.message); }
        catch (e) { console.error('handle error:', e.message); }
      }
    }
  } catch (e) {
    console.error('poll error:', e.message);
  }
  setTimeout(loop, 200);
}

if (!TOKEN) {
  console.error('WLB_TOKEN not set');
  process.exit(1);
}
console.log('workoutlog-review-bot started');
loop();
