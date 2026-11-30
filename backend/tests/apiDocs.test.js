'use strict';

/**
 * Keeps docs/API.md and the Postman collection in step with the routes the
 * Express app really serves. If this fails after adding or changing a route:
 * run `npm run docs:routes`, describe the route in docs/API.md, and add a
 * request to docs/bhet.postman_collection.json.
 */
const fs = require('fs');
const path = require('path');
const app = require('../src/app');
const { closePool } = require('../src/config/db');
const {
  apiRoutes,
  renderIndex,
  readIndex,
  DOCS_FILE,
  API_PREFIX,
} = require('../scripts/api-routes');

const markdown = fs.readFileSync(DOCS_FILE, 'utf8').replace(/\r\n/g, '\n');
const collection = JSON.parse(
  fs.readFileSync(path.join(__dirname, '..', 'docs', 'bhet.postman_collection.json'), 'utf8'),
);
const routes = apiRoutes(app);
const key = (method, routePath) => `${method} ${routePath.replace(/:[A-Za-z]+/g, ':param')}`;
const routeKeys = new Set(routes.map((r) => key(r.method, r.path)));

afterAll(async () => {
  await closePool();
});

describe('docs/API.md', () => {
  it('has an up-to-date generated route index (run `npm run docs:routes`)', () => {
    expect(readIndex(markdown)).toBe(renderIndex(routes));
  });

  // The prose, outside the generated index
  const prose = markdown.replace(readIndex(markdown), '');
  const escape = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

  it.each(routes.map((r) => [`${r.method} ${r.path}`, r]))('describes %s', (_label, route) => {
    const mention = new RegExp('`' + escape(`${route.method} ${route.path}`) + '[`?]');
    expect(prose).toMatch(mention);
  });

  it('mentions no route that does not exist', () => {
    const mentioned = [...prose.matchAll(/`(GET|POST|PUT|PATCH|DELETE) (\/[^`?\s]*)/g)].map(
      ([, method, p]) => ({
        method,
        path: p.startsWith(API_PREFIX) ? p.slice(API_PREFIX.length) : p,
      }),
    );
    expect(mentioned.length).toBeGreaterThan(routes.length);
    const unknown = mentioned
      .filter(({ path: p }) => !p.startsWith('/uploads/')) // static files, not an API route
      .filter(({ method, path: p }) => !routeKeys.has(key(method, p)))
      .map(({ method, path: p }) => `${method} ${p}`);
    expect(unknown).toEqual([]);
  });
});

describe('docs/bhet.postman_collection.json', () => {
  function requestsOf(items) {
    return items.flatMap((item) => (item.item ? requestsOf(item.item) : [item.request]));
  }
  const requests = requestsOf(collection.item).map((req) => {
    const segments = req.url.path.map((segment) =>
      /^\{\{.+\}\}$/.test(segment) ? ':param' : segment,
    );
    return `${req.method} /${segments.join('/')}`;
  });

  it('has a request for every route', () => {
    const missing = [...routeKeys].filter((k) => !requests.includes(k));
    expect(missing).toEqual([]);
  });

  it('has no request for a route that does not exist', () => {
    const unknown = requests.filter((k) => !routeKeys.has(k));
    expect(unknown).toEqual([]);
  });
});
