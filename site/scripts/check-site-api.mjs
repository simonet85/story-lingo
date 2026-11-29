import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

import { fetchSiteExport, mergeSiteContent } from '../src/lib/site-api.ts';

const siteJson = JSON.parse(
  readFileSync(new URL('../content/site.json', import.meta.url), 'utf8'),
);

const featured = siteJson.books[1].id;

const exported = {
  version: 1,
  settings: {
    siteName: 'Storylingo Édité',
    tagline: 'Accroche éditée.',
    appWebUrl: 'https://app.example.test',
    storeAndroid: 'live',
    storeIOS: 'soon',
    storeNotice: 'Android disponible, iOS bientôt.',
    contactEmail: 'contact@example.test',
    featuredBookId: featured,
    ogMedia: null,
    priceMonthly: 4200,
    priceYearly: 42000,
    priceCurrency: 'XOF',
    priceNote: 'Paiement mobile money.',
  },
  pages: [
    {
      slug: 'home',
      title: 'Accueil édité',
      metaDescription: 'Méta accueil éditée.',
      version: 3,
      updatedAt: '2026-11-29T12:00:00Z',
      blocks: [
        {
          type: 'hero',
          eyebrow: 'Nouveau',
          heading: 'Lis',
          emphasis: 'autrement',
          headingTail: 'chaque jour',
          lead: 'Chapeau édité.',
          ctaLabel: 'Commencer',
          ctaHref: '/livres',
          secondaryLabel: 'Voir les tarifs',
          secondaryHref: '/tarifs',
          note: 'Note éditée.',
        },
        { type: 'text', heading: 'Ignoré par la vitrine', body: 'Texte.' },
      ],
    },
    {
      slug: 'tarifs',
      title: 'Tarifs édités',
      metaDescription: 'Méta tarifs éditée.',
      version: 1,
      updatedAt: '2026-11-29T12:00:00Z',
      blocks: [
        {
          type: 'hero',
          heading: 'Des tarifs simples',
          ctaLabel: 'Choisir mon offre',
          ctaHref: 'https://pay.example.test',
        },
        {
          type: 'faq',
          heading: 'Questions',
          items: [
            { question: 'Question 1 ?', answer: 'Réponse 1.' },
            { question: 'Question 2 ?', answer: 'Réponse 2.' },
          ],
        },
      ],
    },
  ],
};

const merged = mergeSiteContent(siteJson, exported);

assert.equal(merged.site.name, 'Storylingo Édité');
assert.equal(merged.site.tagline, 'Accroche éditée.');
assert.equal(merged.site.appWebUrl, 'https://app.example.test');
assert.deepEqual(merged.site.stores, { android: 'live', ios: 'soon' });
assert.equal(merged.site.contactEmail, 'contact@example.test');

assert.equal(merged.hero.eyebrow, 'Nouveau');
assert.equal(merged.hero.titleLead, 'Lis');
assert.equal(merged.hero.titleEmphasis, 'autrement');
assert.equal(merged.hero.titleTail, ' chaque jour');
assert.equal(merged.hero.body, 'Chapeau édité.');
assert.deepEqual(merged.hero.primaryCta, {
  label: 'Commencer',
  href: '/livres',
});
assert.deepEqual(merged.hero.secondaryCta, {
  label: 'Voir les tarifs',
  href: '/tarifs',
});

assert.equal(merged.pricing.premium.monthly, 4200);
assert.equal(merged.pricing.premium.yearly, 42000);
assert.equal(merged.pricing.premium.currency, 'XOF');
assert.equal(merged.pricing.premium.note, 'Paiement mobile money.');
assert.deepEqual(merged.pricing.premium.cta, {
  label: 'Choisir mon offre',
  href: 'https://pay.example.test',
});
assert.equal(merged.featuredBookId, featured);

assert.deepEqual(merged.faq, [
  { question: 'Question 1 ?', answer: 'Réponse 1.' },
  { question: 'Question 2 ?', answer: 'Réponse 2.' },
]);

assert.equal(merged.pages.home.title, 'Accueil édité');
assert.equal(merged.pages.tarifs.title, 'Tarifs édités');
assert.equal(merged.pages.tarifs.description, 'Méta tarifs éditée.');
assert.equal(merged.pages.livres.title, siteJson.pages.livres.title);

assert.equal(siteJson.site.name, 'Storylingo');
assert.notEqual(merged.hero, siteJson.hero);

const empty = mergeSiteContent(siteJson, {
  version: 1,
  settings: {
    siteName: '',
    tagline: '',
    appWebUrl: null,
    storeAndroid: 'soon',
    storeIOS: 'soon',
    storeNotice: '',
    contactEmail: null,
    featuredBookId: 'inconnu',
    ogMedia: null,
    priceMonthly: siteJson.pricing.premium.monthly,
    priceYearly: siteJson.pricing.premium.yearly,
    priceCurrency: siteJson.pricing.premium.currency,
    priceNote: '',
  },
  pages: [],
});
assert.equal(empty.site.name, siteJson.site.name);
assert.equal(empty.featuredBookId, siteJson.featuredBookId);
assert.deepEqual(empty.faq, siteJson.faq);
assert.deepEqual(empty.hero, siteJson.hero);

const okResponse = new Response(JSON.stringify(exported), {
  status: 200,
  headers: { 'content-type': 'application/json' },
});
let calledUrl = '';
const payload = await fetchSiteExport('http://127.0.0.1:8765/', async (url) => {
  calledUrl = String(url);
  return okResponse;
});
assert.equal(calledUrl, 'http://127.0.0.1:8765/v1/site');
assert.equal(payload.settings.siteName, 'Storylingo Édité');

await assert.rejects(
  fetchSiteExport('http://127.0.0.1:8765', async () => new Response('nope', { status: 500 })),
  /a échoué \(500\)/,
);
await assert.rejects(
  fetchSiteExport('http://127.0.0.1:8765', async () =>
    new Response(JSON.stringify({ version: 1 }), { status: 200 }),
  ),
  /invalide/,
);

console.log('OK — adaptateur vitrine /v1/site');