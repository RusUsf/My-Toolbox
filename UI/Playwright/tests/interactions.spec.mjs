import { test, expect } from '@playwright/test';
import { validateExchange } from '../../../APIs/OpenAPI/contract.mjs';

// Interactive /orders flows. Every captured wire response is checked against the live /api/openapi.json.
// Only order-9 is mutable; it is reset through the public PATCH before and after each test.
const traceparent = /^00-([0-9a-f]{32})-[0-9a-f]{16}-0[01]$/;
const draft = { id: 'order-9', displayName: 'Draft intake', status: 'pending' };
const isList = response => new URL(response.url()).pathname === '/api/orders';
const isRename = response => response.request().method() === 'PATCH' && response.url().endsWith('/api/orders/order-9');
const resultRows = page => page.getByRole('table', { name: 'Order results' }).getByRole('row').filter({ has: page.getByRole('cell') });
let spec, runtimeErrors, expectedConsole;

async function resetDraft(request) {
  const response = await request.patch('/api/orders/order-9', { data: { displayName: draft.displayName } });
  expect(response.status()).toBe(200);
}
async function contract(response, method, pathTemplate) {
  const body = await response.json();
  const { errors } = validateExchange(spec, {
    method, pathTemplate, status: response.status(), contentType: response.headers()['content-type'], body
  });
  expect(errors, `${method} ${response.url()}`).toEqual([]);
  return body;
}
async function openOrders(page) {
  const [response] = await Promise.all([page.waitForResponse(isList), page.goto('/orders')]);
  return response;
}

test.beforeEach(async ({ page, request }) => {
  await resetDraft(request);
  spec = await (await request.get('/api/openapi.json')).json();
  runtimeErrors = [];
  expectedConsole = [];
  page.on('pageerror', error => runtimeErrors.push('pageerror: ' + error.message));
  page.on('console', message => { if (message.type() === 'error') runtimeErrors.push(message.text()); });
});

test.afterEach(async ({ request }) => {
  await resetDraft(request);
  // Runtime gate: no uncaught exception and no console error except ones the test declared.
  expect(runtimeErrors.filter(text => !expectedConsole.some(pattern => pattern.test(text)))).toEqual([]);
});

test('nav links switch between the list and detail pages', async ({ page }) => {
  await openOrders(page);
  const [named] = await Promise.all([
    page.waitForResponse('**/api/orders/order-7'), page.getByRole('link', { name: 'Named order', exact: true }).click()
  ]);
  expect(await contract(named, 'GET', '/api/orders/{orderId}')).toEqual({ id: 'order-7', displayName: 'Sample order', status: 'ready' });
  await expect(page).toHaveURL(/\/orders\/order-7$/);
  await expect(page.getByRole('heading', { name: 'Sample order', exact: true })).toBeVisible();

  const [unnamed] = await Promise.all([
    page.waitForResponse('**/api/orders/order-8'), page.getByRole('link', { name: 'Unnamed order', exact: true }).click()
  ]);
  expect((await contract(unnamed, 'GET', '/api/orders/{orderId}')).displayName).toBeNull();
  await expect(page.getByRole('heading', { name: 'order-8', exact: true })).toBeVisible();

  const [list] = await Promise.all([page.waitForResponse(isList), page.getByRole('link', { name: 'All orders', exact: true }).click()]);
  expect((await contract(list, 'GET', '/api/orders')).items).toHaveLength(2);
  await expect(page).toHaveURL(/\/orders$/);
  await expect(page.getByRole('heading', { name: 'Orders', exact: true })).toBeVisible();
  await expect(resultRows(page)).toHaveCount(2);
});

test('Next page follows the opaque cursor and matches OpenAPI', async ({ page }) => {
  const first = await openOrders(page);
  const page1 = await contract(first, 'GET', '/api/orders');
  expect(page1.items.map(order => order.id)).toEqual(['order-7', 'order-8']);
  expect(page1.nextCursor).toEqual(expect.any(String));
  expect(first.headers().traceparent).toMatch(traceparent);
  await expect(page.getByRole('main')).toMatchAriaSnapshot(`
    - navigation "Examples":
      - link "All orders"
      - link "Named order"
      - link "Unnamed order"
    - heading "Orders" [level=1]
    - form "Filter orders":
      - searchbox "Search"
      - combobox "Status"
      - button "Apply filters"
    - table "Order results":
      - rowgroup:
        - row "ID Display name Status"
      - rowgroup:
        - row "order-7 Sample order ready"
        - row "order-8 (none) ready"
    - button "Next page"
    - status: Page 1 · 2 orders
    - heading "Rename order-9" [level=2]
    - form "Rename order-9":
      - textbox "Display name"
      - button "Save name"
  `);

  const next = page.getByRole('button', { name: 'Next page' });
  const [second] = await Promise.all([page.waitForResponse(isList), next.click()]);
  expect([...new URL(second.url()).searchParams]).toEqual([['cursor', page1.nextCursor]]);
  expect(await contract(second, 'GET', '/api/orders')).toEqual({
    items: [draft, { id: 'order-10', displayName: 'Nightly export', status: 'archived' }], nextCursor: null
  });
  await expect(resultRows(page)).toHaveText([/order-9.*Draft intake.*pending/, /order-10.*Nightly export.*archived/]);
  await expect(next).toBeDisabled();
  await expect(page.getByRole('status')).toHaveText('Page 2 · 2 orders');

  // Native request timing from the browser network stack, no CDP session.
  expect(await second.finished()).toBeNull();
  const timing = second.request().timing();
  expect(timing.startTime).toBeGreaterThan(0);
  expect(timing.responseEnd).toBeGreaterThanOrEqual(0);
});

