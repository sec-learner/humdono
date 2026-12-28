// The public front page, in English (/) and Hinglish (/hinglish). No scripts,
// no cookies, nothing loaded from anywhere else.
const ANDROID = { 21: '5', 22: '5.1', 23: '6', 24: '7', 25: '7.1', 26: '8', 27: '8.1', 28: '9', 29: '10', 30: '11', 31: '12', 32: '12', 33: '13', 34: '14', 35: '15', 36: '16' };
const LOGO = '<svg class="mark" viewBox="0 0 44 28" aria-hidden="true"><circle cx="15" cy="14" r="13" fill="#c8415b"/><circle cx="29" cy="14" r="13" fill="#0e7c7b"/><path d="M22 3.05a13 13 0 0 1 0 21.9a13 13 0 0 1 0-21.9" fill="#e9a820"/></svg>';

const EN = {
  lang: 'en', other: ['/hinglish', 'Hinglish', 'hi-Latn'], title: 'Humdono: one small thing every day, for each other',
  sub: 'An app for two. Chat, little surprises and gentle reminders to care, for husband and wife.',
  get: 'Download for Android', soon: 'The download opens here soon.', free: (v, mb, a) => `Version ${v}, ${mb} MB, for Android ${a} and newer`, iphone: 'There is no iPhone version yet.',
  his: 'He is on the way home', her: 'She answers with one tap', heroAlt: ['Chat on his phone: a “This or that” question with two answers, and a verse by Ghalib', 'Chat on her phone: he is on the bus, home by 7:12 pm, with ready answers below'],
  what: 'What the two of you do with it', things: [
    ['home', 'One thing for today', 'Each morning the app suggests something small to do for the other. Most take only a few minutes. Not today? Ask for another.', 'Today page with one suggestion and a Done button'],
    ['chat', 'This or that?', 'Tea or coffee, film or home. Ask one question or play a whole round, right in the chat.', 'A question in the chat with two answers'],
    ['shay', 'Shayari for every mood', 'Ghalib, Momin and other old masters, with the meaning in simple words. Or write your own.', 'List of verses with a Send button'],
  ],
  gifts: 'And sometimes, a surprise', giftsText: 'Send a rose, a gift box, a heart or the moon. It opens on the other phone with your words inside.', giftAlt: ['A gift box opening', 'A rose', 'A heart', 'The moon with stars'],
  priv: 'It stays between you two', facts: [
    ['Only your two phones can read the chat', 'Messages and photos are locked on one phone and opened on the other. Our server only passes on the locked parcel.'],
    ['She decides what he sees', 'Period and mood are shared only if she switches that on, and she can switch it off again at any time. Her notes are never shown to him.'],
    ['No phone number', 'You connect with a link or a QR code. An email login is optional: it brings your chats and photos back on a new phone, and we never receive your password. The app has no ads and does not ask where you are.'],
  ],
  how: 'How to install it', steps: [['Download the file', 'Open this page on your Android phone and tap the button.'], ['Allow it once', 'Android asks because the app does not come from the Play Store. Allow your browser to install it.'], ['Do the same on the other phone', 'Then open Humdono, go to Us, and connect with a link or a QR code.']],
  update: 'Already have Humdono? Install the new version over the old one. Do not uninstall it first, or your data goes with it.',
  check: 'Check the file', checkText: 'Every file here is checked for our signature before it goes online. To compare it yourself, this is its SHA-256:',
  foot: 'For adults, 18 and over. Humdono is not a medical device and does not replace a doctor.', links: ['Privacy', 'Terms', 'How to delete your data'],
};
const HG = {
  lang: 'hi-Latn', other: ['/', 'English', 'en'], title: 'Humdono: roz ek chhoti si baat, ek dusre ke liye', h1: 'Roz ek chhoti si baat, ek dusre ke liye.',
  sub: 'Do logon ki app. Chat, chhote surprise aur khayal rakhne ki pyari si yaad, pati aur patni ke liye.',
  get: 'Android ke liye download karo', soon: 'Download yahan jaldi khulega.', free: (v, mb, a) => `Version ${v}, ${mb} MB, Android ${a} ya usse naya`, iphone: 'iPhone ke liye abhi nahi hai.',
  his: 'Wo ghar aa rahe hain', her: 'Unhone ek tap me jawab diya', heroAlt: ['Unke phone par chat: “This or that” ka sawaal aur Ghalib ka sher', 'Dusre phone par chat: bus me hain, 7:12 tak ghar, neeche taiyaar jawab'],
  what: 'Aap dono isme kya karte ho', things: [
    ['home', 'Aaj ke liye ek kaam', 'Har subah app ek chhota sa kaam batata hai jo dusre ke liye kar sako. Zyada tar bas kuch minute ke. Aaj mann nahi? Dusra maang lo.', 'Aaj ka page, ek sujhaav aur Done button'],
    ['chat', 'Ye ya wo?', 'Chai ya coffee, film ya ghar. Ek sawaal bhejo ya poora round khelo, seedhe chat me.', 'Chat me ek sawaal aur do jawab'],
    ['shay', 'Har mood ki shayari', 'Ghalib, Momin aur purane ustaad, aasaan matlab ke saath. Ya apni likho.', 'Shayari ki list, Send button ke saath'],
  ],
  gifts: 'Aur kabhi kabhi, ek surprise', giftsText: 'Gulab, gift box, dil ya chaand bhejo. Dusre phone par khulta hai, andar aapke shabd hote hain.', giftAlt: ['Khulta hua gift box', 'Gulab', 'Dil', 'Chaand aur taare'],
  priv: 'Baat aap dono ke beech rehti hai', facts: [
    ['Chat sirf aapke do phone padh sakte hain', 'Message aur photo ek phone par lock hote hain aur dusre par khulte hain. Hamara server sirf band packet aage badhata hai.'],
    ['Kya dikhana hai, wife tay karti hai', 'Period aur mood tabhi share hote hain jab wo khud on karein, aur kabhi bhi wapas off kar sakti hain. Unke notes pati ko kabhi nahi dikhte.'],
    ['Phone number nahi chahiye', 'Link ya QR code se judte ho. Email wala login aapki marzi hai: isse naye phone par chat aur photo wapas aate hain, aur password hum tak nahi aata. App me ads nahi hain, aur ye nahi poochhti ki aap kahan ho.'],
  ],
  how: 'Install kaise karein', steps: [['File download karo', 'Ye page apne Android phone par kholo aur button dabao.'], ['Ek baar allow karo', 'Android isliye poochhta hai kyunki app Play Store se nahi aayi. Apne browser ko install karne do.'], ['Dusre phone par bhi yahi karo', 'Phir Humdono kholo, Us me jao, aur link ya QR code se jud jao.']],
  update: 'Humdono pehle se hai? Naya version purane ke upar hi install karo. Pehle uninstall mat karna, warna data bhi chala jayega.',
  check: 'File ki jaanch', checkText: 'Yahan aane se pehle har file par hamare signature ki jaanch hoti hai. Khud milana ho to ye uska SHA-256 hai:',
  foot: '18 saal ya usse bade logon ke liye. Humdono medical device nahi hai aur doctor ki jagah nahi leta.', links: ['Privacy', 'Niyam', 'Apna data kaise mitayein'],
};

