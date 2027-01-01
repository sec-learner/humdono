# Humdono

Roz ek chhota kaam, ek dusre ke liye. Wife mode aur husband mode wala care app, saath me admin panel aur CMS.

"Humdono" abhi ka kaam-chalau naam hai. Final karne se pehle Play Store aur trademark check karo.

| Folder | Kya hai |
|---|---|
| `app/` | Flutter app (Android) |
| `server/` | API + admin panel + privacy pages. Node 24 + MongoDB |
| `deploy/` | Docker stack, Nginx, SSL, backup. Shuruaat `deploy/README.md` se |
| `docs/LAUNCH.md` | Hosting, signing aur Play Store ke kadam |

## Server chalana

Live server ke liye `deploy/README.md` dekho. Apne computer par:

```bash
docker run -d --name humdono-dev-mongo -p 127.0.0.1:27017:27017 mongo:8.0
```

```bash
cd server && npm ci && ADMIN_EMAIL=you@example.com ADMIN_PASSWORD='12+ akshar' INSECURE_COOKIE=1 npm start
```

Phir `http://localhost:8080/admin` kholo. `INSECURE_COOKIE=1` sirf apne computer par, live server par kabhi nahi.

## App banana

```bash
cd app
flutter build apk --release --dart-define=SERVER_URL=https://humdono.equzex.com
```

`SERVER_URL` khaali ho to app poora offline chalta hai, aur cloud backup, auto-sync, feedback aur ginti chhup jaate hain.

## Test

```bash
cd server && npm test   # MongoDB chahiye: MONGO_URL, default mongodb://127.0.0.1:27017. Apna alag test database banata aur mitata hai
```

```bash
cd app && flutter test   # asli server ke saath: SERVER=http://127.0.0.1:8080 flutter test test/live_test.dart
```

## Kaise kaam karta hai

- **Phone ka data:** SQLCipher database, chaabi Android Keystore me.
- **Judna:** ek link (`https://humdono.equzex.com/j#...`) ya uska QR. Link me sirf ek baar chalne wala secret hota hai, wo bhi `#` ke baad, jo browser server ko nahi bhejta. Asli chaabi dono phone X25519 se aapas me banate hain, isliye link baad me kisi ko mil bhi jaye to message nahi khulte. Dono phone par ek jaisa 8 ank ka “Safety number” dikhta hai.
- **End-to-end encryption:** us chaabi se har disha ki alag AES-256-GCM key aur mailbox ka naam banta hai (HKDF). Server ko sirf locked bytes dikhte hain. Forward secrecy nahi hai: khula hua phone kisi ke haath lage to us jod ke message padhe ja sakte hain.
- **Kya share hota hai:** `AppState.snapshot()` hi akela raasta hai. Sab kuch shuru me off. Notes isme hain hi nahi.
- **Login:** email + password. Phone password (Argon2id) aur recovery code se ek-tarfa proof banata hai, server sirf uska hash rakhta hai. Backup ki ID aur key server par locked rehti hain, isliye server ko nahi pata kaunsa backup kis email ka hai. Password bhoolne par sirf recovery code chalta hai, email se reset nahi ho sakta. Email confirm nahi hota (server mail nahi bhejta); galat email ghere to Admin > Users > Remove login.
- **Backup:** random key, jo password (Argon2id) aur recovery code dono se alag alag lock hoti hai.
- **Notification:** `core/nudges.dart`. App khulte hi agle 30 din ka plan phone par ban jaata hai: din 1, 2, 3, 5, 8, 14, 30. Jawab na mile to yaad kam hoti hai, phir ruk jaati hai.
- **Content:** admin me badlo → Publish → phone agli baar khulne par le leta hai. `server/seed/content.json` aur `app/assets/content.json` ek jaise rehne chahiye (test isko jaanchta hai).
- **Ginti:** permission ke baad, sirf total. Kisi insaan ki ID ya IP save nahi hoti.

## Partner ka update, app band ho tab bhi

