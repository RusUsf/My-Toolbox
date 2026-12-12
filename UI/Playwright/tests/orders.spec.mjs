import { test, expect } from '@playwright/test';

async function openOrder(page, id, fault = '') {
  const path = '/orders/' + id + (fault ? '?fault=' + fault : '');
  // Register before navigation so a fast loopback response cannot be missed.
  const received = page.waitForResponse('**/api' + path);
  await page.goto(path);
  return received;
}

for (const [id, displayName, heading] of [
  ['order-7', 'Sample order', 'Sample order'],
  ['order-8', null, 'order-8']
]) {
  test(id + ' renders the expected heading', async ({ page }) => {
    const inject = id === 'order-7' && process.env.LAB_DIAGNOSE === '1';
    const response = await openOrder(page, id, inject ? '500' : '');
    expect(response.status()).toBe(200);
    expect(await response.json()).toEqual({ id, displayName, status: 'ready' });
    await expect(page.getByRole('heading', { name: heading, exact: true })).toBeVisible();
    await expect(page.getByRole('status')).toHaveText('ready');
    await expect(page.getByRole('alert')).toBeHidden();
  });
}

for (const fault of ['401', '500', 'malformed']) {
  test('handles ' + fault, async ({ page }) => {
    const response = await openOrder(page, 'order-7', fault);
    if (fault === 'malformed') {
      expect(response.status()).toBe(200);
      await expect(response.json()).rejects.toThrow();
      await expect(page.getByRole('alert')).toHaveText('Invalid order JSON');
    } else {
      expect(response.status()).toBe(Number(fault));
      expect(await response.json()).toEqual({ error: 'Simulated failure' });
      await expect(page.getByRole('alert')).toHaveText('Order unavailable (HTTP ' + fault + ')');
    }
    await expect(page.getByRole('heading')).toHaveText('Order details');
    await expect(page.getByRole('status')).toBeHidden();
  });
}
