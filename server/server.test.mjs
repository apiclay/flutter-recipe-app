import test from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { createApp } from './server.mjs';

const TOKEN = 'TEST_SECRET_DO_NOT_EXPOSE';

const upstreamData = {
  results: [{
    found: 27577,
    out_of: 2231142,
    hits: [{
      document: {
        id: '2142191',
        title: 'Pasta',
        ingredients_with_measurements: [
          '12 lb whole wheat penne',
          '2 garlic cloves',
        ],
        directions: [
          'combine all, bake until cheese melts.',
        ],
        link: 'www.food.com/recipe/pasta-246484',
      },
    }],
  }],
};

async function withServer(options, run) {
  const server = createApp(options);
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');

  const address = server.address();
  const base = `http://127.0.0.1:${address.port}`;

  try {
    await run(base);
  } finally {
    await new Promise((resolve, reject) => {
      server.close(error => error ? reject(error) : resolve());
    });
  }
}

test('health and route restrictions', async () => {
  await withServer({ token: TOKEN }, async base => {
    const health = await fetch(`${base}/health`);
    assert.equal(health.status, 200);
    assert.deepEqual(await health.json(), { status: 'ok' });

    const missing = await fetch(`${base}/weather`);
    assert.equal(missing.status, 404);

    const wrongMethod = await fetch(`${base}/recipes?q=pasta`, {
      method: 'POST',
    });
    assert.equal(wrongMethod.status, 404);
  });
});

test('maps request, normalizes response and hides token', async () => {
  let calls = 0;

  const fakeFetch = async (url, options) => {
    calls++;
    assert.equal(
      url,
      'https://api.apiclay.com/v1/api/foodrecipe/food/recipe',
    );
    assert.equal(options.method, 'POST');
    assert.equal(options.headers.token, TOKEN);
    assert.deepEqual(JSON.parse(options.body), {
      searches: [{ q: 'pasta' }],
    });

    return new Response(JSON.stringify(upstreamData), {
      status: 200,
      headers: { 'content-type': 'application/json' },
    });
  };

  await withServer({
    token: TOKEN,
    fetchImpl: fakeFetch,
  }, async base => {
    const response = await fetch(`${base}/recipes?q=pasta`);
    assert.equal(response.status, 200);

    const body = await response.text();
    assert.equal(body.includes(TOKEN), false);
    assert.equal(body.includes('headers'), false);

    const data = JSON.parse(body);
    assert.equal(data.total, 27577);
    assert.equal(data.collectionSize, 2231142);
    assert.equal(data.recipes.length, 1);

    assert.deepEqual(data.recipes[0], {
      id: '2142191',
      title: 'Pasta',
      ingredients: [
        '12 lb whole wheat penne',
        '2 garlic cloves',
      ],
      directions: [
        'combine all, bake until cheese melts.',
      ],
      sourceUrl: 'https://www.food.com/recipe/pasta-246484',
    });

    // Same search should use cache.
    const again = await fetch(`${base}/recipes?q=pasta`);
    assert.equal(again.status, 200);
    assert.equal(calls, 1);
  });
});

test('rejects invalid searches without upstream calls', async () => {
  let calls = 0;

  await withServer({
    token: TOKEN,
    fetchImpl: async () => {
      calls++;
      throw new Error('Should not run');
    },
  }, async base => {
    for (const q of ['', '   ', 'x'.repeat(101)]) {
      const response = await fetch(
        `${base}/recipes?q=${encodeURIComponent(q)}`,
      );
      assert.equal(response.status, 400);
    }
    assert.equal(calls, 0);
  });
});

test('handles empty hits and unsafe source URLs', async () => {
  const fakeFetch = async () => new Response(JSON.stringify({
    results: [{
      found: 2,
      out_of: 10,
      hits: [
        { document: {
          id: 1, title: 'One',
          link: 'javascript:alert(1)',
        }},
        { document: {
          id: 2, title: 'Two',
          link: 'https://example.com/recipe',
          directions: ['Mix'],
        }},
      ],
    }],
  }), { status: 200 });

  await withServer({
    token: TOKEN,
    fetchImpl: fakeFetch,
  }, async base => {
    const response = await fetch(`${base}/recipes?q=food`);
    const data = await response.json();

    assert.equal(data.recipes[0].sourceUrl, null);
    assert.deepEqual(data.recipes[0].ingredients, []);
    assert.deepEqual(data.recipes[0].directions, []);
    assert.equal(
      data.recipes[1].sourceUrl,
      'https://example.com/recipe',
    );
  });
});

test('upstream errors do not leak secrets', async () => {
  await withServer({
    token: TOKEN,
    fetchImpl: async () => {
      throw new Error(`Private upstream failure: ${TOKEN}`);
    },
  }, async base => {
    const response = await fetch(`${base}/recipes?q=pasta`);
    assert.equal(response.status, 502);

    const body = await response.text();
    assert.equal(body.includes(TOKEN), false);
    assert.equal(body.includes('Private upstream'), false);
  });
});

test('missing configuration is handled safely', async () => {
  await withServer({
    token: '',
    fetchImpl: async () => {
      throw new Error('Should not call upstream');
    },
  }, async base => {
    const response = await fetch(`${base}/recipes?q=pasta`);
    assert.equal(response.status, 503);
    assert.equal(
      (await response.text()).includes('APICLAY_TOKEN'),
      false,
    );
  });
});

test('enforces 30 upstream attempts per hour', async () => {
  let calls = 0;
  let clock = 1000000;

  const fakeFetch = async () => {
    calls++;
    return new Response(JSON.stringify({
      results: [{ found: 0, out_of: 0, hits: [] }],
    }), { status: 200 });
  };

  await withServer({
    token: TOKEN,
    fetchImpl: fakeFetch,
    now: () => clock,
  }, async base => {
    for (let i = 0; i < 30; i++) {
      const response = await fetch(`${base}/recipes?q=q${i}`);
      assert.equal(response.status, 200);
    }

    const limited = await fetch(`${base}/recipes?q=extra`);
    assert.equal(limited.status, 429);
    assert.equal(calls, 30);

    // Cache hits remain available after budget exhaustion.
    const cached = await fetch(`${base}/recipes?q=q0`);
    assert.equal(cached.status, 200);
    assert.equal(calls, 30);

    // After an hour, a new upstream request is allowed.
    clock += 60 * 60 * 1000 + 1;
    const renewed = await fetch(`${base}/recipes?q=extra`);
    assert.equal(renewed.status, 200);
    assert.equal(calls, 31);
  });
});

test('cache expires after five minutes', async () => {
  let calls = 0;
  let clock = 0;

  const fakeFetch = async () => {
    calls++;
    return new Response(JSON.stringify({
      results: [{ found: 0, out_of: 0, hits: [] }],
    }), { status: 200 });
  };

  await withServer({
    token: TOKEN,
    fetchImpl: fakeFetch,
    now: () => clock,
  }, async base => {
    await fetch(`${base}/recipes?q=pasta`);
    await fetch(`${base}/recipes?q=pasta`);
    assert.equal(calls, 1);

    clock += 5 * 60 * 1000 + 1;
    await fetch(`${base}/recipes?q=pasta`);
    assert.equal(calls, 2);
  });
});