- **Google push (FCM)** pehla raasta hai, `Push.kt` aur `server/src/push.js`. Server Google se sirf “kuch aaya” kehta hai, Google phone ko jagata hai, aur app notification dikhati hai. Koi hamesha wali line nahi rehti. Firebase ki jaankari app me nahi, server par hai (`GET /api/v1/push`), isliye use badalne par nayi APK nahi chahiye.
- **`LineService.kt`** tabhi chalta hai jab server par Firebase set na ho ya phone me Google services na hon. Ye ek connection khula rakhta hai (`/api/v1/relay/BOX/live`), aur Android iske liye “Connected” line dikhana zaroori karta hai.
- `PeekJob.kt` har 15 minute me ek baar khud dekhta hai, aur dono raaston ko theek rakhta hai.
- Kisi ke paas key nahi hoti, sirf mailbox ka pata. Google ko wo pata bhi nahi milta.
- Sirf LineService ke liye: phone so jaye tab bhi chale, iske liye user ko “battery ki rok hatao” dabana padta hai. App khud poochhta hai. Xiaomi, Vivo, Oppo, Realme me Autostart bhi chahiye.

## Content ke naye hisse

`question` (roz ka sawaal), `idea` (date aur gift), `event` (tyohaar). 63 tyohaar aur khaas din hain, wish ki 479 lines aur saath karne ke idea ke saath, aur card ke 16 design jo kisi bhi din par lag sakte hain (`festDesigns` in `ui/fest_page.dart`; chuna hua design message ke `v` me jaata hai, purane app me us din ka apna design dikhta hai). Diwali jaise din ki date har saal badalti hai: admin me “Same date every year” off rakho, agli date daalo, aur neeche aage ke saal ki dates. 2031 tak ki dates bhari hui hain (panchang ke hisaab se nikaali, Eid chaand par ek din badal sakti hai). Aage ke saal ki dates 2031 se pehle admin me jodni hongi.

**Chat aur likhna.** Jawab wale message me upar dikhne wala purana message dabao to chat wahin jaati hai (`AppState.showMessage`, `ChatPage._jump`). Message ko daayein kheencho to keyboard khulta hai. Jo likha par bheja nahi wo `AppState.drafts` me rehta hai: field banate waqt `TextEditingController` ki jagah `Draft(app, 'naam')` lagao. Photo par pencil: `core/marks.dart`, `ui/mark_page.dart`.

`love` (pyar ke message aur coupon) aur `shayari`. Shayari me shayar ke dehant ka saal zaroori hai: 60 saal poore na hue hon to server save nahi karta. Apni likhi line ke liye saal 0 daalo. Text hamesha kisi chhapi kitaab se milao.

## Bhasha

- Admin panel, server ke message aur deploy script: sirf English.
- App ke button, menu aur hint: English (default) ya Hinglish. Code me har line `a.tr('hinglish', 'english')` hai. User ise Settings > Profile me badalta hai.
- Content (roz ka kaam, sawaal, shayari, message, lessons): hamesha Hindi. Default lipi Devanagari hai, user Roman (Hinglish) chun sakta hai. Isliye admin panel me har content ke do box hain.

## Dikhawat

- `dayLight`: aaj ka card subah teal aur shaam ko garam rang leta hai. Safed text har rang par saaf rahe, iska test hai.
- `softShadow`: card aur aaye hue message ke neeche halki chhaya, sirf light mode me.
- `petals`: judne par, kaam poora hone par aur thank you aane par 2 second ki pankhudiyan. Phone me “animation band” ho to nahi dikhti.

## Chat

Message, GIF, khane ki farmaish, “ghar aa rahe hain”, thank you aur roz ke sawaal ke jawab, sab “Chat” me jama rehte hain. Ghadi = jaana baaki, ek tick = server tak, do tick = unke phone tak. “Padh liya” kabhi nahi dikhta. 500 se zyada hone par purane message `love:0`, `love:1` naam ke hisson me chale jaate hain, chat me dikhte rehte hain.

Message partner tak usi locked update me jaata hai jisme baaki jaankari jaati hai. Partner ka phone le le to dobara nahi bheja jaata. “Dekh liya” kabhi nahi dikhaya jaata, sirf wo reaction jo partner khud de.

Ek message par dono apna emoji laga sakte hain. Paane wale ka emoji pehle jaisa `r` me hai (purani app bhi dikhati hai), baaki sab `em` me: `e1` mera, `e2` partner ka. Dono phone par 1.11.0 chahiye.

## Ek dusre ke baare me

`ui/know_page.dart`: “About partner” me wo sab jo partner ne dikhana chuna hai (period ki pichhli aur agli date, pasand, kaam ka waqt), “About me” me apni pasand. Har cheez ka switch Us > Kya dikhana hai me, shuru me off. “Where do I find it?” page har cheez ka seedha raasta hai: naya feature ho to wahan bhi jodo.

