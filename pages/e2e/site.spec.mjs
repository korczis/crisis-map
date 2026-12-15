// The published site as a reader's browser sees it, in four projects (390 and 1280 px, light and
// dark). The pages come from the build's own sitemap.xml, never a typed list. Every page answers
// 200 with one <h1>, raises no console error, loads nothing from another origin (no CDN), does
// not scroll sideways and has no axe-core WCAG 2.2 AA violation; the navbar, the theme toggle,
// the capabilities filter, the API explorer and the 404 page work; and the browser code the site
// ships (assets/app.js, theme.mjs, swagger.js) runs in every line.
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { expect, test as base } from '@playwright/test';
import { BASE, serve } from './serve.mjs';

const require = createRequire(import.meta.url);
const HERE = path.dirname(fileURLToPath(import.meta.url));
// SITE_DIR, relative to the working directory, else site/ at the repository root.
const SITE = process.env.SITE_DIR ? path.resolve(process.env.SITE_DIR)
  : path.resolve(HERE, '../../site');
const PRODUCTION = 'https://korczis.github.io/crisis-map/';
const AXE = require.resolve('axe-core/axe.min.js');
const TAGS = ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa'];

const test = base.extend({
  // One server per worker, on a free port, with GitHub Pages' semantics.
  origin: [async ({}, use) => {
    const server = await serve(SITE, 0);
    await use(`http://127.0.0.1:${server.address().port}`);
    await new Promise((ok) => server.close(ok));
  }, { scope: 'worker' }],
  root: async ({ origin }, use) => use(`${origin}${BASE}`),
  // Every console error, page error, failed or refused request and request to another origin.
  problems: async ({ page, origin }, use) => {
    const found = [];
    page.on('console', (m) => {
      if (m.type() === 'error') found.push(`console: ${m.text()}`);
    });
    page.on('pageerror', (e) => found.push(`page error: ${e.message}`));
    page.on('requestfailed', (r) => found.push(`failed: ${r.url()} ${r.failure()?.errorText}`));
    page.on('response', (r) => {
      if (r.status() >= 400) found.push(`${r.status()}: ${r.url()}`);
    });
    page.on('request', (r) => {
      if (!r.url().startsWith(origin) && !r.url().startsWith('data:')) {
        found.push(`another origin: ${r.url()}`);
      }
    });
    await use(found);
  },
});

const dark = (testInfo) => testInfo.project.use.colorScheme === 'dark';
const mobile = (testInfo) => testInfo.project.use.viewport.width < 768;

/** The pages the build's sitemap lists, as paths under the base. */
async function pagesOf(request, root) {
  const xml = await (await request.get(`${root}sitemap.xml`)).text();
  return [...xml.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1].slice(PRODUCTION.length));
}

/** axe-core's WCAG 2.2 AA violations of the page as it is now: `rule: targets`. */
async function axe(page) {
  if (!(await page.evaluate(() => 'axe' in window))) await page.addScriptTag({ path: AXE });
  const result = await page.evaluate((tags) => window.axe.run(document,
    { runOnly: { type: 'tag', values: tags } }), TAGS);
  return result.violations
    .map((v) => `${v.id}: ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`);
}

test('every page in the sitemap is clean: 200, one h1, no error, no CDN, no sideways scroll, AA',
  async ({ page, request, root, problems }, testInfo) => {
    test.setTimeout(180_000);
    const pages = await pagesOf(request, root);
    expect(pages.length).toBeGreaterThan(20);
    for (const p of pages) {
      const res = await page.goto(root + p, { waitUntil: 'networkidle' });
      expect(res.status(), p).toBe(200);
      await expect(page.locator('h1'), p).toHaveCount(1);
      expect(await page.evaluate(() => document.documentElement.classList.contains('dark')), p)
        .toBe(dark(testInfo));
      const overflow = await page.evaluate(() =>
        document.documentElement.scrollWidth - document.documentElement.clientWidth);
      expect(overflow, `${p} scrolls sideways`).toBeLessThanOrEqual(0);
      expect(await axe(page), p).toEqual([]);
    }
    expect(problems).toEqual([]);
  });

