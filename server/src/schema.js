// One description of every content type. The API validates with it and the
// admin panel builds its forms from it, so the two can never disagree.
export const WHEN = {
  any: 'Any time',
  'phase:period': 'Wife: rest days', 'phase:light': 'Wife: light days',
  'phase:open': 'Wife: open days', 'phase:slow': 'Wife: slow days',
  'need:rest': 'Partner needs rest', 'need:chai': 'Partner wants chai',
  'need:alone': 'Partner needs time alone', 'need:talk': 'Partner wants to talk',
  preg: 'During pregnancy', work: 'Partner is working today', dayoff: 'Partner has the day off',
  'day:tired': 'Partner is tired', 'day:stress': 'Partner is stressed', 'day:talk': 'Partner would like to talk',
};
const MODE = { both: 'Both', wife: 'Wife mode', husband: 'Husband mode' };
export const TRIGGERS = {
  daily: 'Daily reminder (notification)',
  fresh_start: 'First day of the week (notification)',
  miss: 'App not opened for 2 to 5 days (notification)',
  comeback: 'App not opened for over a week (notification)',
  popup_welcome: 'Popup: back after 3+ days',
  popup_missed: 'Popup: yesterday’s task was missed',
  popup_milestone: 'Popup: 3, 7, 21, 50, 100 tasks done',
  popup_week: 'Popup: Sunday summary',
  popup_month: 'Popup: monthly summary',
  popup_thanks: 'Popup: partner sent a thank you',
};
export const PRINCIPLES = {
  tiny_step: 'Tiny step', implementation_intention: 'Tie the habit to a moment',
  curiosity: 'Curiosity', identity: 'Identity', reciprocity: 'Thanks and giving back',
  autonomy: 'Free choice', savoring: 'Savouring a good moment', fresh_start: 'Fresh start',
  self_compassion: 'Kindness to yourself', endowed_progress: 'Effort so far', progress: 'Progress',
};
export const MOODS = { pyar: 'Love', yaad: 'Missing you', tareef: 'Praise', shukriya: 'Thanks', sorry: 'Making up', himmat: 'Encouragement', subah: 'Morning', raat: 'Night', masti: 'Fun', raasta: 'Coming and going', fikar: 'Caring', coupon: 'Love coupon' };
// Photos that ship inside the app. A new one needs an app update; without one the emoji shows.
const PHOTOS = Object.fromEntries(['none', 'paneer', 'biryani', 'dal', 'rajma', 'chole', 'kadhi', 'palak', 'bhindi', 'khichdi', 'butterchicken', 'egg', 'fish', 'thali', 'paratha', 'poha', 'dosa', 'idli', 'puri', 'pavbhaji', 'pakora', 'chowmein', 'pasta', 'chai', 'halwa', 'kheer', 'chocolate', 'icecream', 'cake', 'gulabjamun', 'jalebi', 'rasmalai', 'samosa', 'golgappa', 'momos', 'pizza', 'chips', 'rose', 'gajra', 'fruits'].map((k) => [k, k === 'none' ? 'No photo, show the emoji' : k]));
// In “Who is it?” the app puts the two names in place of the answers.
export const GAME_ROUNDS = { khana: 'Food', ghoom: 'Travel', ghar: 'Home', hum: 'The two of us', pasand: 'Favourites', sapne: 'Dreams', masti: 'Silly', kaun: 'Who is it?' };
const FEST_GROUPS = { hindu: 'Hindu', muslim: 'Muslim', sikh: 'Sikh', isai: 'Christian', jain: 'Jain and Buddhist', kshetra: 'Regional', desh: 'National', pyar: 'For couples', parivaar: 'Family and friends' };
const FEST_LOOKS = { diya: 'Lamps', rang: 'Colours', suraj: 'Sun', chaand: 'Moon', raat: 'Night sky', aag: 'Fire', phool: 'Flowers', jhanda: 'Tricolour', dil: 'Hearts', fatake: 'Fireworks', toran: 'Marigold garland', rangoli: 'Rangoli', ladi: 'Fairy lights', patang: 'Kites', barf: 'Snow', sona: 'Gold border' };
const f = (name, label, type, extra = {}) => ({ name, label, type, ...extra });
export const KINDS = {
  task: { label: 'Care tasks', hint: 'One task a day on the home screen. “When to show” matches it to how the partner is doing.', fields: [
    f('title', 'Task', 'text2', { max: 90 }), f('why', 'Why', 'text2', { max: 140 }),
    f('mode', 'Who sees it', 'select', { options: MODE }), f('minutes', 'Minutes', 'number', { min: 1, max: 120 }),
    f('when', 'When to show', 'multi', { options: WHEN })] },
  nudge: { label: 'Notifications and popups', hint: '{partner}, {name}, {count} and {week} are filled in for you. Health words are not allowed here, because anyone can see a lock screen.', fields: [
    f('title', 'Title', 'text2', { max: 50 }), f('body', 'Message', 'text2', { max: 140 }),
    f('trigger', 'When', 'select', { options: TRIGGERS }), f('mode', 'Who', 'select', { options: MODE }),
    f('principle', 'Psychology', 'select', { options: PRINCIPLES })] },
  lesson: { label: 'Lessons and guides', hint: 'Short, plain lessons. Make no claims about illness or medicine.', fields: [
    f('title', 'Title', 'text2', { max: 80 }), f('body', 'Lesson', 'long2', { max: 4000 }),
    f('mode', 'Who sees it', 'select', { options: MODE }), f('order', 'Order', 'number', { min: 0, max: 999 }),
    f('premium', 'Premium guide', 'bool')] },
  phase: { label: 'Cycle wording', fixed: true, hint: 'Four parts. The husband’s line shows only if his wife chose to share.', fields: [
    f('name', 'Name', 'text2', { max: 40 }), f('her', 'For the wife', 'text2', { max: 200 }), f('him', 'For the husband', 'text2', { max: 200 })] },
  question: { label: 'Daily questions', hint: 'Both partners see the same question on the same day. Keep it light, not a test.', fields: [
    f('text', 'Question', 'text2', { max: 120 })] },
  idea: { label: 'Date and gift ideas', hint: 'Keep most ideas free or cheap.', fields: [
    f('title', 'Idea', 'text2', { max: 60 }), f('body', 'How', 'text2', { max: 160 }),
    f('kind', 'Type', 'select', { options: { date: 'Date', gift: 'Gift' } }),
    f('cost', 'Cost', 'select', { options: { free: 'Free', low: 'Up to ₹500', mid: '₹500 to ₹3,000', high: 'Over ₹3,000' } }),
    f('place', 'Where', 'select', { options: { home: 'Home', out: 'Out', any: 'Anywhere' } })] },
  event: { label: 'Festivals and special days', hint: 'Days like Diwali move every year: leave “every year” off, set the next date, and write the dates of later years below it. The app reminds people 3 days before and on the morning itself.', fields: [
    f('title', 'Name', 'text2', { max: 40 }), f('body', 'Small suggestion', 'text2', { max: 140 }),
    f('date', 'Date', 'date'), f('yearly', 'Same date every year', 'bool'), f('dates', 'Dates of later years (2028-10-17, 2029-11-05)', 'text', { max: 200, optional: true }),
    f('group', 'Section', 'select', { options: FEST_GROUPS }), f('emoji', 'Emoji', 'text', { max: 16 }), f('look', 'Colours of the card', 'select', { options: FEST_LOOKS }),
    f('big', 'Remind everyone (others only if they turn it on)', 'bool'), f('moon', 'Depends on the moon, may be a day off', 'bool'),
    f('wish', 'Lines to send, one on each line', 'long2', { max: 1200, optional: true }), f('tips', 'Things to do together, one on each line', 'long2', { max: 1200, optional: true })] },
  love: { label: 'Love messages', hint: 'Each line must suit both a wife and a husband as sender. Avoid gendered verbs such as “karta/karti”.', fields: [
    f('text', 'Message', 'text2', { max: 160 }), f('mood', 'Occasion', 'select', { options: MOODS })] },
  wish: { label: 'Food and requests', hint: 'The lists for “What shall we eat?” and “Please bring”. Choose older emoji: new ones show as empty boxes on old phones. No brand names.', fields: [
    f('name', 'Name', 'text2', { max: 40 }), f('type', 'Which list', 'select', { options: { cook: 'What shall we eat?', bring: 'Please bring' } }),
    f('group', 'Section', 'select', { options: { khana: 'Meals', nonveg: 'Meat, fish and egg', nashta: 'Snacks', halka: 'Light food', peena: 'Drinks', meetha: 'Sweets', sabzi: 'Vegetables and fruit', kirana: 'Groceries', ghar: 'For the home', pyar: 'Love' } }),
    f('emoji', 'Emoji', 'text', { max: 8 }), f('photo', 'Photo', 'select', { options: PHOTOS })] },
  shayari: { label: 'Shayari', hint: 'Your own lines: set the year of death to 0. Otherwise only add poets who died more than 60 years ago. Check the text against a printed book. No living poets, film songs or “unknown” verses from the internet.', fields: [
    f('text', 'Shayari', 'text2', { max: 240 }), f('meaning', 'Simple meaning', 'text2', { max: 160, optional: true }), f('poet', 'Poet', 'text2', { max: 40 }),
    f('died', 'Year of death (0 = written by us)', 'number', { min: 0, max: 2100 }), f('source', 'Source', 'text2', { max: 60, optional: true }),
    f('mood', 'Occasion', 'select', { options: Object.fromEntries(Object.entries(MOODS).filter(([k]) => !['coupon', 'raasta', 'fikar'].includes(k))) })] },
  game: { label: 'This or that', hint: 'A light question with two answers. Questions of one round are sent together, so keep about ten in each. No question that could start a fight.', fields: [
    f('group', 'Round', 'select', { options: GAME_ROUNDS }),
    f('text', 'Question', 'text2', { max: 90 }), f('a', 'First answer', 'text2', { max: 30 }), f('b', 'Second answer', 'text2', { max: 30 })] },
  page: { label: 'Privacy and terms', fixed: true, hint: 'Shown on the website and in the app. Have a lawyer check them before launch.', fields: [
    f('title', 'Title', 'text2', { max: 80 }), f('body', 'Text', 'long2', { max: 20000 })] },
  config: { label: 'App settings', fixed: true, hint: 'Changes reach the app only after you publish.', fields: [
    f('premiumOpen', 'Premium is free for everyone (keep on while testing)', 'bool'),
    f('priceMonth', 'Displayed price, monthly (₹)', 'number', { min: 0, max: 9999 }),
    f('priceYear', 'Displayed price, yearly (₹)', 'number', { min: 0, max: 99999 }),
    f('minBuild', 'Oldest build that still works', 'number', { min: 1, max: 999999 }),
    f('announcementOn', 'Show an announcement on the home screen', 'bool'),
    f('announcement', 'Announcement', 'text2', { max: 160, optional: true })] },
};

