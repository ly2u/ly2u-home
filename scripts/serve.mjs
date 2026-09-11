import http from 'node:http';
import { readFile } from 'node:fs/promises';
const files = new Map([['/', ['index.html', 'text/html']], ['/style.css', ['style.css', 'text/css']], ['/app.js', ['app.js', 'text/javascript']], ['/favicon.svg', ['favicon.svg', 'image/svg+xml']], ['/robots.txt', ['robots.txt', 'text/plain']], ['/sitemap.xml', ['sitemap.xml', 'application/xml']]]);
http.createServer(async (req, res) => {
  const route = new URL(req.url, 'http://localhost').pathname;
  const [file, type] = files.get(route) ?? ['404.html', 'text/html'];
  try { const data = await readFile(new URL(`../public/${file}`, import.meta.url)); res.writeHead(files.has(route) ? 200 : 404, { 'Content-Type': `${type}; charset=utf-8` }); res.end(data); }
  catch { res.writeHead(500); res.end('Unable to read page'); }
}).listen(4310, '127.0.0.1', () => console.log('Local: http://127.0.0.1:4310'));
