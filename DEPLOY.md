# Deploy trailcam.sh

Use **Workers Static Assets** rather than Pages. Both can host a static site at an apex and serve static requests without a per-request charge. Workers serves `public/` directly without a function, a build, or a second hosting project. The custom domain lives in the same Wrangler config as the assets. [Workers Static Assets](https://developers.cloudflare.com/workers/static-assets/) · [Pages comparison](https://developers.cloudflare.com/workers/static-assets/migration-guides/migrate-from-pages/).

Deployment is manual. CI tests the script. It does not use a Cloudflare token or deploy on push.

## Before the first deploy

1. Create the empty public `thesiclab/trailcam.sh` GitHub repository and publish the reviewed local commit there. Do not initialize a second README or license on GitHub.
2. Confirm the real Trailcam release is available, not the `0.0.0` name reservation. Run `npm view trailcam@1.0.1 version bin.trailcam repository.url` and `npm view trailcam@latest version bin.trailcam repository.url`. Both must point to the lab's Trailcam repo and show `dist/cli.js`; latest must be 1.0.1 or newer. A GitHub release alone does not make the npm binary available.
3. In The SiC Lab’s Cloudflare account, check that the `trailcam.sh` zone is **Active** and uses `chuck.ns.cloudflare.com` and `walk.ns.cloudflare.com`. The apex must be free for this Worker. Do **not** create an A, AAAA or CNAME record. A [Workers Custom Domain](https://developers.cloudflare.com/workers/configuration/routing/custom-domains/) provisions the DNS record and TLS certificate. Stop if there is an existing hostname conflict.
4. Create a short-lived [custom API token](https://developers.cloudflare.com/fundamentals/api/get-started/create-token/) named `trailcam-install-bootstrap`. Scope it to **The SiC Lab account only**. For this first deploy grant **Workers product → Admin** (creating a new Worker requires product-level Admin), plus **Zone → Workers Routes → Write** for **trailcam.sh only** (attaching the apex). Do not grant DNS Edit, Pages, storage or access to other zones. [Workers roles, scoping and Wrangler command requirements](https://developers.cloudflare.com/workers/authorization/workers/).

## Run the deploy

Use a trusted terminal, from the repository root, with Node 22.19+ and npm. Supply `CLOUDFLARE_ACCOUNT_ID` and `CLOUDFLARE_API_TOKEN` in the environment through your secret manager. Do not put the token in a file in this checkout, in shell history, or in GitHub. [Wrangler environment variables](https://developers.cloudflare.com/workers/ci-cd/external-cicd/github-actions/).

```sh
shellcheck public/install tests/install.sh && bash tests/install.sh
```

When the checks pass and the release is approved, run interactively:

```sh
npx --yes wrangler@4.173.1 deploy --config wrangler.jsonc
```

This publishes `public/` and binds only `trailcam.sh` to `trailcam-install`. Decline any prompt to replace an existing origin or DNS record. No separate `www` or `workers.dev` endpoint is configured. After DNS and TLS are ready, check the live page and compare the installer **without executing it**:

```bash
set -o pipefail
curl -fsS https://trailcam.sh/ -o /dev/null && curl -fsS https://trailcam.sh/install | cmp public/install -
```

Only then merge links to the public site. Revoke the bootstrap token after launch.

## Later asset updates

Use a separate token with **Editor on the existing `trailcam-install` Worker only**. To avoid changing the custom-domain trigger, upload and deploy a version instead of reapplying triggers:

```sh
npx --yes wrangler@4.173.1 versions upload --config wrangler.jsonc
npx --yes wrangler@4.173.1 versions deploy --config wrangler.jsonc
```

Select the version ID printed by the upload and send 100% of traffic to it. Repeat the live checks. If a change fails, use `npx --yes wrangler@4.173.1 rollback --config wrangler.jsonc` and confirm the known-good version. [Versions and deployments](https://developers.cloudflare.com/workers/versions-and-deployments/).

Changing the domain itself is a separate operation: use Workers **product-level Editor** and **Workers Routes Write** on the affected zone. Cloudflare documents that custom-domain management does not support per-Worker roles. Do not keep bootstrap Admin or zone permissions on the routine asset-deploy token.
