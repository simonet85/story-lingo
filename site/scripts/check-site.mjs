import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const dist = fileURLToPath(new URL('../dist/', import.meta.url));
const pages = [];
const routes = new Set();
const anchors = new Map();
const titles = new Map();
const problems = [];

function routeOf(file) {
  const rel = `/${file.slice(dist.length).split(sep).join('/').replace(/^\/+/, '')}`;
  if (rel === '/index.html') return '/';
  if (rel === '/404.html') return '/404';
  return rel.replace(/\/index\.html$/, '');
}

function routeExists(route) {
  if (route === '/' || route === '/404') return true;
  if (routes.has(route)) return true;
  const target = join(dist, route.slice(1));
  try {
    if (statSync(target).isFile() || statSync(target).isDirectory()) return true;
  } catch {}
  try {
    return statSync(`${target}.html`).isFile();
  } catch {
    return false;
  }
}

function walk(dir) {
  for (const name of readdirSync(dir)) {
    const full = join(dir, name);
    if (statSync(full).isDirectory()) walk(full);
    else if (name.endsWith('.html')) pages.push(full);
  }
}

function checkPage(file) {
  const route = routeOf(file);
  routes.add(route);
  const html = readFileSync(file, 'utf8');

  if (!/<html[^>]*lang="fr"/.test(html)) problems.push(`${route}: lang="fr" missing`);

  const title = html.match(/<title>([^<]*)<\/title>/)?.[1] ?? '';
  if (!title || title.length > 60) problems.push(`${route}: title missing or over 60 chars`);
  if (titles.has(title)) problems.push(`${route}: duplicate title with ${titles.get(title)}`);
  titles.set(title, route);

  const description = html.match(/name="description" content="([^"]*)"/)?.[1] ?? '';
  if (!description || description.length > 155) {
    problems.push(`${route}: description missing or over 155 chars`);
  }

  if (!/<link rel="canonical" href="https:\/\/[^"]+"/.test(html)) {
    problems.push(`${route}: canonical URL missing`);
  }
  if (!html.includes('property="og:image"')) problems.push(`${route}: og:image missing`);
  if ((html.match(/<h1[\s>]/g) ?? []).length !== 1) problems.push(`${route}: expected one h1`);

  for (const block of html.matchAll(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/g)) {
    try {
      JSON.parse(block[1]);
    } catch (error) {
      problems.push(`${route}: invalid JSON-LD (${error.message})`);
    }
  }

  for (const match of html.matchAll(/(?:href|src)="([^"]+)"/g)) {
    const url = match[1];
    if (/^(https?:|mailto:)/.test(url)) continue;
    const [path, hash] = url.split('#');
    if (path && !path.startsWith('/')) continue;
    if (path && !routeExists(path)) {
      problems.push(`${route}: broken link ${url}`);
      continue;
    }
    if (hash) {
      const target = (path || route).replace(/\/$/, '') || '/';
      const known = anchors.get(target);
      if (known && !known.has(hash)) problems.push(`${route}: missing anchor #${hash} in ${target}`);
    }
  }
}

walk(dist);
for (const page of pages) {
  const html = readFileSync(page, 'utf8');
  const route = routeOf(page);
  routes.add(route);
  anchors.set(route, new Set([...html.matchAll(/id="([^"]+)"/g)].map((m) => m[1])));
}
for (const page of pages) checkPage(page);

const sitemap = readFileSync(join(dist, 'sitemap-0.xml'), 'utf8');
const locations = [...sitemap.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1]);
for (const location of locations) {
  const path = new URL(location).pathname.replace(/\/$/, '') || '/';
  if (path !== '/' && !routes.has(path)) problems.push(`sitemap: unknown page ${location}`);
}
if (routes.has('/404') && locations.some((url) => url.endsWith('/404'))) {
  problems.push('sitemap: /404 must not be listed');
}

if (problems.length > 0) {
  console.error(`${problems.length} problem(s):`);
  for (const problem of problems) console.error(` - ${problem}`);
  process.exit(1);
}
console.log(`${pages.length} page(s) checked, ${locations.length} sitemap URL(s), no broken link.`);