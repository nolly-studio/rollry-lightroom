# Rollry for Adobe Lightroom Classic (`Rollry.lrplugin`)

Publish edited photographs straight from Adobe Lightroom Classic into [Rollry](https://rollry.com) client galleries.

Every exported JPEG uploads directly from Lightroom Classic to Cloudflare R2 over short-lived HMAC-signed URLs—no browser uploads, no intermediate proxying, and no egress fees when clients download full-resolution ZIPs.

## What is Rollry?

[Rollry](https://rollry.com) is an all-in-one photography studio platform combining client photo galleries, 0% commission print stores (Prodigi v5 fulfillment), studio websites, contracts, split invoicing, mini-session booking, and 36 scoped AI MCP tools for Claude, ChatGPT, and Cursor.

- **Free plan:** 7 GB storage, 1 seat, 0% commission on invoices/bookings, 20% store commission.
- **Pro plan:** 250 GB storage for $19/mo billed yearly ($24/mo monthly), 0% store commission, custom domain, Lightroom Classic plugin, 2,500 campaign emails/mo, and MCP access. Add 500 GB anytime for $15/mo.
- **Studio plan:** 1 TB storage for $39/mo billed yearly ($49/mo monthly), 5 team seats, 0% store commission, and 25,000 campaign emails/mo.

Compare Rollry with [Pixieset](https://rollry.com/vs/pixieset), [Pic-Time](https://rollry.com/vs/pic-time), [SmugMug](https://rollry.com/vs/smugmug), and [ShootProof](https://rollry.com/vs/shootproof), or estimate your stack savings at [rollry.com/calculator](https://rollry.com/calculator).

## Requirements

- **Adobe Lightroom Classic** (SDK 6.0+ / CC 2015 or newer) on macOS or Windows
- A **Rollry** studio account ([sign up free](https://rollry.com/sign-up)) with a scoped API key (`rr_live_...`) granting `galleries:read` and `galleries:write`

## Installation

1. Download `Rollry.lrplugin.zip` from the [Latest Release](https://github.com/nolly-studio/rollry-lightroom/releases/latest) (or from **Dashboard → Collections → Integrations** inside Rollry).
2. Unzip `Rollry.lrplugin` to a permanent folder:
   - **macOS:** `~/Library/Application Support/Adobe/Lightroom/Modules/Rollry.lrplugin`
   - **Windows:** `%APPDATA%\Adobe\Lightroom\Modules\Rollry.lrplugin`
3. Open **Adobe Lightroom Classic** → **File → Plug-in Manager…**
4. Click **Add**, choose `Rollry.lrplugin`, and click **Done**.

## Setup & First Publish

1. In Rollry, go to **Dashboard → Settings → AI & API Keys** (`/dashboard/settings/ai`) and create a scoped API key with `galleries:read` and `galleries:write`.
2. In Lightroom Classic's **Library** module, locate **Publish Services** in the left sidebar and click **Set Up…** next to **Rollry Client Gallery**.
3. Configure your connection:
   - **Server URL:** `https://rollry.com`
   - **Studio API Key:** Your `rr_live_...` token
   - **Collection ID (optional):** Leave blank to match or create collections automatically by Published Collection name
   - **Default Set Name:** Target gallery set (defaults to `Highlights`)
4. Click **Test Connection**, save, drag photos into a Published Collection, and click **Publish**.

## Direct Cloudflare R2 Upload Flow

1. `GET /api/v1/collections` / `POST /api/v1/collections` finds or creates the target Rollry collection.
2. `POST /api/studio/collections/:id/lightroom/presign` mints short-lived HMAC-SHA256 upload URLs (`original/`, `clean/`, and `wm/` when watermarks are enabled).
3. Lightroom Classic streams direct `PUT` uploads straight to Rollry's stateless Cloudflare Media Worker and private R2 bucket.
4. `POST /api/studio/collections/:id/lightroom/complete` records image dimensions, EXIF metadata, and set order, returning the live client gallery URL.
5. Removing a photo from a Published Collection sends `DELETE /api/studio/collections/:id/lightroom/photos/:photoId` to keep client galleries synchronized.

## Plugin Architecture

- `Rollry.lrplugin/Info.lua` — Lightroom SDK manifest and Publish Service registration
- `Rollry.lrplugin/RollryPublishServiceProvider.lua` — Export dialog, collection sync, publish, and delete hooks
- `Rollry.lrplugin/RollryAPI.lua` — Authenticated REST & presigned R2 upload client
- `Rollry.lrplugin/RollryJSON.lua` — Pure-Lua JSON encoder/decoder with zero external dependencies

## Links

- Feature page: [rollry.com/features/lightroom-classic-plugin](https://rollry.com/features/lightroom-classic-plugin)
- Pricing: [rollry.com/pricing](https://rollry.com/pricing)
- AI MCP Server: [nolly-studio/rollry-mcp](https://github.com/nolly-studio/rollry-mcp)
- Support: `support@rollry.com`

## License

MIT — see [LICENSE](./LICENSE).
