// One description of every content type. The API validates with it and the
// admin panel builds its forms from it, so the two can never disagree.
export const WHEN = {
  any: 'Kabhi bhi',
  'phase:period': 'Wife: aaram ke din', 'phase:light': 'Wife: halke din',
  'phase:open': 'Wife: khule din', 'phase:slow': 'Wife: dheemi raftaar',
  'need:rest': 'Partner ko aaram chahiye', 'need:chai': 'Partner ko chai chahiye',
  'need:alone': 'Partner ko akela waqt chahiye', 'need:talk': 'Partner ko baat karni hai',
  preg: 'Pregnancy ke dino me', work: 'Partner ka kaam ka din', dayoff: 'Partner ki chhutti',
  'day:tired': 'Partner thaka hai', 'day:stress': 'Partner stress me hai', 'day:talk': 'Partner baat karna chahta hai',
};
const MODE = { both: 'Dono', wife: 'Wife mode', husband: 'Husband mode' };
export const TRIGGERS = {
  daily: 'Roz ki yaad (notification)',
  fresh_start: 'Hafte ka pehla din (notification)',
  miss: 'App nahi khola: 2 se 5 din (notification)',
  comeback: 'App nahi khola: 1 hafte se zyada (notification)',
  popup_welcome: 'Popup: 3+ din baad wapas aane par',
  popup_missed: 'Popup: kal ka kaam reh gaya',
  popup_milestone: 'Popup: 3, 7, 21, 50, 100 kaam poore',
  popup_week: 'Popup: Sunday ka hisaab',
  popup_month: 'Popup: mahine ka hisaab',
  popup_thanks: 'Popup: partner ne Thank you bheja',
};
export const PRINCIPLES = {
  tiny_step: 'Chhota kadam', implementation_intention: 'Aadat ko kisi pal se jodna',
  curiosity: 'Jigyasa', identity: 'Pehchaan', reciprocity: 'Shukriya aur lautana',
  autonomy: 'Apni marzi', savoring: 'Achha pal yaad karna', fresh_start: 'Nayi shuruaat',
  self_compassion: 'Khud par narmi', endowed_progress: 'Ab tak ki mehnat', progress: 'Pragati',
};
export const MOODS = { pyar: 'Pyar', yaad: 'Yaad', tareef: 'Tareef', shukriya: 'Shukriya', sorry: 'Manana', himmat: 'Himmat', subah: 'Subah', raat: 'Raat', masti: 'Masti', raasta: 'Aana-jaana', fikar: 'Fikar', coupon: 'Love coupon' };
// Photos that ship inside the app. A new one needs an app update; without one the emoji shows.
const PHOTOS = Object.fromEntries(['none', 'paneer', 'biryani', 'dal', 'rajma', 'chole', 'kadhi', 'palak', 'bhindi', 'khichdi', 'butterchicken', 'egg', 'fish', 'thali', 'paratha', 'poha', 'dosa', 'idli', 'puri', 'pavbhaji', 'pakora', 'chowmein', 'pasta', 'chai', 'halwa', 'kheer', 'chocolate', 'icecream', 'cake', 'gulabjamun', 'jalebi', 'rasmalai', 'samosa', 'golgappa', 'momos', 'pizza', 'chips', 'rose', 'gajra', 'fruits'].map((k) => [k, k === 'none' ? 'Photo nahi, emoji dikhao' : k]));
const f = (name, label, type, extra = {}) => ({ name, label, type, ...extra });
export const KINDS = {
  task: { label: 'Care kaam', hint: 'Home screen par roz ek kaam. “Kab dikhe” me partner ka haal chuno.', fields: [
    f('title', 'Kaam', 'text2', { max: 90 }), f('why', 'Kyun', 'text2', { max: 140 }),
    f('mode', 'Kise dikhe', 'select', { options: MODE }), f('minutes', 'Kitne minute', 'number', { min: 1, max: 120 }),
    f('when', 'Kab dikhe', 'multi', { options: WHEN })] },
  nudge: { label: 'Notification aur popup', hint: '{partner}, {name}, {count} aur {week} apne aap bhar jaate hain. Health ke shabd yahan mana hain, kyunki lock screen koi bhi dekh sakta hai.', fields: [
    f('title', 'Title', 'text2', { max: 50 }), f('body', 'Message', 'text2', { max: 140 }),
    f('trigger', 'Kab', 'select', { options: TRIGGERS }), f('mode', 'Kise', 'select', { options: MODE }),
    f('principle', 'Psychology', 'select', { options: PRINCIPLES })] },
  lesson: { label: 'Lessons aur guides', hint: 'Chhote, seedhe lessons. Bimaari ya dawai ka daava mat likho.', fields: [
    f('title', 'Title', 'text2', { max: 80 }), f('body', 'Lesson', 'long2', { max: 4000 }),
    f('mode', 'Kise dikhe', 'select', { options: MODE }), f('order', 'Kram', 'number', { min: 0, max: 999 }),
    f('premium', 'Premium guide', 'bool')] },
  phase: { label: 'Cycle ke shabd', fixed: true, hint: 'Char hisse. “Him” wali line sirf tab dikhti hai jab wife ne share kiya ho.', fields: [
    f('name', 'Naam', 'text2', { max: 40 }), f('her', 'Wife ko', 'text2', { max: 200 }), f('him', 'Husband ko', 'text2', { max: 200 })] },
  question: { label: 'Roz ka sawaal', hint: 'Dono partner ko ek hi din ek hi sawaal dikhta hai. Halka rakho, imtihaan nahi.', fields: [
    f('text', 'Sawaal', 'text2', { max: 120 })] },
  idea: { label: 'Date aur gift ideas', hint: 'Zyada tar idea free ya saste rakho.', fields: [
    f('title', 'Idea', 'text2', { max: 60 }), f('body', 'Kaise', 'text2', { max: 160 }),
    f('kind', 'Kya', 'select', { options: { date: 'Date', gift: 'Gift' } }),
    f('cost', 'Kharcha', 'select', { options: { free: 'Free', low: '₹500 tak', mid: '₹500 se ₹3,000', high: '₹3,000 se zyada' } }),
    f('place', 'Kahan', 'select', { options: { home: 'Ghar', out: 'Bahar', any: 'Kahin bhi' } })] },
  event: { label: 'Tyohaar aur khaas din', hint: 'Diwali ya Karva Chauth jaise din har saal badalte hain: unme “har saal” off rakho aur sahi date daalo. App 3 din pehle yaad dilata hai.', fields: [
    f('title', 'Naam', 'text2', { max: 40 }), f('body', 'Chhota sa sujhav', 'text2', { max: 140 }),
    f('date', 'Date', 'date'), f('yearly', 'Har saal isi date par', 'bool')] },
  love: { label: 'Pyar ke message', hint: 'Bhejne wala wife ho ya husband, line dono par fit honi chahiye. Likhte waqt “karta/karti” se bacho.', fields: [
    f('text', 'Message', 'text2', { max: 160 }), f('mood', 'Kis mauke par', 'select', { options: MOODS })] },
  wish: { label: 'Khana aur farmaish', hint: '“Ye bana do” aur “Ye le aana” ki list. Emoji purana wala chuno, naye emoji purane phone par khaali dabba dikhte hain. Brand ka naam mat likho.', fields: [
    f('name', 'Naam', 'text2', { max: 40 }), f('type', 'Kahan dikhe', 'select', { options: { cook: 'Ye bana do', bring: 'Ye le aana' } }),
    f('group', 'Hissa', 'select', { options: { khana: 'Khana', nashta: 'Nashta', meetha: 'Meetha', pyar: 'Pyar', ghar: 'Ghar ka saamaan' } }),
    f('emoji', 'Emoji', 'text', { max: 8 }), f('photo', 'Photo', 'select', { options: PHOTOS })] },
  shayari: { label: 'Shayari', hint: 'Sirf wo shayari daalo jiske shayar ke dehant ko 60 saal se zyada ho chuke hain. Text kisi chhapi kitaab se milao. Naye shayar, film ke gaane aur internet ki “anjaan” shayari mat daalo.', fields: [
    f('text', 'Shayari', 'text2', { max: 240 }), f('meaning', 'Aasaan matlab', 'text2', { max: 160 }), f('poet', 'Shayar', 'text2', { max: 40 }),
    f('died', 'Dehant ka saal', 'number', { min: 1000, max: 2100 }), f('source', 'Kahan se', 'text2', { max: 60 }),
    f('mood', 'Kis mauke par', 'select', { options: Object.fromEntries(Object.entries(MOODS).filter(([k]) => !['coupon', 'raasta', 'fikar'].includes(k))) })] },
  page: { label: 'Privacy aur niyam', fixed: true, hint: 'Ye website aur app dono me dikhte hain. Launch se pehle vakeel se jaanch karwao.', fields: [
    f('title', 'Title', 'text2', { max: 80 }), f('body', 'Text', 'long2', { max: 20000 })] },
  config: { label: 'App settings', fixed: true, hint: 'Publish karne ke baad hi app me badlega.', fields: [
    f('premiumOpen', 'Premium abhi sabke liye free (testing ke dauraan on rakho)', 'bool'),
    f('priceMonth', 'Dikhne wala price, mahina (₹)', 'number', { min: 0, max: 9999 }),
    f('priceYear', 'Dikhne wala price, saal (₹)', 'number', { min: 0, max: 99999 }),
    f('minBuild', 'Sabse purana build jo chalega', 'number', { min: 1, max: 999999 }),
    f('announcementOn', 'Home par ghoshna dikhao', 'bool'),
    f('announcement', 'Ghoshna', 'text2', { max: 160, optional: true })] },
};