App din me ek baar `GET /api/v1/app` se dekhti hai ki website par nayi APK hai ya nahi, aur Today par card dikhati hai.

## Ghar aur khana

- `wish`: “Aaj kya khayein?” (`cook`) aur “Ye le aana” (`bring`) ki list, admin me “Food and requests”. Photo app ke andar hoti hai (`app/assets/dish/`), partner ko sirf item ka id jaata hai, photo nahi. Nayi photo ke liye app update chahiye, tab tak emoji dikhta hai.
- Photo ka naam, photographer aur licence `app/assets/dish/credits.json` me hai. Ye Settings > Photo credits me aur bheje gaye card par dikhta hai. CC licence ki ye shart hai, ise mat hatao.
- GIF stickers (`app/assets/gif/`) hamare banaye hue hain, emoji Noto Color Emoji (OFL) ke hain. Kisi GIF website se kuch nahi aata, isliye internet ya API key nahi lagti.
- “Ghar aa rahe hain” me location kabhi nahi jaati, sirf user ka chuna hua waqt.

### Photo, emoji aur surprise

- **Khel ka round** (`ui/round_page.dart`): poora round ya ek sawaal pehle bhej do, apna jawab dena zaroori nahi; dono ke jawab baad me milaye jaate hain.
- **Raasta** (`ui/trip.dart`): ghar aane ka andaza sirf ghadi se chalta hai, location kabhi nahi li jaati.
- Photo ke effect: rang aur kalakari `core/photo_looks.dart`, frame aur motion `core/photo_fx.dart`. Sab dot-dar-dot code se bante hain, koi bahari tasveer nahi.
- **Photo** (`core/photo.dart`, `ui/photo_page.dart`): phone par hi chhoti hoti hai, GPS jaisi andar ki jaankari hat jaati hai, aur cartoon, pencil, painting wagairah ya chalti photo banti hai. Phir apni alag key se lock ho kar `/api/v1/blob/ID` par jaati hai. Saamne wale ke phone par pahunchte hi server se mit jaati hai, warna 30 din baad.
- Phone par har photo alag encrypted file hai (`pics/`), gallery me tabhi jab user “Save” kare.
- **Emoji** (`ui/emoji.dart`): list `assets/emoji.json` (emojibase, MIT). `actOf` batata hai ki kaunsi emoji kaise hilegi.
- **Surprise** (`ui/gift.dart`): 2.5D, yaani shape ki parten jo hilane par alag alag chalti hain. Shader ya model file nahi, isliye har screen par saaf.
- **Chalti photo** (`core/movie.dart`): poore rang ke JPEG frame ek file me. GIF ke 256 rang se daane aate the; GIF ab sirf doosri app me share ya gallery me save karte waqt banta hai. 1.7.0 ya purani app ise nahi khol paati, dono phone update karo.
- **Users** (admin, sirf owner): jinhone app me apna email diya. Email optional hai, uski key alag banti hai, isliye server use mailbox, photo ya backup se nahi jod sakta. App hatane par ya ek saal na kholne par mit jaata hai.
- **Website** (`server/src/site.js`, `apk.js`): `/` English, `/hinglish` Hinglish, bina script aur cookie ke. APK admin se upload hoti hai, signature ki jaanch ke baad. Screenshots `server/admin/site/` me hain, asli app se liye hue.
- **Admin, "Add many at once"** (`server/src/bulk.js`, `sheet.js`): shayari, love messages, This or that aur khane/saamaan ki list ke liye Excel template. Upload par pehle har row dikhti hai, phir save hota hai.

### Chat ka backup

- **Phone par:** Backup > file, ya har hafte chune hue folder me (aakhri 2 rehte hain). File me message, photo, sab kuch hai, password se lock.
- **Server par (premium):** har 6 ghante me ek baar tak. Message ek bundle me, photo alag alag (`/api/v1/backup/ID/parts`) taaki dobara na jaayein. Ek couple member ke liye 400 MB. Bhar jaye to message phir bhi jaate hain, app bata deta hai.
- Purane message apne aap kabhi nahi mitte.

### Naya content purane server par

Seed me jo naya hai wo `up` par live server me apne aap jud jaata hai (`topUp` in `server/src/db.js`). Admin ne jo badla ya mitaya hai use nahi chhuta.
