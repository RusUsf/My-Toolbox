import { test, expect } from '@playwright/test';
import { validateExchange } from '../../../APIs/OpenAPI/contract.mjs';

const pathTemplate = '/api/orders/{orderId}';
async function loadSpec(request) {
  const response = await request.get('/api/openapi.json');
  expect(response.ok()).toBeTruthy();
  return response.json();
}
async function openAndValidate(page, spec, pagePath) {
  const received = page.waitForResponse(response => response.url().includes('/api/orders/'));
  await page.goto(pagePath);
  const response = await received;
  const body = await response.json();
  const result = validateExchange(spec, { method: 'GET', pathTemplate, status: response.status(), contentType: response.headers()['content-type'], body });
  expect(result.errors).toEqual([]);
  return { response, body };
}
async function fulfillValidated(route, spec, status, body) {
  const contentType = 'application/json';
  const result = validateExchange(spec, { method: 'GET', pathTemplate, status, contentType, body });
  if (!result.valid) throw new Error(`Stale Playwright mock: ${result.errors.join('; ')}`);
  await route.fulfill({ status, contentType, body: JSON.stringify(body) });
}

for (const [name, path, status, assertion] of [
  ['live order-7 string name', '/orders/order-7', 200, body => body.displayName === 'Sample order'],
  ['live order-8 nullable name', '/orders/order-8', 200, body => body.displayName === null],
  ['live 401 error', '/orders/order-7?fault=401', 401, body => body.error === 'Simulated failure'],
  ['live 500 error', '/orders/order-7?fault=500', 500, body => body.error === 'Simulated failure']
]) test(name + ' matches OpenAPI', async ({ page, request }) => {
  const spec = await loadSpec(request);
  const result = await openAndValidate(page, spec, path);
  expect(result.response.status()).toBe(status);
  expect(assertion(result.body)).toBeTruthy();
});

test('schema-checked page.route mock renders', async ({ page, request }) => {
  const spec = await loadSpec(request);
  await page.route('**/api/orders/order-7', route => fulfillValidated(route, spec, 200, { id: 'order-7', displayName: 'Parallel mock', status: 'pending' }));
  await page.goto('/orders/order-7');
  await expect(page.getByRole('heading', { name: 'Parallel mock' })).toBeVisible();
  await expect(page.getByRole('status')).toHaveText('pending');
});

test('schema-checked page.route rejects an impossible stale mock', async ({ page, request }) => {
  const spec = await loadSpec(request);
  let rejected;
  await page.route('**/api/orders/order-7', async route => {
    try { await fulfillValidated(route, spec, 200, { id: 'order-7', displayName: 12345 }); }
    catch (error) { rejected = error; await route.abort('failed'); }
  });
  await page.goto('/orders/order-7');
  await expect.poll(() => rejected?.message).toContain('Stale Playwright mock:');
  expect(rejected.message).toContain('displayName');
  expect(rejected.message).toContain('status');
  await expect(page.getByRole('alert')).toHaveText('Cannot reach the API');
});
