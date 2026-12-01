import type { Book, BookLevel, SiteContent, StoreStatus } from './site-content';

export interface ExportBlock {
  type: string;
  [key: string]: unknown;
}

export interface ExportPage {
  slug: string;
  title: string;
  metaDescription: string;
  version: number;
  updatedAt: string;
  blocks: ExportBlock[];
}

export interface ExportSettings {
  siteName: string;
  tagline: string;
  appWebUrl: string | null;
  storeAndroid: StoreStatus;
  storeIOS: StoreStatus;
  storeNotice: string;
  contactEmail: string | null;
  featuredBookId: string | null;
  ogMedia: string | null;
  priceMonthly: number;
  priceYearly: number;
  priceCurrency: string;
  priceNote: string;
}

export interface ExportFeaturedBook {
  id: string;
  title: string;
  titleFr: string;
  author: string;
  level: string;
  descriptionFr: string;
  totalMinutes: number;
  isFree: boolean;
  genres: string[];
}

export interface SiteExport {
  version: number;
  pages: ExportPage[];
  featuredBook?: ExportFeaturedBook | null;
  settings: ExportSettings;
}

const text = (value: unknown): string =>
  typeof value === 'string' ? value.trim() : '';

const amount = (value: unknown, fallback: number): number =>
  typeof value === 'number' && Number.isFinite(value) ? value : fallback;

const storeStatus = (value: unknown, fallback: StoreStatus): StoreStatus =>
  value === 'soon' || value === 'live' ? value : fallback;

const bookLevel = (value: unknown): BookLevel | null =>
  value === 'a2' || value === 'b1' || value === 'b2' ? value : null;

function featuredBookFromExport(value: unknown): Book | null {
  if (!value || typeof value !== 'object') return null;
  const raw = value as Record<string, unknown>;
  const id = text(raw.id);
  const title = text(raw.title);
  const level = bookLevel(raw.level);
  if (!id || !title || !level) return null;
  return {
    id,
    title,
    titleFr: text(raw.titleFr) || title,
    author: text(raw.author),
    level,
    genres: Array.isArray(raw.genres)
      ? raw.genres.filter((genre): genre is string => typeof genre === 'string')
      : [],
    minutes: amount(raw.totalMinutes, 0),
    isFree: raw.isFree === true,
    description: text(raw.descriptionFr),
  };
}

function upsertBook(books: Book[], featured: Book | null): Book[] {
  if (!featured) return books;
  const index = books.findIndex((book) => book.id === featured.id);
  if (index === -1) return [...books, featured];
  return books.map((book, position) => (position === index ? featured : book));
}

const NON_DYNAMIC_SLUGS = new Set([
  'home',
  'accueil',
  'methode',
  'livres',
  'tarifs',
  'docs',
  'legal',
  'admin',
  'api',
  'assets',
  'cgu',
  'confidentialite',
  'health',
  'media',
  'robots',
  'sitemap',
  'static',
  'v1',
  'site',
  '404',
  'og',
]);

export function isDynamicSitePage(slug: string): boolean {
  return /^[a-z0-9][a-z0-9-]*$/.test(slug) && !NON_DYNAMIC_SLUGS.has(slug);
}

function absolutizeMedia(
  pages: ExportPage[],
  mediaBaseUrl: string,
): ExportPage[] {
  const base = mediaBaseUrl.trim().replace(/\/+$/, '');
  if (!base) return pages;
  return pages.map((page) => ({
    ...page,
    blocks: page.blocks.map((block) => {
      const src = text(block.src);
      return block.type === 'image' && src.startsWith('/media/')
        ? { ...block, src: `${base}${src}` }
        : block;
    }),
  }));
}

function readCta(
  label: unknown,
  href: unknown,
): { label: string; href: string } | null {
  const cleanLabel = text(label);
  const cleanHref = text(href);
  if (!cleanLabel || !cleanHref) return null;
  return { label: cleanLabel, href: cleanHref };
}

function pageBlock(page: ExportPage | undefined, type: string) {
  return page?.blocks.find((block) => block.type === type);
}

function heroBlock(page: ExportPage | undefined) {
  const block = pageBlock(page, 'hero');
  if (!block) return null;
  return {
    eyebrow: text(block.eyebrow),
    heading: text(block.heading),
    emphasis: text(block.emphasis),
    headingTail: text(block.headingTail),
    lead: text(block.lead),
    cta: readCta(block.ctaLabel, block.ctaHref),
    secondary: readCta(block.secondaryLabel, block.secondaryHref),
    note: text(block.note),
  };
}

function exportFaq(pages: ExportPage[]): { question: string; answer: string }[] {
  const preferred = ['tarifs', 'faq', 'methode'];
  const ordered = [...pages].sort((left, right) => {
    const rank = (slug: string) => {
      const index = preferred.indexOf(slug);
      return index === -1 ? preferred.length : index;
    };
    return rank(left.slug) - rank(right.slug);
  });
  const items: { question: string; answer: string }[] = [];
  for (const page of ordered) {
    for (const block of page.blocks) {
      if (block.type !== 'faq' || !Array.isArray(block.items)) continue;
      for (const item of block.items) {
        if (!item || typeof item !== 'object') continue;
        const question = text((item as Record<string, unknown>).question);
        const answer = text((item as Record<string, unknown>).answer);
        if (question && answer) items.push({ question, answer });
      }
    }
  }
  return items;
}

