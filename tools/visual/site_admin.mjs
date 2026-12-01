import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const BASE_URL = (process.env.BASE_URL || 'http://127.0.0.1:8765').replace(/\/$/, '');
const CDP_URL = (process.env.CDP_URL || 'http://127.0.0.1:9222').replace(/\/$/, '');
const ADMIN_EMAIL = process.env.ADMIN_EMAIL;
const ADMIN_PASSWORD = process.env.ADMIN_PASSWORD;
const OUT_DIR = process.env.VISUAL_OUT || '.tmp/visual/site-admin';
const FIXTURE =
  process.env.VISUAL_FIXTURE ||
  path.join(path.dirname(fileURLToPath(import.meta.url)), 'fixtures', 'visual-crud.zip');
const BOOK_ID = 'visual-crud';
const PAGE_SLUG = 'accueil-test';
const MEDIA_FILE = path.resolve('.tmp/visual/cover.png');

if (!ADMIN_EMAIL || !ADMIN_PASSWORD) {
  console.error('ADMIN_EMAIL et ADMIN_PASSWORD sont requis (compte du back-office).');
  process.exit(2);
}
if (!fs.existsSync(FIXTURE)) {
  console.error(`Fixture introuvable : ${FIXTURE}`);
  process.exit(2);
}
fs.mkdirSync(OUT_DIR, { recursive: true });
fs.mkdirSync(path.dirname(MEDIA_FILE), { recursive: true });
fs.writeFileSync(
  MEDIA_FILE,
  Buffer.from(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
    'base64',
  ),
);

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const assert = (condition, message) => {
  if (!condition) throw new Error(message);
};

async function loginHttp() {
  const response = await fetch(`${BASE_URL}/admin/login`, {
    method: 'POST',
    redirect: 'manual',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ email: ADMIN_EMAIL, password: ADMIN_PASSWORD }),
  });
  assert(response.status === 303, `connexion HTTP : ${response.status}`);
  const raw =
    typeof response.headers.getSetCookie === 'function'
      ? response.headers.getSetCookie()[0]
      : response.headers.get('set-cookie');
  assert(raw, 'cookie de session absent');
  return raw.split(';')[0];
}

async function request(cookie, target, init = {}) {
  return fetch(`${BASE_URL}${target}`, {
    ...init,
    redirect: 'manual',
    headers: { ...(init.headers || {}), cookie },
  });
}

async function json(cookie, target) {
  const response = await request(cookie, target);
  assert(response.status === 200, `${target} : ${response.status}`);
  return response.json();
}

async function ensureBook(cookie) {
  const catalogue = await json(cookie, '/v1/catalogue');
  if (catalogue.books.some((book) => book.id === BOOK_ID)) return;
  const page = await request(cookie, '/admin/site');
  assert(page.status === 200, `admin site : ${page.status}`);
  const token = (await page.text()).match(/name="csrf" value="([0-9a-f]{32})"/);
  assert(token, 'jeton CSRF introuvable');
  const form = new FormData();
  form.set('csrf', token[1]);
  form.set('access', 'free');
  form.set('file', new File([fs.readFileSync(FIXTURE)], 'visual-crud.zip', { type: 'application/zip' }));
  const imported = await request(cookie, '/admin/import', { method: 'POST', body: form });
  assert(imported.status === 303, `import : ${imported.status}`);
}

