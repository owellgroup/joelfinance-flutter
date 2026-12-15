# JoelFinance (Flutter)

Personal finance, forex, and project management. Runs on Android, Linux desktop, and the web.
The live API is `https://joelfinance-backend.onrender.com`.

## Deploy the web app to Cloudflare

The browser needs the **built** app (`build/web`), not the `web/` source folder. If the site shows
`GET /flutter_bootstrap.js 404`, the `web/` folder was deployed: `flutter_bootstrap.js` only exists after
`flutter build web`.

### Option A: let Cloudflare build it from GitHub (recommended)

Workers & Pages > your project > Settings > Build:

| Setting | Value |
| --- | --- |
| Build command | `bash cloudflare-build.sh` |
| Deploy command (Workers) | `npx wrangler deploy` |
| Output directory (Pages only) | `build/web` |
| Root directory | leave empty (this repo is the Flutter app) |

`cloudflare-build.sh` installs Flutter 3.35.7, builds the web app, and stops the deploy if the loader file is missing.
`wrangler.jsonc` serves `build/web` and falls back to `index.html` for any path.

### Option B: build on your computer and upload

```
flutter build web --release --no-web-resources-cdn
npx wrangler deploy
```

- `--no-web-resources-cdn` puts the renderer (CanvasKit) and fonts inside `build/web`, so the page does not
  depend on `gstatic.com`.
- `web/_headers` stops the browser from caching the loader files, so a new deploy shows up straight away.

### If the page is blank

1. The page shows a "Loading..." screen. If it turns into "could not start", the message names the file that failed.
2. In the Cloudflare dashboard, turn off **Rocket Loader** and **Auto Minify** for the domain (Speed > Optimization).
   They rewrite the Flutter scripts and leave the page empty.
3. Purge the Cloudflare cache after each deploy, and hard-reload the browser (Ctrl+Shift+R) once so the old
   service worker is replaced.
4. On the Render backend set
   `CORS_ALLOWED_ORIGINS=https://myfinance.owellgraphics.com,https://finance.owellgraphics.com`,
   `COOKIE_SECURE=true`, and `COOKIE_SAME_SITE=None`, otherwise sign-in is blocked by the browser.

## Android

`file_picker` is pinned to 10.3.x. Version 11 skips compiling its Android code when the Android Gradle
plugin is 9 or newer, which breaks this project (it keeps `android.builtInKotlin=false` because other
plugins still apply the Kotlin plugin). Run `flutter clean` once after pulling this change.