// Anything here could out a user to whoever is looking at their lock screen.
const HEALTH = /\b(period|periods|pms|pad|pads|cramp\w*|menstru\w*|mahw?ari|maasik|masik|pregnan\w*|ovulat\w*|sex|intimacy|flow)\b|पीरियड|माहवारी|मासिक|गर्भ|पैड|ऐंठन|ओव्यूल/i;
const GUILT = /\b(naraa?z|sharm|bhool gaye|parwah nahi|akeli hai|akela hai|kho doge|toot|aakhri mauka|abhi nahi to)\b|नाराज़?|शर्म|भूल गए|परवाह नहीं|आख़िरी मौक़ा|टूट/i;

export function validate(kind, data) {
  const def = KINDS[kind];
  const errors = [], warnings = [], out = {};
  if (!def) return { errors: ['No such content type'], warnings, data: out };
  for (const x of def.fields) {
    const v = data?.[x.name];
    if (x.type === 'text2' || x.type === 'long2') {
      const o = {};
      for (const l of ['hg', 'hi']) {
        const s = typeof v?.[l] === 'string' ? v[l].trim() : '';
        const lang = l === 'hg' ? 'Roman' : 'Devanagari';
        if (!s && !x.optional) errors.push(`${x.label} (${lang}) is empty`);
        if (s.length > x.max) errors.push(`${x.label} (${lang}) is longer than ${x.max} characters`);
        o[l] = s;
      }
      out[x.name] = o;
    } else if (x.type === 'text') {
      const s = typeof v === 'string' ? v.trim() : '';
      if (!s && x.optional) out[x.name] = ''; else if (!s || s.length > x.max) errors.push(`${x.label}: 1 to ${x.max} characters`); else out[x.name] = s;
    } else if (x.type === 'number') {
      if (!Number.isInteger(v) || v < x.min || v > x.max) errors.push(`${x.label}: enter a number from ${x.min} to ${x.max}`);
      else out[x.name] = v;
    } else if (x.type === 'date') {
      const t = typeof v === 'string' && /^20\d\d-\d\d-\d\d$/.test(v) ? new Date(v + 'T00:00:00Z') : null;
      if (!t || Number.isNaN(+t) || t.toISOString().slice(0, 10) !== v) errors.push(`${x.label} is not valid`); else out[x.name] = v;
    } else if (x.type === 'bool') out[x.name] = v === true;
    else if (x.type === 'select') {
      if (typeof v !== 'string' || !Object.hasOwn(x.options, v)) errors.push(`${x.label}: choose one`); else out[x.name] = v;
    } else if (x.type === 'multi') {
      const a = Array.isArray(v) ? [...new Set(v)] : [];
      if (!a.length || a.some((k) => typeof k !== 'string' || !Object.hasOwn(x.options, k))) errors.push(`${x.label}: choose at least one`);
      out[x.name] = a;
    }
  }
  // India: copyright lasts until 60 full calendar years after the poet's death.
  if (kind === 'shayari' && out.died && out.died < 1000) errors.push('Year of death: a four-digit year, or 0 for your own lines');
  if (kind === 'shayari' && out.died && out.died + 60 >= new Date().getUTCFullYear()) errors.push('This poet’s work may still be under copyright. 60 full years must have passed since their death.');
  if (kind === 'event' && !errors.length) {
    const days = out.dates.split(/[\s,]+/).filter(Boolean), bad = days.find((d) => !/^20\d\d-\d\d-\d\d$/.test(d) || Number.isNaN(+new Date(d + 'T00:00:00Z')) || new Date(d + 'T00:00:00Z').toISOString().slice(0, 10) !== d);
    if (bad) errors.push(`Dates of later years: “${bad}” is not a date like 2028-10-17`); else out.dates = days.join(', ');
    if (out.wish.hg.split('\n').length !== out.wish.hi.split('\n').length) errors.push('Lines to send: Roman and Devanagari need the same number of lines');
    if (out.tips.hg.split('\n').length !== out.tips.hi.split('\n').length) errors.push('Things to do together: Roman and Devanagari need the same number of lines');
  }
  // Event titles also become notifications.
  if ((kind === 'nudge' || kind === 'event') && !errors.length) {
    const all = [out.title.hg, out.title.hi, out.body.hg, out.body.hi].join(' \n ');
    const h = all.match(HEALTH); if (h) errors.push(`“${h[0]}” would show something private on the lock screen. Remove it.`);
    const g = all.match(GUILT); if (g) warnings.push(`“${g[0]}” may read as pressure or guilt. Gentler words work better.`);
  }
  return { errors, warnings, data: out };
}

