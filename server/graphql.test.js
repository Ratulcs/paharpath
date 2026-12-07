const assert = require('node:assert/strict');
const test = require('node:test');

const { createResolvers } = require('./graphql');

const data = {
  places: [
    { name: 'Nilgiri', district: 'Bandarban', category: 'Hill' },
    { name: 'Boga Lake', district: 'Bandarban', category: 'Lake' },
    { name: 'Kaptai Lake', district: 'Rangamati', category: 'Lake' },
  ],
  waterfalls: [
    { name: 'Nafakhum', district: 'Bandarban', category: 'Waterfall' },
  ],
  foods: [{ name: 'Bamboo Chicken', district: 'Bandarban', price: 350 }],
  restaurants: [],
  hotels: [],
  vehicles: [],
};

const query = createResolvers(data).Query;

test('places filters by district and type and paginates', () => {
  const result = query.places(null, {
    district: 'bandarban',
    type: 'Hill',
    page: 1,
    limit: 1,
  });

  assert.equal(result.items.length, 1);
  assert.equal(result.items[0].name, 'Nilgiri');
  assert.equal(result.totalPages, 1);
  assert.equal(result.currentPage, 1);
  assert.match(result.items[0].id, /^places-/);
});

test('place lookup uses the generated id and category search spans collections', () => {
  const item = query.places(null, { page: 1, limit: 1 }).items[0];
  assert.equal(query.place(null, { id: item.id }).name, item.name);
  assert.deepEqual(
    query.search(null, { term: 'bamboo' }).map(({ kind, name }) => ({
      kind,
      name,
    })),
    [{ kind: 'Food', name: 'Bamboo Chicken' }],
  );
});

test('pagination, district, and search inputs report clear validation errors', () => {
  assert.throws(
    () => query.foods(null, { page: 0 }),
    (error) =>
      error.extensions.code === 'BAD_USER_INPUT' &&
      error.message.includes('page'),
  );
  assert.throws(
    () => query.hotels(null, { district: 'Atlantis' }),
    (error) =>
      error.extensions.code === 'BAD_USER_INPUT' &&
      error.message.includes('district'),
  );
  assert.throws(
    () => query.search(null, { term: '  ' }),
    (error) =>
      error.extensions.code === 'BAD_USER_INPUT' &&
      error.message.includes('term'),
  );
});