test('the navbar collapses behind a 44 px button under md and shows its links from md',
  async ({ page, root, problems }, testInfo) => {
    await page.goto(`${root}capabilities.html`);
    const button = page.locator('[data-collapse-toggle="site-menu"]');
    const menu = page.locator('#site-menu');
    if (mobile(testInfo)) {
      await expect(menu).toBeHidden();
      const box = await button.boundingBox();
      expect(box.width).toBeGreaterThanOrEqual(44);
      expect(box.height).toBeGreaterThanOrEqual(44);
      await button.click();
      await expect(menu).toBeVisible();
      await expect(button).toHaveAttribute('aria-expanded', 'true');
      await menu.getByRole('link', { name: 'Catalog' }).click();
      await expect(page).toHaveURL(/catalog\.html$/);
      await expect(page.locator('#site-menu a[aria-current="page"]')).toHaveText('Catalog');
      await page.locator('[data-collapse-toggle="site-menu"]').click();
      await expect(page.locator('#site-menu')).toBeVisible();
      await page.locator('[data-collapse-toggle="site-menu"]').click();
      await expect(page.locator('#site-menu')).toBeHidden();
    } else {
      await expect(button).toBeHidden();
      await expect(menu.getByRole('link')).toHaveCount(4);
      await expect(menu.locator('a[aria-current="page"]')).toHaveText('Capabilities');
    }
    expect(problems).toEqual([]);
  });

test('the theme toggle flips the scheme, remembers it and keeps it across a reload',
  async ({ page, root, problems }, testInfo) => {
    await page.goto(root);
    const html = page.locator('html');
    const toggle = page.locator('#theme-toggle');
    const start = dark(testInfo);
    await expect(toggle).toHaveAttribute('aria-pressed', String(start));
    await toggle.click();
    await expect(toggle).toHaveAttribute('aria-pressed', String(!start));
    expect(await html.evaluate((h) => h.classList.contains('dark'))).toBe(!start);
    expect(await page.evaluate(() => localStorage.getItem('color-theme')))
      .toBe(start ? 'light' : 'dark');
    await page.reload();
    expect(await html.evaluate((h) => h.classList.contains('dark'))).toBe(!start);
    expect(await axe(page)).toEqual([]);
    await page.locator('#theme-toggle').click();
    expect(await html.evaluate((h) => h.classList.contains('dark'))).toBe(start);
    await page.reload();
    expect(await html.evaluate((h) => h.classList.contains('dark'))).toBe(start);
    expect(problems).toEqual([]);
  });

test('the capabilities filter keeps the cards that match and counts them',
  async ({ page, root, problems }) => {
    await page.goto(`${root}capabilities.html`);
    const cards = page.locator('li[data-search]');
    const total = await cards.count();
    const status = page.locator('[aria-live="polite"]');
    await expect(status).toHaveText(`${total} of ${total} shown`);
    await page.getByLabel('Filter by name, summary or tag').fill('  NEAR ');
    await expect(status).toHaveText(`1 of ${total} shown`);
    await expect(cards.filter({ visible: true })).toHaveCount(1);
    await expect(page.locator('li[id="events.near"]')).toBeVisible();
    await page.getByLabel('Filter by name, summary or tag').fill('no such capability');
    await expect(status).toHaveText(`0 of ${total} shown`);
    await page.getByLabel('Filter by name, summary or tag').fill('');
    await expect(cards.filter({ visible: true })).toHaveCount(total);
    await page.locator('li[id="events.near"] h2 a').click();
    await expect(page).toHaveURL(/capabilities\/events\.near\.html$/);
    await expect(page.locator('h1')).toHaveText('events.near');
    expect(problems).toEqual([]);
  });

test('a capability page opens its operation in the API explorer, self-hosted and AA when open',
  async ({ page, request, root, problems }, testInfo) => {
    const spec = await (await request.get(`${root}openapi.json`)).json();
    const operations = Object.values(spec.paths).flatMap((o) => Object.values(o));
    const tag = operations.find((o) => o.operationId === 'events.near').tags[0];
    // Swagger UI lists an operation once under each of its tags.
    const listed = operations.reduce((n, o) => n + Math.max(1, o.tags.length), 0);
    await page.goto(`${root}capabilities/events.near.html`);
    await page.getByRole('link', { name: 'Open in the API explorer' }).click();
    await expect(page).toHaveURL(`${root}swagger.html#/${tag}/events.near`);
    await expect(page.locator('.opblock')).toHaveCount(listed);
    // Swagger UI escapes the dot of the operation id in the element's id.
    const open = page.locator('.opblock.is-open');
    await expect(open).toHaveCount(1);
    await expect(open).toHaveId(`operations-${tag}-events\\.near`);
    await expect(open.locator('.parameters')).toContainText('radius_km');
    // A static site sends no request: "Try it out" is not offered.
    await expect(page.getByRole('button', { name: 'Try it out' })).toHaveCount(0);
    // Swagger UI's own dark theme follows the site's, and follows the toggle.
    const both = () => page.evaluate(() => ['dark', 'dark-mode']
      .map((c) => document.documentElement.classList.contains(c)));
    expect(await both()).toEqual([dark(testInfo), dark(testInfo)]);
    expect(await axe(page)).toEqual([]);
    await page.locator('#theme-toggle').click();
    await expect.poll(both).toEqual([!dark(testInfo), !dark(testInfo)]);
    // Swagger UI's colours transition; axe judges them once they have settled.
    await page.waitForFunction(() => document.getAnimations().length === 0);
    expect(await axe(page)).toEqual([]);
    expect(problems).toEqual([]);
  });