// Anything here could out a user to whoever is looking at their lock screen.
const HEALTH = /\b(period|periods|pms|pad|pads|cramp\w*|menstru\w*|mahw?ari|maasik|masik|pregnan\w*|ovulat\w*|sex|intimacy|flow)\b|पीरियड|माहवारी|मासिक|गर्भ|पैड|ऐंठन|ओव्यूल/i;
const GUILT = /\b(naraa?z|sharm|bhool gaye|parwah nahi|akeli hai|akela hai|kho doge|toot|aakhri mauka|abhi nahi to)\b|नाराज़?|शर्म|भूल गए|परवाह नहीं|आख़िरी मौक़ा|टूट/i;

export function validate(kind, data) {
  const def = KINDS[kind];
  const errors = [], warnings = [], out = {};
  if (!def) return { errors: ['Ye content type nahi hai'], warnings, data: out };
  for (const x of def.fields) {
    const v = data?.[x.name];
    if (x.type === 'text2' || x.type === 'long2') {
      const o = {};
      for (const l of ['hg', 'hi']) {
        const s = typeof v?.[l] === 'string' ? v[l].trim() : '';
        const lang = l === 'hg' ? 'Hinglish' : 'Hindi';
        if (!s && !x.optional) errors.push(`${x.label} (${lang}) khaali hai`);
        if (s.length > x.max) errors.push(`${x.label} (${lang}) ${x.max} akshar se lamba hai`);
        o[l] = s;
      }
      out[x.name] = o;
    } else if (x.type === 'text') {
      const s = typeof v === 'string' ? v.trim() : '';
      if (!s || s.length > x.max) errors.push(`${x.label}: 1 se ${x.max} akshar`); else out[x.name] = s;
    } else if (x.type === 'number') {
      if (!Number.isInteger(v) || v < x.min || v > x.max) errors.push(`${x.label}: ${x.min} se ${x.max} ke beech ka number do`);
      else out[x.name] = v;
    } else if (x.type === 'date') {
      const t = typeof v === 'string' && /^20\d\d-\d\d-\d\d$/.test(v) ? new Date(v + 'T00:00:00Z') : null;
      if (!t || Number.isNaN(+t) || t.toISOString().slice(0, 10) !== v) errors.push(`${x.label} sahi nahi hai`); else out[x.name] = v;
    } else if (x.type === 'bool') out[x.name] = v === true;
    else if (x.type === 'select') {
      if (typeof v !== 'string' || !Object.hasOwn(x.options, v)) errors.push(`${x.label} chuno`); else out[x.name] = v;
    } else if (x.type === 'multi') {
      const a = Array.isArray(v) ? [...new Set(v)] : [];
      if (!a.length || a.some((k) => typeof k !== 'string' || !Object.hasOwn(x.options, k))) errors.push(`${x.label}: kam se kam ek chuno`);
      out[x.name] = a;
    }
  }
  // India: copyright lasts until 60 full calendar years after the poet's death.
  if (kind === 'shayari' && out.died + 60 >= new Date().getUTCFullYear()) errors.push('Is shayar ki shayari par abhi copyright ho sakta hai. Dehant ko 60 saal poore hone chahiye.');
  // Event titles also become notifications.
  if ((kind === 'nudge' || kind === 'event') && !errors.length) {
    const all = [out.title.hg, out.title.hi, out.body.hg, out.body.hi].join(' \n ');
    const h = all.match(HEALTH); if (h) errors.push(`“${h[0]}” lock screen par niji baat dikha dega. Ise hatao.`);
    const g = all.match(GUILT); if (g) warnings.push(`“${g[0]}” dabaav ya dar wala lag sakta hai. Narm shabd behtar hain.`);
  }
  return { errors, warnings, data: out };
}