async function connectCdp() {
  const targets = await (await fetch(`${CDP_URL}/json/list`)).json();
  const target =
    targets.find((item) => item.type === 'page' && item.url.includes(BASE_URL)) ||
    targets.find((item) => item.type === 'page');
  assert(target, 'aucune page navigateur disponible');
  const socket = new WebSocket(target.webSocketDebuggerUrl);
  await new Promise((resolve, reject) => {
    socket.onopen = resolve;
    socket.onerror = reject;
  });

  let nextId = 1;
  const pending = new Map();
  const problems = [];
  socket.onmessage = (event) => {
    const message = JSON.parse(event.data);
    if (message.id && pending.has(message.id)) {
      const { resolve, reject } = pending.get(message.id);
      pending.delete(message.id);
      if (message.error) reject(new Error(JSON.stringify(message.error)));
      else resolve(message.result);
      return;
    }
    if (message.method === 'Page.javascriptDialogOpening') {
      socket.send(
        JSON.stringify({
          id: nextId++,
          method: 'Page.handleJavaScriptDialog',
          params: { accept: true },
        }),
      );
    } else if (message.method === 'Runtime.exceptionThrown') {
      problems.push(`EXCEPTION ${JSON.stringify(message.params.exceptionDetails).slice(0, 300)}`);
    } else if (
      message.method === 'Runtime.consoleAPICalled' &&
      message.params.type === 'error'
    ) {
      problems.push(`CONSOLE ${JSON.stringify(message.params.args).slice(0, 300)}`);
    } else if (
      message.method === 'Log.entryAdded' &&
      message.params.entry.level === 'error'
    ) {
      problems.push(`LOG ${message.params.entry.text.slice(0, 300)}`);
    }
  };
  const send = (method, params = {}) =>
    new Promise((resolve, reject) => {
      const id = nextId++;
      pending.set(id, { resolve, reject });
      socket.send(JSON.stringify({ id, method, params }));
    });

  await send('Page.enable');
  await send('Runtime.enable');
  await send('Log.enable');
  await send('Network.enable');
  await send('DOM.enable');

  const evaluate = async (expression) => {
    const result = await send('Runtime.evaluate', {
      expression,
      returnByValue: true,
      awaitPromise: true,
    });
    if (result.exceptionDetails) {
      throw new Error(`JS: ${JSON.stringify(result.exceptionDetails).slice(0, 400)}`);
    }
    return result.result.value;
  };
  const waitFor = async (expression, timeout = 8000) => {
    const started = Date.now();
    while (Date.now() - started < timeout) {
      if (await evaluate(expression)) return true;
      await sleep(120);
    }
    throw new Error(`délai dépassé : ${expression}`);
  };
  const viewport = async (width, height = 900) => {
    await send('Emulation.setDeviceMetricsOverride', {
      width,
      height,
      deviceScaleFactor: 1,
      mobile: width < 600,
    });
  };
  const navigate = async (target) => {
    await send('Page.navigate', { url: `${BASE_URL}${target}` });
    await sleep(500);
    await waitFor("document.readyState === 'complete'");
  };
  const shot = async (name) => {
    const { data } = await send('Page.captureScreenshot', { format: 'png' });
    fs.writeFileSync(path.join(OUT_DIR, name), Buffer.from(data, 'base64'));
    console.log(`capture ${name}`);
  };

  return { send, evaluate, waitFor, viewport, navigate, shot, problems, close: () => socket.close() };
}

