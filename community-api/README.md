# KinetiDesk Community API (Cloudflare Worker + R2 + D1)

Powers **direct, in-app, start-to-finish Community Hub uploads** for KinetiDesk across macOS, Windows, and Linux — no GitHub Issues, no 10 MB drag-and-drop cap, and **zero egress fees**.

- **Free Tier:** 10 GB R2 storage, unlimited free bandwidth, 100k Worker requests/day.
- **File Sizes:** Up to **100 MB** per wallpaper (configurable via `MAX_UPLOAD_MB`).
- **Supported Media:** `.gif`, `.mp4`, `.mov`, `.m4v`, `.webm`, `.png`, `.jpg`, `.jpeg`, `.webp`, `.heic` (with HTTP `Range` support for smooth looping video).
- **Moderation:** Clean uploads publish live immediately; flagged items go to the **in-app Review Queue** (`X-Admin-Key`).

## One-Time Setup (~2 Minutes)

```bash
cd community-api
npm install
npx wrangler login

# 1. Create the R2 bucket for media files
npx wrangler r2 bucket create kinetidesk-community

# 2. Create the D1 database for catalog metadata
npx wrangler d1 create kinetidesk-community-db
# Copy the printed database_id into wrangler.toml

# 3. Initialize database schema
npm run db:init

# 4. Set your private admin moderation key (used in KinetiDesk -> Community -> Review Queue)
npx wrangler secret put ADMIN_KEY

# 5. Deploy!
npm run deploy
```

Wrangler prints your live URL, e.g.:
`https://kinetidesk-community-api.<your-subdomain>.workers.dev`

Paste that URL into **KinetiDesk → Settings → Updates → Community API URL** (or set it as the default in `WallpaperModels.swift` / `desktop/src/main.js` and rebuild so every user connects automatically!).
