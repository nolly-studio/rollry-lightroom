# Rollry Publish Plugin for Adobe Lightroom Classic (`Rollry.lrplugin`)

Publish edited photographs directly from Adobe Lightroom Classic into your Rollry Client Galleries — with zero intermediate proxying. Every JPEG uploads directly from Lightroom Classic to Cloudflare R2 using short-lived HMAC-signed URLs.

## Requirements

- Adobe Lightroom Classic (SDK 6.0+ / CC 2015 or newer)
- A Rollry Studio account with a scoped API key (`rr_live_...`) containing `galleries:read` and `galleries:write` scopes

## Installation

1. Download `Rollry.lrplugin.zip` from **Collections → Integrations** in your Rollry dashboard (or use the `plugins/rollry-lightroom/Rollry.lrplugin` folder from this repository).
2. Extract `Rollry.lrplugin` to a permanent folder on your computer:
   - **macOS:** `~/Library/Application Support/Adobe/Lightroom/Modules/Rollry.lrplugin`
   - **Windows:** `%APPDATA%\Adobe\Lightroom\Modules\Rollry.lrplugin`
3. Open Adobe Lightroom Classic and go to **File → Plug-in Manager…**
4. Click **Add**, select `Rollry.lrplugin`, and click **Done**.

## Setup & Publishing

1. In Rollry, open **Settings → AI & API Keys** (`/dashboard/settings/ai`) and generate a key with `galleries:read` and `galleries:write`.
2. In Lightroom Classic's **Library** module, find **Publish Services** in the left panel and click **Set Up…** next to **Rollry Client Gallery**.
3. Enter:
   - **Server URL:** Your Rollry base URL (e.g. `https://rollry.com` or `http://localhost:3000` for local development).
   - **Studio API Key:** Paste your `rr_live_...` token.
   - **Collection ID (optional):** Leave blank to automatically match or create a Rollry collection using each Published Collection's name.
   - **Default Set Name:** Name of the target photo set inside the collection (defaults to `Highlights`).
4. Click **Test Connection**, save, drag photos into a Published Collection, and click **Publish**.

## How Direct Uploads Work

1. `GET /api/v1/collections` / `POST /api/v1/collections` resolves or creates the target Rollry collection.
2. `POST /api/studio/collections/:id/lightroom/presign` issues signed Cloudflare Media Worker PUT URLs (`original/`, `clean/`, and `wm/` when watermarks are enabled).
3. Lightroom Classic executes direct `PUT` requests straight to the Media Worker (`apps/media-worker`).
4. `POST /api/studio/collections/:id/lightroom/complete` registers the photo metadata in Rollry and returns the published gallery deep link.
5. Removing a photo from a Published Collection calls `DELETE /api/studio/collections/:id/lightroom/photos/:photoId` to keep your gallery in sync.