test('the head carries canonical, OpenGraph and JSON-LD; sub-pages a BreadcrumbList like the trail',
  async ({ page, root }) => {
    await page.goto(root);
    await expect(page.locator('link[rel="canonical"]')).toHaveAttribute('href', PRODUCTION);
    await expect(page.locator('meta[property="og:image"]'))
      .toHaveAttribute('content', /^https:\/\/korczis\.github\.io\/crisis-map\/og\/.+\.png$/);
    const blocks = page.locator('script[type="application/ld+json"]');
    const ld = async () => (await blocks.allTextContents())
      .flatMap((t) => [].concat(JSON.parse(t)['@graph'] ?? JSON.parse(t)));
    expect((await ld()).map((n) => n['@type'])).toContain('WebSite');
    await page.goto(`${root}catalog/event-types/fire.html`);
    const crumbs = (await ld()).find((n) => n['@type'] === 'BreadcrumbList').itemListElement;
    const trail = await page.getByRole('navigation', { name: 'Breadcrumb' }).locator('li')
      .allInnerTexts();
    expect(crumbs.map((c) => c.name)).toEqual(trail.map((t) => t.trim()));
    expect(crumbs.at(-1).item).toBe(`${PRODUCTION}catalog/event-types/fire.html`);
  });

test('a missing address answers 404 with the site\'s own page, which leads home',
  async ({ page, root }) => {
    const res = await page.goto(`${root}no/such/page`);
    expect(res.status()).toBe(404);
    await expect(page.locator('h1')).toHaveText('Page not found');
    expect(await axe(page)).toEqual([]);
    await page.getByRole('link', { name: 'Back to the overview' }).click();
    await expect(page).toHaveURL(root);
    await expect(page.locator('h1')).toHaveText('Crisis Map');
  });

/** The ranges of each of the site's own scripts that `run` left unexecuted, by file. Coverage is
 * taken per document: V8 reports only the scripts of the live page. */
async function unexecuted(page, root, run) {
  await page.coverage.startJSCoverage({ resetOnNavigation: false });
  await run();
  const out = new Map();
  for (const entry of await page.coverage.stopJSCoverage()) {
    if (!entry.url.startsWith(`${root}assets/`) || /\.min\.js$|alpine/.test(entry.url)) continue;
    const zero = entry.functions.flatMap((f) => f.ranges).filter((r) => r.count === 0)
      .map((r) => `${r.startOffset}-${r.endOffset}`);
    out.set(entry.url.slice(root.length + 'assets/'.length), { source: entry.source, zero });
  }
  return out;
}

test('the browser code the site ships runs in every line', async ({ page, root }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop-light', 'one project measures the coverage');
  const runs = [
    await unexecuted(page, root, async () => {
      await page.goto(`${root}capabilities.html`);
      await page.locator('#theme-toggle').click();
      await page.locator('#theme-toggle').click();
      await page.getByLabel('Filter by name, summary or tag').fill('events');
      await expect(page.locator('[aria-live="polite"]')).not.toHaveText(/^11 of/);
    }),
    await unexecuted(page, root, async () => {
      await page.goto(`${root}swagger.html#/events/events.near`);
      await expect(page.locator('.opblock.is-open')).toHaveCount(1);
      await page.locator('#theme-toggle').click();
      await expect(page.locator('html')).toHaveClass(/dark-mode/);
    }),
  ];
  for (const file of ['app.js', 'theme.mjs', 'swagger.js']) {
    const seen = runs.filter((r) => r.has(file)).map((r) => r.get(file));
    expect(seen.length, `${file} never loaded`).toBeGreaterThan(0);
    // A range counts as run when any document ran it.
    const unrun = seen[0].zero.filter((k) => seen.every((s) => s.zero.includes(k)))
      .map((k) => seen[0].source.slice(...k.split('-').map(Number)).trim()).filter(Boolean);
    expect(unrun, `${file}: code no test ran`).toEqual([]);
  }
});
