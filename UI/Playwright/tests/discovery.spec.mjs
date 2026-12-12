import { test, expect } from '@playwright/test';
import { readFile, rm } from 'node:fs/promises';
import { join } from 'node:path';
import { installReadOnlyDiscovery } from '../discover.mjs';

test('read-only discovery blocks mutation and emits schema-only evidence', async ({ page }, testInfo) => {
  const output = join(testInfo.outputDir, 'discovery.json');
  const finish = await installReadOnlyDiscovery(page);
  await page.goto('/discover');
  await expect(page.locator('#guard')).toHaveText('mutation blocked');
  const artifact = await finish(output);
  const record = artifact.requests.find(item => item.path === '/api/discovery');
  expect(record).toMatchObject({
    page: '/discover', method: 'GET', path: '/api/discovery', status: 200,
    traceId: '0123456789abcdef0123456789abcdef',
    responseSchema: { 'items[].quantity': 'integer', 'order.displayName': 'null', 'order.email': 'string' }
  });
  const raw = await readFile(output, 'utf8');
  expect(raw).not.toMatch(/secret-canary|canary@corp\.invalid|authorization|cookie|access_token/i);
  await rm(output, { force: true });
});

test('read-only POST opt-in still blocks PUT PATCH and DELETE', async ({ page }) => {
  await installReadOnlyDiscovery(page, { allowReadOnlyPost: true });
  await page.goto('/discover');
  const outcomes = await page.evaluate(async () => Object.fromEntries(await Promise.all(
    ['POST', 'PUT', 'PATCH', 'DELETE'].map(async method => {
      try {
        await fetch('/api/discovery', { method });
        return [method, 'continued'];
      } catch { return [method, 'blocked']; }
    })
  )));
  expect(outcomes).toEqual({ POST: 'continued', PUT: 'blocked', PATCH: 'blocked', DELETE: 'blocked' });
});