export function mergeSiteContent(
  base: SiteContent,
  exported: SiteExport,
  mediaBaseUrl = '',
): SiteContent {
  const pages = new Map(exported.pages.map((page) => [page.slug, page]));
  const publishedPages = absolutizeMedia(exported.pages, mediaBaseUrl);
  const settings = exported.settings;
  const hero = heroBlock(pages.get('home') ?? pages.get('accueil'));
  const homePage = pages.get('home') ?? pages.get('accueil');
  const tarifsHero = heroBlock(pages.get('tarifs'));
  const faq = exportFaq(exported.pages);
  const featuredId = text(settings.featuredBookId);
  const books = upsertBook(
    base.books,
    featuredBookFromExport(exported.featuredBook),
  );
  const featuredBookId = books.some((book) => book.id === featuredId)
    ? featuredId
    : base.featuredBookId;

  const meta = (
    slug: string,
    fallback: { title: string; description: string },
  ) => {
    const page = pages.get(slug);
    return {
      title: text(page?.title) || fallback.title,
      description: text(page?.metaDescription) || fallback.description,
    };
  };

  return {
    ...base,
    site: {
      ...base.site,
      name: text(settings.siteName) || base.site.name,
      tagline: text(settings.tagline) || base.site.tagline,
      appWebUrl: text(settings.appWebUrl) || base.site.appWebUrl,
      stores: {
        android: storeStatus(settings.storeAndroid, base.site.stores.android),
        ios: storeStatus(settings.storeIOS, base.site.stores.ios),
      },
      storeNotice: text(settings.storeNotice) || base.site.storeNotice,
      contactEmail: text(settings.contactEmail) || base.site.contactEmail,
    },
    hero: hero
      ? {
          ...base.hero,
          eyebrow: hero.eyebrow || base.hero.eyebrow,
          titleLead: hero.heading || base.hero.titleLead,
          titleEmphasis: hero.emphasis || base.hero.titleEmphasis,
          titleTail: hero.headingTail
            ? /^[.,;:!?…–—-]/.test(hero.headingTail)
              ? hero.headingTail
              : ` ${hero.headingTail}`
            : base.hero.titleTail,
          body: hero.lead || base.hero.body,
          primaryCta: hero.cta ?? base.hero.primaryCta,
          secondaryCta: hero.secondary ?? base.hero.secondaryCta,
          note: hero.note || base.hero.note,
        }
      : base.hero,
    pricing: {
      ...base.pricing,
      premium: {
        ...base.pricing.premium,
        monthly: amount(settings.priceMonthly, base.pricing.premium.monthly),
        yearly: amount(settings.priceYearly, base.pricing.premium.yearly),
        currency:
          text(settings.priceCurrency) || base.pricing.premium.currency,
        note: text(settings.priceNote) || base.pricing.premium.note,
        cta: tarifsHero?.cta ?? base.pricing.premium.cta,
      },
    },
    books,
    featuredBookId,
    publishedPages,
    faq: faq.length > 0 ? faq : base.faq,
    pages: {
      ...base.pages,
      home: {
        ...base.pages.home,
        title: text(homePage?.title) || base.pages.home.title,
      },
      methode: {
        ...base.pages.methode,
        ...meta('methode', {
          title: base.pages.methode.title,
          description: base.pages.methode.description,
        }),
      },
      livres: {
        ...base.pages.livres,
        ...meta('livres', {
          title: base.pages.livres.title,
          description: base.pages.livres.description,
        }),
      },
      tarifs: {
        ...base.pages.tarifs,
        ...meta('tarifs', {
          title: base.pages.tarifs.title,
          description: base.pages.tarifs.description,
        }),
      },
    },
  };
}

export async function fetchSiteExport(
  baseUrl: string,
  fetchImpl: typeof fetch = fetch,
): Promise<SiteExport> {
  const env = (
    globalThis as { process?: { env?: Record<string, string | undefined> } }
  ).process?.env;
  const cacheBust = Boolean(env?.SITE_API_CACHE_BUST?.trim());
  const base = baseUrl.replace(/\/+$/, '');
  const url = cacheBust ? `${base}/v1/site?t=${Date.now()}` : `${base}/v1/site`;
  const response = await fetchImpl(url, {
    headers: {
      accept: 'application/json',
      ...(cacheBust ? { 'cache-control': 'no-cache' } : {}),
    },
  });
  if (!response.ok) {
    throw new Error(`GET ${url} a échoué (${response.status}).`);
  }
  const payload = (await response.json()) as Partial<SiteExport>;
  if (
    !payload ||
    typeof payload !== 'object' ||
    !Array.isArray(payload.pages) ||
    !payload.settings ||
    typeof payload.settings !== 'object'
  ) {
    throw new Error(`Réponse /v1/site invalide (${url}).`);
  }
  return payload as SiteExport;
}