import { test, beforeEach, afterEach } from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { matchesGlob } from "node:path";
import worker from "../worker/index.js";

const realFetch = globalThis.fetch;
let calls;
const assets = { fetch: async (req) => new Response(`asset:${new URL(req.url).pathname}`, { status: 200 }) };
const env = { ASSETS: assets };

beforeEach(() => {
  calls = [];
  globalThis.fetch = async (url, init) => {
    calls.push({ url: String(url), init });
    return new Response("upstream", {
      status: 200,
      headers: { "content-type": "text/javascript", "set-cookie": "a=b", "cache-control": "max-age=60" },
    });
  };
});
afterEach(() => {
  globalThis.fetch = realFetch;
});

test("GET /u/m.js is proxied to mabus.ai without cookies", async () => {
  const req = new Request("https://trailcam.sh/u/m.js", {
    headers: { "user-agent": "UA/1", "cf-connecting-ip": "203.0.113.9", cookie: "s=1", authorization: "Bearer x" },
  });
  const res = await worker.fetch(req, env);
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, "https://mabus.ai/u/m.js");
  assert.equal(calls[0].init.method, "GET");
  const h = calls[0].init.headers;
  assert.equal(h.get("user-agent"), "UA/1");
  assert.equal(h.get("x-forwarded-for"), "203.0.113.9");
  assert.equal(h.get("cookie"), null);
  assert.equal(h.get("authorization"), null);
  assert.equal(res.status, 200);
  assert.equal(await res.text(), "upstream");
  assert.equal(res.headers.get("content-type"), "text/javascript");
  assert.equal(res.headers.get("set-cookie"), null);
});

test("POST /u/c is proxied with its body", async () => {
  const req = new Request("https://trailcam.sh/u/c", {
    method: "POST",
    body: '{"type":"event"}',
    headers: { "content-type": "application/json", "user-agent": "UA/2", "cf-connecting-ip": "198.51.100.7", cookie: "s=1" },
  });
  const res = await worker.fetch(req, env);
  assert.equal(calls[0].url, "https://mabus.ai/u/c");
  assert.equal(calls[0].init.method, "POST");
  assert.equal(new TextDecoder().decode(calls[0].init.body), '{"type":"event"}');
  assert.equal(calls[0].init.headers.get("content-type"), "application/json");
  assert.equal(calls[0].init.headers.get("x-forwarded-for"), "198.51.100.7");
  assert.equal(calls[0].init.headers.get("cookie"), null);
  assert.equal(res.headers.get("set-cookie"), null);
});

test("wrong methods on the proxied paths get 405 and nothing is fetched", async () => {
  const a = await worker.fetch(new Request("https://trailcam.sh/u/m.js", { method: "POST", body: "x" }), env);
  const b = await worker.fetch(new Request("https://trailcam.sh/u/c"), env);
  assert.equal(a.status, 405);
  assert.equal(b.status, 405);
  assert.equal(calls.length, 0);
});

test("other /u/ paths and every other path go to static assets, never upstream", async () => {
  for (const p of ["/u/other", "/u/m.js/", "/u/../x", "/", "/notes/"]) {
    const res = await worker.fetch(new Request(`https://trailcam.sh${p}`), env);
    assert.match(await res.text(), /^asset:/);
  }
  assert.equal(calls.length, 0);
});

test("/install resolves to the unmodified static asset without running the Worker", async () => {
  const configUrl = new URL("../wrangler.jsonc", import.meta.url);
  const { assets: { directory, run_worker_first } } = JSON.parse(await readFile(configUrl, "utf8"));
  const url = new URL("https://trailcam.sh/install");

  // An existing static file is served directly if its path does not match a Worker-first glob.
  assert.equal(run_worker_first.some((pattern) => matchesGlob(url.pathname, pattern)), false);
  const asset = new URL(`.${url.pathname}`, new URL(`${directory}/`, configUrl));
  assert.equal(asset.href, new URL("../public/install", import.meta.url).href);
  assert.match(await readFile(asset, "utf8"), /^#![^\n]*\bbash\b/);

  const headers = await readFile(new URL("_headers", asset), "utf8");
  const installRule = headers.match(/^\/install\r?\n((?:[ \t]+[^\r\n]+\r?\n?)*)/m)?.[1];
  assert.match(installRule ?? "", /^\s+Content-Type: text\/plain; charset=UTF-8\r?$/mi);
  assert.match(installRule ?? "", /^\s+Cache-Control: no-cache\r?$/mi);
});

test("/.well-known/security.txt is published as UTF-8 plain text", async () => {
  const root = new URL("../public/", import.meta.url);
  assert.match(await readFile(new URL(".well-known/security.txt", root), "utf8"), /^Contact: mailto:/m);
  const headers = await readFile(new URL("_headers", root), "utf8");
  assert.match(headers, /^\/\.well-known\/security\.txt\r?\n\s+Content-Type: text\/plain; charset=utf-8\r?$/m);
});
