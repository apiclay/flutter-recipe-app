import http from 'node:http';

const UPSTREAM =
  'https://api.apiclay.com/v1/api/foodrecipe/food/recipe';

const HOST = '127.0.0.1';
const PORT = 8787;
const CACHE_TTL = 5 * 60 * 1000;
const MAX_CACHE = 100;
const MAX_CALLS = 30;
const HOUR = 60 * 60 * 1000;

function safeSource(value) {
  if (typeof value !== 'string' || !value.trim()) return null;

  const input = value.trim();
  const candidate = /^[a-z][a-z0-9+.-]*:/i.test(input)
    ? input
    : `https://${input}`;

  try {
    const url = new URL(candidate);
    if (!['http:', 'https:'].includes(url.protocol)) return null;
    if (!url.hostname) return null;
    if (url.username || url.password) return null;
    return url.href;
  } catch {
    return null;
  }
}

function strings(value) {
  return Array.isArray(value)
    ? value.filter(x => typeof x === 'string')
    : [];
}

function normalize(payload) {
  const group = payload?.results?.[0];
  const hits = Array.isArray(group?.hits) ? group.hits : [];

  return {
    total: Number.isFinite(group?.found)
      ? Math.max(0, group.found) : 0,
    collectionSize: Number.isFinite(group?.out_of)
      ? Math.max(0, group.out_of) : 0,
    recipes: hits
      .map(hit => hit?.document)
      .filter(doc => doc && typeof doc === 'object')
      .map(doc => ({
        id: String(doc.id ?? ''),
        title: typeof doc.title === 'string'
          ? doc.title : 'Untitled recipe',
        ingredients: strings(doc.ingredients_with_measurements),
        directions: strings(doc.directions),
        sourceUrl: safeSource(doc.link),
      })),
  };
}

function send(res, status, data) {
  res.writeHead(status, {
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'no-store',
    'x-content-type-options': 'nosniff',
  });
  res.end(JSON.stringify(data));
}

export function createApp({
  token,
  fetchImpl = fetch,
  now = Date.now,
} = {}) {
  const cache = new Map();
  const pending = new Map();
  let attempts = [];

  async function getRecipes(query) {
    const key = query.toLowerCase();
    const current = now();
    const cached = cache.get(key);

    if (cached && cached.expires > current) {
      cache.delete(key);
      cache.set(key, cached);
      return cached.data;
    }
    if (cached) cache.delete(key);

    if (pending.has(key)) return pending.get(key);

    attempts = attempts.filter(t => current - t < HOUR);
    if (attempts.length >= MAX_CALLS) {
      const error = new Error('budget');
      error.status = 429;
      throw error;
    }

    if (!token || token === 'YOUR_APICLAY_TOKEN') {
      const error = new Error('configuration');
      error.status = 503;
      throw error;
    }

    // Reserve the budget before starting the upstream call.
    attempts.push(current);

    const task = (async () => {
      const response = await fetchImpl(UPSTREAM, {
        method: 'POST',
        headers: {
          token,
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          searches: [{ q: query }],
        }),
        signal: AbortSignal.timeout(30000),
      });

      if (!response.ok) throw new Error('upstream');

      const payload = await response.json();
      if (!Array.isArray(payload?.results)) {
        throw new Error('invalid upstream response');
      }

      const data = normalize(payload);

      cache.delete(key);
      cache.set(key, {
        data,
        expires: now() + CACHE_TTL,
      });

      while (cache.size > MAX_CACHE) {
        cache.delete(cache.keys().next().value);
      }

      return data;
    })();

    pending.set(key, task);
    try {
      return await task;
    } finally {
      pending.delete(key);
    }
  }

  return http.createServer(async (req, res) => {
    const url = new URL(req.url ?? '/', 'http://localhost');

    if (req.method === 'GET' && url.pathname === '/health') {
      return send(res, 200, { status: 'ok' });
    }

    if (req.method !== 'GET' || url.pathname !== '/recipes') {
      return send(res, 404, { error: 'Not found' });
    }

    const q = url.searchParams.get('q')?.trim() ?? '';
    if (!q || q.length > 100) {
      return send(res, 400, {
        error: 'Search must contain 1–100 characters.',
      });
    }

    try {
      const data = await getRecipes(q);
      return send(res, 200, data);
    } catch (error) {
      if (error.status === 429) {
        return send(res, 429, {
          error: 'Tutorial hourly request budget reached.',
        });
      }

      if (error.status === 503) {
        return send(res, 503, {
          error: 'Recipe service is not configured.',
        });
      }

      return send(res, 502, {
        error: 'Recipe provider temporarily unavailable.',
      });
    }
  });
}

if (process.argv[1] &&
    import.meta.url === new URL(`file://${process.argv[1]}`).href) {
  const app = createApp({
    token: process.env.APICLAY_TOKEN,
  });

  app.listen(PORT, HOST, () => {
    console.log(`Pantry backend: http://${HOST}:${PORT}`);
  });
}