async function main() {
  console.log(`base ${BASE_URL} — navigateur ${CDP_URL}`);
  const cookie = await loginHttp();
  await ensureBook(cookie);

  const cdp = await connectCdp();
  const { evaluate, waitFor, viewport, navigate, shot } = cdp;

  const checkOverflow = async (label) => {
    const overflow = await evaluate(
      'document.documentElement.scrollWidth - document.documentElement.clientWidth',
    );
    assert(overflow <= 0, `${label} : débordement horizontal de ${overflow}px`);
  };

  const auditPage = async (label) => {
    const missingNames = await evaluate(`
      [...document.querySelectorAll('input:not([type=hidden]), select, textarea')]
        .filter((field) => field.offsetParent !== null)
        .filter((field) => {
          if (field.getAttribute('aria-label')) return false;
          if (field.closest('label')) return false;
          const id = field.id;
          return !(id && document.querySelector('label[for="' + id + '"]'));
        })
        .map((field) => field.name || field.id || field.tagName)
    `);
    assert(
      missingNames.length === 0,
      `${label} : champs sans libellé ${JSON.stringify(missingNames)}`,
    );
    const hasSkip = await evaluate("document.querySelector('.skip-link') !== null");
    assert(hasSkip, `${label} : lien d'évitement absent`);
  };

  const checkScreen = async (target, name, { mobileShot = false } = {}) => {
    await viewport(1280);
    await navigate(target);
    await checkOverflow(`${name} 1280`);
    await auditPage(`${name} 1280`);
    await shot(`${name}-1280.png`);
    if (mobileShot) {
      await viewport(768);
      await checkOverflow(`${name} 768`);
      await shot(`${name}-768.png`);
      await viewport(360, 800);
      await checkOverflow(`${name} 360`);
      await shot(`${name}-360.png`);
      await viewport(1280);
    }
  };

  await cdp.send('Network.clearBrowserCookies');
  await viewport(1280);
  await navigate('/admin/login');
  await waitFor("document.querySelector('input[name=password]') !== null");
  await shot('00-login-1280.png');
  await evaluate(
    `document.querySelector('input[name=email]').value = ${JSON.stringify(ADMIN_EMAIL)};` +
      `document.querySelector('input[name=password]').value = ${JSON.stringify(ADMIN_PASSWORD)};` +
      'document.querySelector("form").requestSubmit();',
  );
  await waitFor("location.pathname === '/admin/books'");

  await checkScreen('/admin/books', '01-books', { mobileShot: true });
  await checkScreen(`/admin/books/${BOOK_ID}`, '02-book-detail');
  await checkScreen(`/admin/books/${BOOK_ID}/edit`, '03-book-edit', { mobileShot: true });
  await checkScreen('/admin/import', '04-import', { mobileShot: true });
  await checkScreen('/admin/site', '05-site-pages', { mobileShot: true });
  await checkScreen('/admin/site/reglages', '07-settings', { mobileShot: true });
  await checkScreen('/admin/media', '09-media', { mobileShot: true });

  await viewport(1280);
  await navigate('/admin/site/new');
  await waitFor("document.querySelector('[data-page-form]') !== null");
  await evaluate(`
    (() => {
      document.querySelector('#page-slug').value = ${JSON.stringify(PAGE_SLUG)};
      document.querySelector('#page-title').value = 'Accueil de test';
      document.querySelector('#page-meta-description').value = 'Page de validation du back-office.';
      document.querySelector('[data-fields="text"] [name="block_0_heading"]').value = 'Lire autrement';
      document.querySelector('[data-fields="text"] [name="block_0_body"]').value = 'Une page créée depuis le back-office.';
      document.querySelector('[data-add-block="cards"]').click();
      const cards = document.querySelectorAll('[data-block]')[1];
      cards.querySelector('[data-block-kind]').value = 'cards';
      cards.querySelector('[data-block-kind]').dispatchEvent(new Event('change'));
      cards.querySelector('[data-fields="cards"] [name$="_heading"]').value = 'Trois façons de lire';
      cards.querySelector('[data-fields="cards"] [name$="_items"]').value = 'Lire | Dix minutes par jour\\nÉcouter | La version audio\\nRéviser | Les mots nouveaux';
      document.querySelector('[data-page-form]').requestSubmit();
    })()
  `);
  await waitFor(`location.pathname === '/admin/site/${PAGE_SLUG}'`);
  await waitFor("document.querySelector('[data-page-form]') !== null");
  await checkOverflow('editeur 1280');
  await auditPage('editeur 1280');
  await shot('06-page-edit-1280.png');
  await viewport(360, 800);
  await checkOverflow('editeur 360');
  await shot('06-page-edit-360.png');
  await viewport(1280);

  await evaluate(
    `document.querySelector('form[action$="/publish"]').requestSubmit()`,
  );
  await waitFor("location.pathname === '/admin/site'");
  await waitFor("document.body.innerText.includes('publiée')");
  console.log('publication : page publiée depuis l’éditeur');

  let exportPayload = await json(cookie, '/v1/site');
  let page = exportPayload.pages.find((item) => item.slug === PAGE_SLUG);
  assert(page, 'la page publiée est absente de /v1/site');
  assert(page.blocks.length === 2, `blocs exportés : ${page.blocks.length}`);
  assert(page.blocks[0].heading === 'Lire autrement', 'titre du bloc texte altéré');
  assert(page.blocks[1].heading === 'Trois façons de lire', 'titre du bloc cartes altéré');
  assert(page.blocks[1].items.length === 3, 'cartes mal alignées');
  assert(page.blocks[1].items[0].title === 'Lire', 'première carte altérée');
  console.log('export /v1/site : 2 blocs typés correctement alignés');

  await navigate('/admin/site');
  await waitFor("document.body.innerText.includes('Accueil de test')");
  await shot('05b-site-pages-after-publish.png');
  await checkOverflow('liste pages 1280');

  await navigate('/admin/site/reglages');
  await waitFor("document.querySelector('input[name=price_monthly]') !== null");
  await evaluate(`
    (() => {
      document.querySelector('[name=price_monthly]').value = '4200';
      document.querySelector('[name=featured_book_id]').value = ${JSON.stringify(BOOK_ID)};
      document.querySelector('[name=price_monthly]').closest('form').requestSubmit();
    })()
  `);
  await waitFor("location.search.includes('notice=settings')");
  exportPayload = await json(cookie, '/v1/site');
  assert(exportPayload.settings.priceMonthly === 4200, 'tarif non exporté');
  assert(
    exportPayload.settings.featuredBookId === BOOK_ID,
    'livre mis en avant non exporté',
  );
  console.log('réglages : tarif et livre mis en avant exportés');

  await navigate('/admin/media');
  await waitFor("document.querySelector('input[type=file]') !== null");
  const { root } = await cdp.send('DOM.getDocument');
  const fileInput = await cdp.send('DOM.querySelector', {
    nodeId: root.nodeId,
    selector: 'input[type=file]',
  });
  assert(fileInput.nodeId, 'champ fichier introuvable');
  await cdp.send('DOM.setFileInputFiles', {
    nodeId: fileInput.nodeId,
    files: [MEDIA_FILE],
  });
  await evaluate(`
    (() => {
      document.querySelector('[name=alt]').value = 'Couverture de test';
      document.querySelector('input[type=file]').closest('form').requestSubmit();
    })()
  `);
  await waitFor("location.search.includes('notice=media')");
  await waitFor("document.querySelector('.media-card img') !== null");
  await waitFor(
    "[...document.querySelectorAll('.media-card img')].every((img) => img.complete && img.naturalWidth > 0)",
    10000,
  );
  const mediaLoaded = await evaluate(
    "[...document.querySelectorAll('.media-card img')].every((img) => img.complete && img.naturalWidth > 0)",
  );
  assert(mediaLoaded, 'vignette du média non chargée');
  await shot('10-media-after-upload-1280.png');
  await viewport(360, 800);
  await checkOverflow('médias 360');
  await shot('10-media-after-upload-360.png');
  await viewport(1280);

  const mediaSrc = await evaluate(
    "document.querySelector('.media-card img').getAttribute('src')",
  );
  const mediaPublic = await request(cookie, mediaSrc);
  assert(mediaPublic.status === 200, `média public : ${mediaPublic.status}`);
  const assetHref = await evaluate(
    "[...document.querySelectorAll('.media-card form')].find((form) => form.action.includes('/archive')).action",
  );
  await navigate('/admin/media');
  await evaluate(`
    [...document.querySelectorAll('.media-card form')]
      .find((form) => form.action.includes('/archive'))
      .requestSubmit()
  `);
  await waitFor("location.search.includes('notice=media-archived')");
  const archived = await request(cookie, mediaSrc);
  assert(archived.status === 404, `média archivé encore servi : ${archived.status}`);
  console.log(`média : upload, vignette, URL publique, archivage (${assetHref.split('/').pop()})`);

  const createFromForm = async (slug, script) => {
    await viewport(1280);
    await navigate('/admin/site/new');
    await waitFor("document.querySelector('[data-page-form]') !== null");
    await evaluate(`(() => {${script}
      document.querySelector('[data-page-form]').requestSubmit();
    })()`);
    await waitFor(`location.pathname === '/admin/site/${slug}'`);
  };

  await createFromForm('home', `
    document.querySelector('#page-slug').value = 'home';
    document.querySelector('#page-title').value = 'Accueil édité';
    document.querySelector('#page-meta-description').value = 'Méta accueil éditée.';
    const kind = document.querySelector('[data-block-kind]');
    kind.value = 'hero';
    kind.dispatchEvent(new Event('change'));
    const fields = document.querySelector('[data-fields="hero"]');
    fields.querySelector('[name$="_heading"]').value = 'Lis';
    fields.querySelector('[name$="_emphasis"]').value = 'autrement';
    fields.querySelector('[name$="_heading_tail"]').value = 'chaque jour';
    fields.querySelector('[name$="_lead"]').value = 'Une méthode simple et régulière.';
    fields.querySelector('[name$="_cta_label"]').value = 'Commencer';
    fields.querySelector('[name$="_cta_href"]').value = '/livres';
    fields.querySelector('[name$="_secondary_label"]').value = 'Voir les tarifs';
    fields.querySelector('[name$="_secondary_href"]').value = '/tarifs';
    fields.querySelector('[name$="_note"]').value = 'Sans engagement.';
  `);

  await createFromForm('tarifs', `
    document.querySelector('#page-slug').value = 'tarifs';
    document.querySelector('#page-title').value = 'Tarifs édités';
    document.querySelector('#page-meta-description').value = 'Méta tarifs éditée.';
    const heroKind = document.querySelector('[data-block-kind]');
    heroKind.value = 'hero';
    heroKind.dispatchEvent(new Event('change'));
    const heroFields = document.querySelector('[data-fields="hero"]');
    heroFields.querySelector('[name$="_heading"]').value = 'Des tarifs simples';
    heroFields.querySelector('[name$="_cta_label"]').value = 'Choisir mon offre';
    heroFields.querySelector('[name$="_cta_href"]').value = '/livres';
    document.querySelector('[data-add-block="faq"]').click();
    const faq = document.querySelectorAll('[data-block]')[1];
    faq.querySelector('[data-block-kind]').value = 'faq';
    faq.querySelector('[data-block-kind]').dispatchEvent(new Event('change'));
    faq.querySelector('[data-fields="faq"] [name$="_heading"]').value = 'Questions fréquentes';
    faq.querySelector('[data-fields="faq"] [name$="_items"]').value = 'Question 1 ? | Réponse 1.\\nQuestion 2 ? | Réponse 2.';
  `);

  await evaluate(
    `document.querySelector('form[action$="/publish"]').requestSubmit()`,
  );
  await waitFor("location.pathname === '/admin/site'");
  await navigate('/admin/site/home');
  await evaluate(
    `document.querySelector('form[action$="/publish"]').requestSubmit()`,
  );
  await waitFor("location.pathname === '/admin/site'");
  await waitFor("document.body.innerText.includes('3 pages affichées')", 8000);
  await shot('05c-site-pages-three.png');

  exportPayload = await json(cookie, '/v1/site');
  const homePage = exportPayload.pages.find((item) => item.slug === 'home');
  const tarifsPage = exportPayload.pages.find((item) => item.slug === 'tarifs');
  assert(homePage?.blocks[0].type === 'hero', 'hero de home absent');
  assert(homePage.blocks[0].heading === 'Lis', 'titre hero altéré');
  assert(tarifsPage?.blocks[1].type === 'faq', 'FAQ tarifs absente');
  assert(tarifsPage.blocks[1].items.length === 2, 'FAQ tarifs incomplète');
  console.log('export /v1/site : hero, FAQ et méta des pages home/tarifs publiés');

  await cdp.send('Emulation.setEmulatedMedia', {
    features: [{ name: 'prefers-reduced-motion', value: 'reduce' }],
  });
  await navigate('/admin/site');
  const motion = await evaluate(`
    [...document.querySelectorAll('body *')]
      .map((el) => getComputedStyle(el))
      .some((style) => parseFloat(style.animationDuration) > 0.01 || parseFloat(style.transitionDuration) > 0.01)
  `);
  assert(!motion, 'animations actives malgré prefers-reduced-motion');

  const css = await (await request(cookie, '/admin/static/admin.css')).text();
  assert(css.includes('prefers-reduced-motion'), 'aucune règle prefers-reduced-motion');

  assert(cdp.problems.length === 0, `erreurs navigateur : ${cdp.problems.join(' | ')}`);
  console.log(`OK — captures dans ${OUT_DIR}`);
  console.log(`page ${PAGE_SLUG} publiée, export ETag ${(await request(cookie, '/v1/site')).headers.get('etag')}`);
  cdp.close();
}

main().catch((error) => {
  console.error(`ÉCHEC : ${error.message}`);
  process.exit(1);
});