test('Apply filters sends status and search and renders matches or an empty result', async ({ page }) => {
  await openOrders(page);
  const apply = page.getByRole('button', { name: 'Apply filters' });
  await page.getByLabel('Status', { exact: true }).selectOption('pending');
  await page.getByLabel('Search', { exact: true }).fill('DRAFT');
  const [filtered] = await Promise.all([page.waitForResponse(isList), apply.click()]);
  expect(Object.fromEntries(new URL(filtered.url()).searchParams)).toEqual({ q: 'DRAFT', status: 'pending' });
  expect(await contract(filtered, 'GET', '/api/orders')).toEqual({ items: [draft], nextCursor: null });
  await expect(resultRows(page)).toHaveText([/order-9.*Draft intake.*pending/]);
  await expect(page.getByRole('button', { name: 'Next page' })).toBeDisabled();

  await page.getByLabel('Search', { exact: true }).fill('no-such-name');
  const [empty] = await Promise.all([page.waitForResponse(isList), apply.click()]);
  expect(empty.status()).toBe(200);
  expect(await contract(empty, 'GET', '/api/orders')).toEqual({ items: [], nextCursor: null });
  await expect(resultRows(page)).toHaveCount(0);
  await expect(page.getByRole('status')).toHaveText('No matching orders');
  await expect(page.getByRole('alert')).toBeHidden();
});

test('Rename shows ProblemDetails for invalid names then saves a valid one', async ({ page }) => {
  // Chromium reports each 4xx fetch as a console error; only the two deliberate 400s are allowed.
  expectedConsole = [/status of 400/];
  await openOrders(page);
  await page.getByLabel('Status', { exact: true }).selectOption('pending');
  await Promise.all([page.waitForResponse(isList), page.getByRole('button', { name: 'Apply filters' }).click()]);
  const rows = resultRows(page);
  const input = page.getByLabel('Display name', { exact: true });
  const save = page.getByRole('button', { name: 'Save name' });

  for (const [name, detail] of [
    ['   ', 'displayName must not be blank.'],
    ['x'.repeat(41), 'displayName must be 40 characters or fewer.']
  ]) {
    await input.fill(name);
    const [rejected] = await Promise.all([page.waitForResponse(isRename), save.click()]);
    expect(rejected.request().postDataJSON()).toEqual({ displayName: name });
    expect(rejected.status()).toBe(400);
    expect(rejected.headers()['content-type']).toMatch(/^application\/problem\+json/);
    const problem = await contract(rejected, 'PATCH', '/api/orders/{orderId}');
    expect(problem).toMatchObject({ status: 400, title: 'Invalid display name', detail });
    expect(problem.traceId).toBe(traceparent.exec(rejected.headers().traceparent)[1]);
    await expect(page.getByRole('alert')).toHaveText(detail);
    await expect(rows).toHaveText([/order-9.*Draft intake.*pending/]);
  }

  await input.fill('Renamed intake');
  const [saved] = await Promise.all([page.waitForResponse(isRename), save.click()]);
  expect(saved.status()).toBe(200);
  expect(await contract(saved, 'PATCH', '/api/orders/{orderId}')).toEqual({ ...draft, displayName: 'Renamed intake' });
  expect(saved.headers().traceparent).toMatch(traceparent);
  await expect(page.getByRole('alert')).toBeHidden();
  await expect(rows).toHaveText([/order-9.*Renamed intake.*pending/]);
  await expect(page.getByRole('status')).toHaveText('Saved order-9 as Renamed intake');
  expect(runtimeErrors.filter(text => /status of 400/.test(text))).toHaveLength(2);
});

test('API returns contract-valid ProblemDetails for bad queries and protected renames', async ({ request }) => {
  const item = '/api/orders/{orderId}';
  for (const [method, path, template, data, status, detail] of [
    ['GET', '/api/orders?status=shipped', '/api/orders', undefined, 400, /status must be one of/],
    ['GET', '/api/orders?limit=0', '/api/orders', undefined, 400, /limit must be/],
    ['GET', '/api/orders?cursor=not-a-cursor', '/api/orders', undefined, 400, /cursor/],
    ['PATCH', '/api/orders/order-7', item, { displayName: 'Changed' }, 409, /read-only/],
    ['PATCH', '/api/orders/order-404', item, { displayName: 'Changed' }, 404, /not found/],
    ['PATCH', '/api/orders/order-9', item, { displayName: 'Changed', extra: 1 }, 400, /only displayName/],
    ['PATCH', '/api/orders/order-9', item, { displayName: 5 }, 400, /string or null/]
  ]) {
    const response = await request.fetch(path, { method, data });
    expect(response.status(), `${method} ${path}`).toBe(status);
    const problem = await contract(response, method, template);
    expect(problem.detail).toMatch(detail);
    expect(problem.traceId).toBe(traceparent.exec(response.headers().traceparent)[1]);
  }
  expect(await (await request.get('/api/orders/order-7')).json()).toEqual({ id: 'order-7', displayName: 'Sample order', status: 'ready' });

  const cleared = await request.patch('/api/orders/order-9', { data: { displayName: null } });
  expect(await contract(cleared, 'PATCH', item)).toEqual({ ...draft, displayName: null });

  const first = await (await request.get('/api/orders')).json();
  const replay = await request.get('/api/orders?status=pending&cursor=' + first.nextCursor);
  expect(replay.status()).toBe(400);
  expect((await contract(replay, 'GET', '/api/orders')).detail).toMatch(/cursor/);
});
