# Launch ke kadam

## 1. Server

Poora tarika `deploy/README.md` me hai: Docker, MongoDB, Nginx, Certbot, Cloudflare, backup.

## 2. App ko sign karna

Key ek hi baar banti hai aur kabhi nahi badalti. Kho gayi to purane users ko update nahi diya ja sakta. Kisi ko mat bhejo, chat ya git me mat daalo.

1. Server par `./deploy/key.sh new`. Key `~/humdono-key` me banti hai. Us folder ki do copy surakshit jagah rakho.
2. GitHub > Settings > Secrets and variables > Actions me do secret: `KEYSTORE` (`key-for-github.txt` ka poora text) aur `KEYSTORE_PASSWORD` (`password.txt`).
3. GitHub > Actions > Build APK > Run workflow. Sign ki hui APK "Artifacts" me milti hai. Version pehle `app/pubspec.yaml` me badhao.
4. Server par `./deploy/key.sh on`: ab website sirf isi key wali APK legi.  Phir server se `~/humdono-key` hata do, copy jaanch kar.

Test key wali app (1.8.0 tak) ke upar ye install nahi hoti: backup, uninstall, install, restore.

Play Store ke liye wahi key upload key ban sakti hai: `flutter build appbundle`. Play App Signing me apni key hi dena, warna website aur Play wali app alag key ki ho jayengi.

Package ID `app.humdono.care` Play par jaane ke baad kabhi nahi badalta. Naam badalna ho to pehle badlo.

## 3. Launch se pehle ki list

- [ ] Naam, trademark aur Play Store par naam check
- [ ] Privacy policy aur niyam vakeel se jaanch, apna naam aur sampark jodna (admin > Privacy aur niyam)
- [ ] Lessons ko kisi doctor (gynaecologist) se padhwana
- [ ] Xiaomi, Vivo, Oppo, Samsung par: phone restart ke baad dawai ka reminder, raat bhar ke baad reminder, lock screen par kya dikhta hai
- [ ] Do asli phone par: link se judna, QR scan, chat, reply, unpair
- [ ] App band karke, aur phone ko raat bhar chhod kar: message ki notification turant aati hai?
- [ ] Pakki key lagi (upar kadam 2), aur Play apni key se sign kare to uska SHA-256 bhi `.env` ke `ANDROID_CERT` me comma ke baad
- [ ] Google push set karo (`deploy/README.md`), aur Play ke Data safety form me likho ki push ID (Device or other IDs) app chalane ke liye li jaati hai
- [ ] Data safety form me ye bhi: email address (optional, login aur app support ke liye), phone ka model aur app version. Kisi se share nahi, user khud mita sakta hai
- [ ] Admin > Pages > Privacy me naya text daal kar publish karo (`server/seed/content.json` me hai)
- [ ] Play Console me do cheezon ki wajah batani hogi: foreground service “special use” aur battery optimization ki chhoot. Google mana kare to `LineService` hata do, push akela kaafi hai
- [ ] Har admin ka 2-step login on karo (Mera account)
- [ ] Purane shayaron ki 100 shayari ek baar chhapi kitaab (jaise Deewan-e-Ghalib) se milao
- [ ] Dish photos: zyadatar CC BY-SA licence ki hain. Commercial use chalta hai, par credit dikhana zaroori hai (Settings > Photo credits aur card par). Vakeel ko `app/assets/dish/credits.json` dikhana
- [ ] Asli phone par WhatsApp me GIF aur photo card bhej kar dekhna
- [ ] Play Store listing ke liye English privacy policy: admin me abhi Hinglish aur Hindi hai
- [ ] Is saal ke tyohaaron ki sahi date admin panel me daalo
- [ ] Do asli phone par: photo, chalti photo, surprise, emoji; phir photo ko Gallery me save karna
- [ ] Login: ek phone par banao, doosre par usi email aur password se login karo, phir sirf recovery code se bhi
- [ ] Har hafte wala folder backup: folder chuno, file dikhni chahiye
- [ ] Backup banao, app hatao, dobara install karo, wapas lao: password se aur recovery code se
- [ ] Play Console: Health apps declaration, Data safety form, 18+ target audience, exact alarm ki wajah (dawai ke reminder)
- [ ] Naye personal account ke liye 12 testers, 14 din closed test
- [ ] Hafta 4 me 25% log active hain? (admin > Dashboard)

## 4. Paid premium se pehle

Play Store payment (Google Play Billing) abhi juda nahi hai, kyunki uske liye Play Console account aur wahan bana product chahiye. Tab tak premium admin ke code se khulta hai.

1. Play Console me subscription banao
2. App me `in_app_purchase` jodo, server par purchase token Google se verify karo, phir wahi premium token do jo code wala raasta deta hai (`/api/v1/premium/redeem`)
3. Admin > App settings me "Premium abhi sabke liye free" off karo aur Publish karo
