// GitHub public-key relay only. Never forward incoming credentials or follow redirects.
const MAX_BYTES = 256 * 1024;
const USERNAME = /^[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*$/;
const KEY_LINE = /^(?:ssh-|ecdsa-|sk-)[A-Za-z0-9@._+-]+[ \t]+[A-Za-z0-9+/]+={0,2}(?:[ \t]+[^\r\n\x00]*)?$/;

function reply(body, status = 200, extra = {}) {
  return new Response(body, {status, headers: {
    'Content-Type': 'text/plain; charset=utf-8',
    'Cache-Control': 'no-store, max-age=0',
    'X-Content-Type-Options': 'nosniff',
    ...extra,
  }});
}

export async function onRequest({request, params}) {
  if (request.method !== 'GET') return reply('Method not allowed\n', 405, {Allow: 'GET'});
  const user = params.username;
  if (typeof user !== 'string' || user.length > 39 || !USERNAME.test(user)) {
    return reply('Invalid GitHub username\n', 400);
  }
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 12000);
  try {
    const upstream = await fetch(`https://github.com/${user}.keys`, {
      method: 'GET', redirect: 'manual', signal: controller.signal,
      headers: {'Accept': 'text/plain', 'Cache-Control': 'no-cache'},
      cf: {cacheTtl: 0, cacheEverything: false},
    });
    if (upstream.status !== 200) {
      await upstream.body?.cancel();
      return reply('GitHub public keys unavailable\n', upstream.status === 404 ? 404 : 502);
    }
    if (Number(upstream.headers.get('content-length')) > MAX_BYTES || !upstream.body) {
      await upstream.body?.cancel();
      return reply('Invalid upstream response\n', 502);
    }
    const reader = upstream.body.getReader();
    const decoder = new TextDecoder('utf-8', {fatal: true});
    let bytes = 0, body = '';
    try {
      for (;;) {
        const {done, value} = await reader.read();
        if (done) break;
        bytes += value.byteLength;
        if (bytes > MAX_BYTES) {
          await reader.cancel();
          return reply('Upstream response too large\n', 502);
        }
        body += decoder.decode(value, {stream: true});
      }
      body += decoder.decode();
    } finally { reader.releaseLock(); }
    const lines = body.split(/\r?\n/).filter(line => line.trim() !== '');
    if (!lines.length) return reply('No public keys\n', 404);
    if (lines.some(line => !KEY_LINE.test(line))) return reply('Invalid upstream public keys\n', 502);
    return reply(lines.join('\n') + '\n');
  } catch {
    return reply('GitHub public keys unavailable\n', controller.signal.aborted ? 504 : 502);
  } finally { clearTimeout(timer); }
}
