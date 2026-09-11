import { mkdir, copyFile } from 'node:fs/promises';
await mkdir('dist', { recursive: true });
for (const name of ['index.html', 'style.css', 'app.js', 'favicon.svg', 'robots.txt', 'sitemap.xml', '404.html']) {
  await copyFile(`public/${name}`, `dist/${name}`);
}
console.log('Static site built: dist');