/** apk: { version, size, minSdk, sha256, href } or null. */
export function landing(hinglish, apk) {
  const t = hinglish ? HG : EN, img = (n, alt, w, h, lazy = true) => `<img src="/site/${n}.webp" alt="${alt}" width="${w}" height="${h}"${lazy ? ' loading="lazy"' : ''}>`;
  const phone = (n, alt, lazy) => `<div class="phone">${img(n, alt, 600, 1231, lazy)}</div>`;
  const get = (id) => apk ? `<div class="get"><a class="btn big" href="${apk.href}"${id ? ` id="${id}"` : ''}>${t.get}</a><p>${t.free(apk.version, Math.max(1, Math.round(apk.size / 1e6)), ANDROID[apk.minSdk] ?? '7')}. ${t.iphone}</p></div>` : `<div class="get"><p class="soon">${t.soon}</p></div>`;
  const [href, name, lang] = t.other;
  return { title: t.title, lang: t.lang, cls: 'home', head: `<meta name="description" content="${t.sub}"><link rel="preload" href="/site/baloo.woff2" as="font" type="font/woff2" crossorigin>`, body: `
<header class="wrap top"><a class="brand" href="${hinglish ? '/hinglish' : '/'}">${LOGO}Humdono</a><a href="${href}" hreflang="${lang}" lang="${lang}">${name}</a></header>
<main>
<section class="wrap hero"><div><h1>${t.h1 ?? 'One small thing every day, for each other.'}</h1><p class="lead">${t.sub}</p>${get()}</div>
<div class="pair"><figure>${phone('chat', t.heroAlt[0], false)}</figure><figure>${phone('way', t.heroAlt[1], false)}<figcaption><b>${t.his}.</b> ${t.her}.</figcaption></figure></div></section>
<section class="wrap"><h2>${t.what}</h2><div class="things">${t.things.map(([n, h, p, alt]) => `<article><div class="crop ${n}">${img(n, alt, 600, 1231)}</div><h3>${h}</h3><p>${p}</p></article>`).join('')}</div></section>
<section class="gifts"><div class="wrap"><h2>${t.gifts}</h2><p class="lead">${t.giftsText}</p><div class="row">${['box', 'rose', 'heart', 'moon'].map((g, i) => img(g, t.giftAlt[i], 500, 640)).join('')}</div></div></section>
<section class="wrap"><h2>${t.priv}</h2><dl class="facts">${t.facts.map(([a, b]) => `<div><dt>${a}</dt><dd>${b}</dd></div>`).join('')}</dl></section>
<section class="wrap install" id="download"><div><h2>${t.how}</h2>${get()}</div><div><ol>${t.steps.map(([a, b]) => `<li><b>${a}</b>${b}</li>`).join('')}</ol><p class="note">${t.update}</p>${apk ? `<details><summary>${t.check}</summary><p>${t.checkText}</p><code>${apk.sha256}</code></details>` : ''}</div></section>
</main>
<footer class="wrap"><p>${t.foot}</p><nav><a href="/privacy">${t.links[0]}</a><a href="/terms">${t.links[1]}</a><a href="/delete-data">${t.links[2]}</a></nav></footer>` };
}
