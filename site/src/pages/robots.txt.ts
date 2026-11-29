import type { APIRoute } from 'astro';

export const GET: APIRoute = ({ site }) => {
  const base = site ?? new URL('https://storylingo.example');
  const sitemap = new URL('/sitemap-index.xml', base).toString();
  const body = `User-agent: *
Allow: /
Disallow: /admin

Sitemap: ${sitemap}
`;
  return new Response(body, {
    headers: { 'Content-Type': 'text/plain; charset=utf-8' },
  });
};