// A bundle that breaks one of these would leave a hole in the app.
export function publishProblems(b) {
  const p = [];
  for (const m of ['wife', 'husband']) {
    const mine = (x) => x.mode === m || x.mode === 'both';
    if (b.task.filter((x) => mine(x) && x.when.includes('any')).length < 3) p.push(`${m}: at least 3 care tasks set to “Any time” are needed`);
    for (const t of ['daily', 'miss', 'comeback'])
      if (!b.nudge.some((x) => mine(x) && x.trigger === t)) p.push(`${m}: at least 1 message is needed for “${TRIGGERS[t]}”`);
  }
  if (b.question.length < 7) p.push('At least 7 questions are needed, or they repeat within a week');
  if (b.love.length < 10) p.push('At least 10 love messages are needed');
  for (const t of ['cook', 'bring']) if (b.wish.filter((x) => x.type === t).length < 4) p.push(`“${t === 'cook' ? 'What shall we eat?' : 'Please bring'}” needs at least 4 items`);
  for (const id of ['period', 'light', 'open', 'slow']) if (!b.phase.some((x) => x.id === id)) p.push(`The “${id}” cycle part is missing`);
  for (const id of ['privacy', 'terms', 'delete-data']) if (!b.page.some((x) => x.id === id)) p.push(`The “${id}” page is missing`);
  return p;
}
