# Deploy trailcam.sh

The site is the Worker `trailcam-install` in The SiC Lab’s Cloudflare account, built on **Workers Static Assets**. Cloudflare serves `public/` and applies `public/_headers` directly to asset responses, including `/install`. The custom domain `trailcam.sh` is attached to the Worker. [Workers Static Assets](https://developers.cloudflare.com/workers/static-assets/).

The site counts visits with The SiC Lab’s self-hosted Umami through a same-origin proxy. Analytics use no cookies, make no third-party requests from the visitor’s browser, and honor Do Not Track. Only `/u/*` runs the Worker first.

Deployment is manual. CI tests the installer and the analytics proxy. It does not use a Cloudflare token or deploy on push.

Deploys go through the gateway’s Cloudflare MCP (`execute`, `search`, `docs`), which holds the lab’s one Cloudflare login. Do not create Cloudflare API tokens for this site. Read the current [Direct Upload](https://developers.cloudflare.com/workers/static-assets/direct-upload/) docs before a deploy; the API can change.

## Before a deploy

1. Merge the change to `main` and wait for green CI. Locally, from the repository root:

   ```sh
   shellcheck public/install tests/install.sh && bash tests/install.sh
   node --test tests/worker.test.mjs
   ```

2. If the installer changed the package it installs, run `npm view @thesiclab/trailcam@latest version bin.trailcam repository.url`. Confirm a stable version, launcher `dist/cli.js`, and repository `thesiclab/trailcam`.
3. Note the version ID that is live now (`GET /accounts/{account_id}/workers/scripts/trailcam-install/deployments`). It is the rollback target.

## Upload a version

Upload a new version and deploy it. Do not re-upload the Worker with `PUT /workers/scripts/trailcam-install` and do not touch custom domains or routes: a version deploy leaves the `trailcam.sh` domain as it is. [Versions and deployments](https://developers.cloudflare.com/workers/versions-and-deployments/).

Run each step with the MCP `execute` tool, using the session’s authorization:

1. **Manifest.** `POST /accounts/{account_id}/workers/scripts/trailcam-install/assets-upload-session` with `{ "manifest": { "/index.html": { "hash", "size" }, ... } }`. List every file in `public/` except `_headers`, including the hidden folder `.well-known/`. The hash is the first 32 hex characters of SHA-256 over the file’s base64 text followed by its extension without the dot (`install` has none). The response gives an upload JWT and `buckets` of hashes to send.
2. **Files.** For each bucket, `POST /accounts/{account_id}/workers/assets/upload?base64=true` with `Authorization: Bearer <upload JWT>` and multipart form data: one part per hash, named by the hash, holding the base64 file text, with the file’s content type (`text/html`, `text/css`, `text/plain` for `security.txt`, `application/octet-stream` for `install`). The last upload returns the completion JWT. If `buckets` is empty, the manifest response JWT is already the completion JWT.
3. **Version.** `POST /accounts/{account_id}/workers/scripts/trailcam-install/versions` as multipart form data with a `metadata` (JSON) part and an `index.js` part containing `worker/index.js` (`application/javascript+module`):

   ```json
   {
     "compatibility_date": "2026-12-10",
     "main_module": "index.js",
     "bindings": [{ "name": "ASSETS", "type": "assets" }],
     "assets": {
       "jwt": "<completion JWT>",
       "config": { "_headers": "<contents of public/_headers>", "run_worker_first": ["/u/*"] }
     },
     "annotations": { "workers/message": "trailcam.sh <short sha>: <change>", "workers/commit_sha": "<full sha>" }
   }
   ```

   Keep the compatibility date, binding, and Worker-first routes in sync with `wrangler.jsonc`. Check that the returned version shows the `/install` headers rule. Note the version ID.
4. **Deploy.** `POST /accounts/{account_id}/workers/scripts/trailcam-install/deployments` with `{ "strategy": "percentage", "versions": [{ "version_id": "<new>", "percentage": 100 }] }`.

## Live checks

Compare the live files with the checkout **without executing the installer**:

```bash
set -o pipefail
curl -fsS https://trailcam.sh/install | cmp public/install - && curl -fsS https://trailcam.sh/ | cmp public/index.html -
curl -sSI https://trailcam.sh/install | grep -i -E 'content-type|cache-control'
curl -fsS https://trailcam.sh/u/m.js >/dev/null
```

`/install` must be `text/plain; charset=UTF-8` with `Cache-Control: no-cache`. The edge may serve the old files for a few seconds after the deploy.

## Roll back

Deploy the previous version ID at 100% with the same `deployments` call, then repeat the live checks.

## Changing the domain

Changing the custom domain is a separate operation through `/accounts/{account_id}/workers/domains`. A routine deploy never needs it. `wrangler.jsonc` records the intended Worker name, compatibility date, domain, and asset routing.
