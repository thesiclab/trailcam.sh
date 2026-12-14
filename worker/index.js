// Worker for https://trailcam.sh: static assets (dist/) plus a same-origin proxy for Umami.
// wrangler.jsonc sets assets.run_worker_first to ["/u/*"], so this script runs for /u/ requests only;
// every other path is served from assets directly.
// Docs: https://developers.cloudflare.com/workers/static-assets/binding/
const UMAMI = "https://mabus.ai";

// Response headers passed back from Umami. Nothing else, so no Set-Cookie ever reaches a visitor.
const PASS_BACK = ["content-type", "cache-control", "etag"];

async function proxy(request, upstreamPath) {
  const headers = new Headers();
  const ua = request.headers.get("user-agent");
  if (ua) headers.set("user-agent", ua);
  const ip = request.headers.get("cf-connecting-ip");
  if (ip) headers.set("x-forwarded-for", ip);
  const type = request.headers.get("content-type");
  if (type && request.method === "POST") headers.set("content-type", type);
  // No cookie, authorization or other header from the visitor is forwarded.

  const init = { method: request.method, headers, redirect: "manual" };
  if (request.method === "POST") init.body = await request.arrayBuffer();
  const upstream = await fetch(`${UMAMI}${upstreamPath}`, init);

  const out = new Headers();
  for (const name of PASS_BACK) {
    const value = upstream.headers.get(name);
    if (value) out.set(name, value);
  }
  return new Response(upstream.body, { status: upstream.status, headers: out });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (url.pathname === "/u/m.js") {
      if (request.method === "GET") return proxy(request, "/u/m.js");
      return new Response("Method Not Allowed", { status: 405, headers: { allow: "GET" } });
    }
    if (url.pathname === "/u/c") {
      if (request.method === "POST") return proxy(request, "/u/c");
      return new Response("Method Not Allowed", { status: 405, headers: { allow: "POST" } });
    }

    return env.ASSETS.fetch(request);
  },
};
