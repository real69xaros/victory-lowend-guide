// VIctory launcher report relay (Cloudflare Worker).
//
// The launcher sends a session report here (a short text and the report zip); the Worker forwards it to the
// developer's Discord channel. The Discord webhook lives only in this Worker's secret DISCORD_WEBHOOK, never in
// the launcher or the repository (Discord deletes webhooks it finds in public code, and anyone could read it).
//
// What it lets through: a POST to /report with a text field `content` (a report summary, at most 1,900
// characters, starting with "**Launcher ") and one file `report` (a .zip of at most 8 MB). Mentions are
// switched off. At most REPORTS_PER_HOUR reports per address per hour (per Worker instance).
//
// Setup: see README.md next to this file.

const MAX_ZIP = 8 * 1024 * 1024;
const MAX_TEXT = 1900;
const REPORTS_PER_HOUR = 6;
const seen = new Map(); // address -> [times]

function limited(ip) {
  const now = Date.now();
  const times = (seen.get(ip) || []).filter((t) => now - t < 3600_000);
  if (times.length >= REPORTS_PER_HOUR) {
    seen.set(ip, times);
    return true;
  }
  times.push(now);
  seen.set(ip, times);
  if (seen.size > 5000) seen.clear();
  return false;
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === 'GET' && url.pathname === '/') {
      return new Response('VIctory report relay: up\n', { headers: { 'content-type': 'text/plain' } });
    }
    if (request.method !== 'POST' || url.pathname !== '/report') {
      return new Response('not found\n', { status: 404 });
    }
    if (!env.DISCORD_WEBHOOK) {
      return new Response('relay not set up (no DISCORD_WEBHOOK secret)\n', { status: 503 });
    }
    const length = Number(request.headers.get('content-length') || '0');
    if (length > MAX_ZIP + 64 * 1024) {
      return new Response('too large\n', { status: 413 });
    }
    const ip = request.headers.get('cf-connecting-ip') || 'unknown';
    if (limited(ip)) {
      return new Response('too many reports, try later\n', { status: 429 });
    }
    let form;
    try {
      form = await request.formData();
    } catch {
      return new Response('expected a form\n', { status: 400 });
    }
    const content = String(form.get('content') || '');
    const file = form.get('report');
    if (!content.startsWith('**Launcher ') || content.length > MAX_TEXT) {
      return new Response('not a report\n', { status: 400 });
    }
    if (!file || typeof file === 'string' || file.size > MAX_ZIP || !/\.zip$/i.test(file.name || '')) {
      return new Response('expected a .zip report\n', { status: 400 });
    }
    // A zip starts with "PK".
    const head = new Uint8Array(await file.slice(0, 2).arrayBuffer());
    if (head[0] !== 0x50 || head[1] !== 0x4b) {
      return new Response('not a zip\n', { status: 400 });
    }
    const out = new FormData();
    out.append('payload_json', JSON.stringify({ content, username: 'VIctory reports', allowed_mentions: { parse: [] } }));
    out.append('files[0]', file, file.name.replace(/[^\w.\-]/g, '_'));
    const sent = await fetch(env.DISCORD_WEBHOOK, { method: 'POST', body: out });
    if (!sent.ok) {
      return new Response(`discord said ${sent.status}\n`, { status: 502 });
    }
    return new Response('sent\n');
  },
};
