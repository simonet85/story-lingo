import siteJson from '../../content/site.json';
import { fetchSiteExport, mergeSiteContent } from './site-api';
import type { ExportPage } from './site-api';

export type BookLevel = 'a2' | 'b1' | 'b2';
export type StoreStatus = 'soon' | 'live';

export interface Book {
  id: string;
  title: string;
  titleFr: string;
  author: string;
  level: BookLevel;
  genres: string[];
  minutes: number;
  isFree: boolean;
  description: string;
}

export interface LegalSection {
  title: string;
  body: string;
}

export interface LegalPage {
  title: string;
  description: string;
  intro: string;
  sections: LegalSection[];
}

export interface SiteContent {
  version: number;
  site: {
    name: string;
    lang: string;
    tagline: string;
    description: string;
    appWebUrl: string | null;
    stores: { android: StoreStatus; ios: StoreStatus };
    storeNotice: string;
    contactEmail: string | null;
  };
  hero: {
    eyebrow: string;
    titleLead: string;
    titleEmphasis: string;
    titleTail: string;
    body: string;
    primaryCta: { label: string; href: string };
    secondaryCta: { label: string; href: string };
    note: string;
  };
  sections: {
    gestures: { eyebrow: string; title: string; lede: string };
    catalogue: { eyebrow: string; title: string; lede: string; footer: string };
    docsTeaser: {
      eyebrow: string;
      title: string;
      body: string;
      links: { kicker: string; label: string; href: string }[];
    };
    closing: {
      eyebrow: string;
      title: string;
      body: string;
      primaryLabel: string;
      secondaryCta: { label: string; href: string };
    };
  };
  gestures: { id: string; title: string; body: string }[];
  method: {
    title: string;
    body: string;
    weeks: { label: string; title: string; body: string }[];
    facts: { label: string; value: string }[];
  };
  methodDetails: { title: string; body: string }[];
  books: Book[];
  featuredBookId: string;
  publishedPages: ExportPage[];
  pricing: {
    free: {
      label: string;
      price: string;
      period: string;
      summary: string;
      features: string[];
      cta: { label: string; href: string };
    };
    premium: {
      label: string;
      monthly: number;
      yearly: number;
      currency: string;
      period: string;
      summary: string;
      features: string[];
      cta: { label: string; href: string };
      note: string;
    };
  };
  faq: { question: string; answer: string }[];
  pages: {
    home: {
      title: string;
    };
    methode: {
      title: string;
      description: string;
      eyebrow: string;
      heading: string;
      intro: string;
    };
    livres: {
      title: string;
      description: string;
      eyebrow: string;
      heading: string;
      intro: string;
      levelLegend: { level: BookLevel; label: string; body: string }[];
    };
    tarifs: {
      title: string;
      description: string;
      eyebrow: string;
      heading: string;
      intro: string;
      faqTitle: string;
      note: string;
    };
    docs: {
      title: string;
      description: string;
      eyebrow: string;
      heading: string;
      intro: string;
      sections: {
        id: 'guide' | 'tech';
        eyebrow: string;
        label: string;
        intro: string;
      }[];
    };
  };
  legal: {
    updated: string;
    confidentialite: LegalPage;
    cgu: LegalPage;
  };
}

const baseContent: SiteContent = {
  ...(siteJson as SiteContent),
  publishedPages: [],
};
const apiUrl = (
  (
    globalThis as {
      process?: { env?: Record<string, string | undefined> };
    }
  ).process?.env?.SITE_API_URL ?? ''
).trim();

const content = apiUrl
  ? mergeSiteContent(baseContent, await fetchSiteExport(apiUrl), apiUrl)
  : baseContent;

export function loadSiteContent(): SiteContent {
  return content;
}

export function formatPrice(amount: number, currency: string): string {
  return `${amount.toLocaleString('fr-FR').replace(/\u202f/g, ' ')} ${currency}`;
}

export function levelLabel(level: BookLevel): string {
  return level.toUpperCase();
}

const genreLabels: Record<string, string> = {
  mystery: 'Mystère',
  gothic: 'Gothique',
  adventure: 'Aventure',
  fantasy: 'Fantastique',
};

export function genreLabel(genre: string): string {
  return genreLabels[genre] ?? genre;
}

export function featuredBook(content: SiteContent): Book {
  const book = content.books.find((item) => item.id === content.featuredBookId);
  const fallback = book ?? content.books[0];
  if (!fallback) {
    throw new Error('site.json doit déclarer au moins un livre.');
  }
  return fallback;
}