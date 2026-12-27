# Humdono server par lagana

`https://humdono.equzex.com` ke liye. Sab kuch `humdono` naam ke alag Docker stack me chalta hai.

```
Phone → Cloudflare → Nginx (server ka, 443) → 127.0.0.1:18180 → app → MongoDB
```

## Baaki projects se alag kaise hai

- MongoDB iska apna hai. Kisi doosre project ka MongoDB use nahi hota, aur iska koi port bahar nahi khulta.
- App sirf `127.0.0.1` par khulta hai. Port 18180 bhara ho to script agla khaali port le leti hai.
- Memory ki hadd: app 384 MB, MongoDB 1 GB.
- Nginx me sirf ek nayi file banti hai: `/etc/nginx/conf.d/humdono.equzex.com.conf`. Galat nikle to wapas ho jaati hai aur Nginx reload nahi hota.
- Certbot `certonly` me chalta hai, wo kisi site ki config nahi badalta.

## 1. Pehle dekh lo (kuch badalta nahi)

```bash
bash deploy/check.sh
```

## 2. Cloudflare

DNS me `humdono` naam ka `A` record server ke IP par, Proxy on (orange). SSL mode **Full (strict)** hona chahiye. Ye mode poore `equzex.com` par lagta hai, isliye badalne se pehle dekh lo ki baaki sites ke paas sahi certificate hai.

## 3. App aur database

```bash
ADMIN_EMAIL=aap@example.com ./deploy/humdono.sh up
```

Passwords `deploy/.env` me bante hain. Admin ka pehla password wahin se dekho aur login karke badal lo. `.env` ki ek copy surakshit jagah rakho.

## 4. Nginx aur SSL

```bash
sudo ./deploy/humdono.sh web
```

Certificate na mile to Cloudflare me is ek record ko thodi der "DNS only" (grey) karo, dobara chalao, phir orange. Aage certificate khud renew hota hai. Server par pehle se `*.equzex.com` ka Let's Encrypt certificate ho to script wahi use karti hai. Cloudflare Origin certificate ho to `.env` me `SSL_CERT` aur `SSL_KEY` likh do.

## 5. Roz ka backup

```bash
sudo ./deploy/humdono.sh cron
```

Aakhri 14 backup `deploy/backups/` me rehte hain. Ye usi server par hain, isliye kabhi kabhi ek copy bahar bhi rakho.

## 6. App website se download karwana

Admin → **App download** → Upload APK → **Put on website**. Phir `https://humdono.equzex.com` par button aa jaata hai.

- Server file ko khud jaanchta hai: Humdono ka release build ho, `ANDROID_CERT` wali key se sign ho, aur raste me badla na ho. Warna file nahi leta. Key badle to pehle `ANDROID_CERT` me nayi key jodo.
- File 1 MB ke tukdon me jaati hai, isliye Nginx ya Cloudflare ki limit badalni nahi padti.
- Teen version rehte hain. APK roz ke backup me nahi jaati, warna backup bahut bada ho jaata.

## Baaki kaam

| Kaam | Command |
|---|---|
| Haal dekhna | `./deploy/humdono.sh status` |
| Naya code lagana | code badlo, phir `./deploy/humdono.sh up` |
| Backup | `./deploy/humdono.sh backup` |
| Wapas lana | `./deploy/humdono.sh restore deploy/backups/FILE.gz` |
| Website band, data surakshit | `sudo ./deploy/humdono.sh web-off` |

`docker compose down -v` kabhi mat chalao: `-v` database mita deta hai.

## Dhyan rakhna

- **Cloudflare captcha:** app captcha hal nahi kar sakta, isliye `/api/` par challenge nahi lagna chahiye. Security rules > Custom rule, sabse upar, Action **Skip**, sab options tick:

  ```
  (http.host eq "humdono.equzex.com" and (starts_with(http.request.uri.path, "/api/") or http.request.uri.path eq "/healthz"))
  ```

  "Bot Fight Mode" (free plan) kisi rule se skip nahi hota. Wo on ho to use band karo, ya is record ko "DNS only" rakho.
- **Cloudflare ke IP:** `nginx/cloudflare-ips.txt` me hain. Kabhi badlein to [cloudflare.com/ips](https://www.cloudflare.com/ips/) se file badal kar `web` dobara chalao.
- **Nginx Docker me ho:** `web` command host ke Nginx ke liye hai. Us haal me Nginx ko is app ke network se jodna padega.
- **Google push (notification bina “Connected” line ke):**
  1. https://console.firebase.google.com par project banao (Google Analytics ki zaroorat nahi).
  2. **Add app > Android**, package name `app.humdono.care`. `google-services.json` download karo. Aage ke steps chhod do.
  3. **Project settings > Service accounts > Generate new private key**. Ye file raaz hai: kisi ko mat bhejo, GitHub par mat daalo.
  4. Dono file server par le jao aur `./humdono.sh push google-services.json key-file.json` chalao. Pehle Google se jaancha jaata hai, phir save hota hai. Band karna ho to `./humdono.sh push-off`.
- **Turant message, jab Google push na ho:** har jude hue phone ka ek connection khula rehta hai. Nginx har connection par do ginta hai aur ye hadd (`worker_connections`, Ubuntu me 768 har worker) sabhi sites ki saanjhi hai. 500 se zyada log judne se pehle ise `/etc/nginx/nginx.conf` me badhao.
- **Link seedha app me khule:** server `/.well-known/assetlinks.json` deta hai. App kisi nayi key se sign ho to `.env` me `ANDROID_CERT` me uska SHA-256 likh kar `up` chalao.
- **Ek hi app container chalao.** Rate limit aur message ka kram usi ek process me sambhalta hai.
- **MongoDB 8** ko AVX wala CPU chahiye. `check.sh` bata deta hai.
