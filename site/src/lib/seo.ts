import type { Book, SiteContent } from './site-content';

export function organizationJsonLd(siteUrl: URL, content: SiteContent) {
  return {
    '@type': 'Organization',
    name: content.site.name,
    url: new URL('/', siteUrl).toString(),
    logo: new URL('/favicon.svg', siteUrl).toString(),
    description: content.site.description,
  };
}

export function webSiteJsonLd(siteUrl: URL, content: SiteContent) {
  return {
    '@type': 'WebSite',
    name: content.site.name,
    url: new URL('/', siteUrl).toString(),
    inLanguage: content.site.lang,
  };
}

export function softwareApplicationJsonLd(siteUrl: URL, content: SiteContent) {
  return {
    '@type': 'SoftwareApplication',
    name: content.site.name,
    applicationCategory: 'EducationalApplication',
    operatingSystem: 'Android, iOS',
    url: new URL('/', siteUrl).toString(),
    description: content.site.description,
    inLanguage: content.site.lang,
    offers: {
      '@type': 'Offer',
      price: 0,
      priceCurrency: 'XOF',
      description:
        'Trois livres gratuits ; offre Premium mensuelle ou annuelle dans l’application.',
    },
  };
}

export function bookJsonLd(book: Book) {
  return {
    '@type': 'Book',
    name: book.title,
    alternateName: book.titleFr,
    author: { '@type': 'Person', name: book.author },
    inLanguage: 'en',
    bookFormat: 'https://schema.org/EBook',
    isAccessibleForFree: book.isFree,
    description: book.description,
  };
}

export function bookListJsonLd(siteUrl: URL, books: Book[]) {
  return {
    '@type': 'ItemList',
    name: 'Catalogue Storylingo',
    numberOfItems: books.length,
    url: new URL('/livres', siteUrl).toString(),
    itemListElement: books.map((book, index) => ({
      '@type': 'ListItem',
      position: index + 1,
      item: bookJsonLd(book),
    })),
  };
}

export function faqJsonLd(faq: { question: string; answer: string }[]) {
  return {
    '@type': 'FAQPage',
    mainEntity: faq.map((entry) => ({
      '@type': 'Question',
      name: entry.question,
      acceptedAnswer: {
        '@type': 'Answer',
        text: entry.answer,
      },
    })),
  };
}

export function breadcrumbJsonLd(siteUrl: URL, crumbs: { name: string; href: string }[]) {
  return {
    '@type': 'BreadcrumbList',
    itemListElement: crumbs.map((crumb, index) => ({
      '@type': 'ListItem',
      position: index + 1,
      name: crumb.name,
      item: new URL(crumb.href, siteUrl).toString(),
    })),
  };
}