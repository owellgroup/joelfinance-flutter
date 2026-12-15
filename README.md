# JoelFinance (Flutter)

Personal finance, forex, and project management. Runs on Android, Linux desktop, and the web.
The live API is `https://joelfinance-backend.onrender.com`.

## Deploy the web app to Cloudflare

Cloudflare does not have Flutter installed, so build on your own machine and upload the result.

```
flutter build web --release --no-web-resources-cdn
npx wrangler deploy
```

- `--no-web-resources-cdn` puts the renderer (CanvasKit) and fonts inside `build/web`, so the page does not
  depend on `gstatic.com`. A blocked or slow CDN is a common reason for a blank page.
- `wrangler.jsonc` serves `build/web` and falls back to `index.html` for any path (single page app).
- `web/_headers` stops the browser from caching the loader files, so a new deploy shows up straight away.
- If you use Cloudflare Pages instead, upload the `build/web` folder. No extra config is needed.

If the page is blank:

1. The page now shows a "Loading..." screen. If it turns into "could not start", the message names the file that failed.
2. In the Cloudflare dashboard, turn off **Rocket Loader** and **Auto Minify** for the domain (Speed > Optimization).
   They rewrite the Flutter scripts and leave the page empty.
3. Purge the Cloudflare cache after each deploy, and hard-reload the browser (Ctrl+Shift+R) once so the old
   service worker is replaced.
4. On the Render backend set `CORS_ALLOWED_ORIGINS=https://your-domain`, `COOKIE_SECURE=true`,
   `COOKIE_SAME_SITE=None`, otherwise sign-in is blocked by the browser.

## Android

`file_picker` is pinned to 10.3.x. Version 11 skips compiling its Android code when the Android Gradle
plugin is 9 or newer, which breaks this project (it keeps `android.builtInKotlin=false` because other
plugins still apply the Kotlin plugin). Run `flutter clean` once after pulling this change.