// A bundle that breaks one of these would leave a hole in the app.
export function publishProblems(b) {
  const p = [];
  for (const m of ['wife', 'husband']) {
    const mine = (x) => x.mode === m || x.mode === 'both';
    if (b.task.filter((x) => mine(x) && x.when.includes('any')).length < 3) p.push(`${m}: “Kabhi bhi” wale kam se kam 3 care kaam chahiye`);
    for (const t of ['daily', 'miss', 'comeback'])
      if (!b.nudge.some((x) => mine(x) && x.trigger === t)) p.push(`${m}: “${TRIGGERS[t]}” ka kam se kam 1 message chahiye`);
  }
  if (b.question.length < 7) p.push('Kam se kam 7 sawaal chahiye, warna hafte me hi dohrayenge');
  if (b.love.length < 10) p.push('Kam se kam 10 pyar ke message chahiye');
  for (const t of ['cook', 'bring']) if (b.wish.filter((x) => x.type === t).length < 4) p.push(`“${t === 'cook' ? 'Ye bana do' : 'Ye le aana'}” me kam se kam 4 cheezein chahiye`);
  for (const id of ['period', 'light', 'open', 'slow']) if (!b.phase.some((x) => x.id === id)) p.push(`Cycle ka “${id}” hissa nahi hai`);
  for (const id of ['privacy', 'terms', 'delete-data']) if (!b.page.some((x) => x.id === id)) p.push(`“${id}” page nahi hai`);
  return p;
}
