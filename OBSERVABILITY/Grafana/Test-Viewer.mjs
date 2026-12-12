// Optional local integration check. Reuse the existing Playwright lab installation.
import { createRequire } from 'node:module';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const requireUI = createRequire(new URL('../../UI/Playwright/package.json', import.meta.url));
const { chromium, expect } = requireUI('@playwright/test');
const checker = fileURLToPath(new URL('./Test-Panel.ps1', import.meta.url));
const browser = await chromium.launch({ channel: 'msedge' });
try {
  const page = await browser.newPage({ locale: 'en-US', timezoneId: 'UTC' });
  page.setDefaultTimeout(15000);
  const origin = 'http://127.0.0.1:3300';
  await page.route('**/*', route => new URL(route.request().url()).origin === origin
    ? route.continue() : route.abort());
  await page.goto(origin + '/d/lab-requests/request-investigation');
  const rows = page.getByRole('row');
  await expect(rows).toHaveText([
    'startMstraceIdservicestatusdurationMs', '0demo-42gateway200125', '10demo-42api200110'
  ], { timeout: 15000 });
  await page.getByText('Selected request', { exact: true }).hover();
  await page.getByRole('button', { name: 'Menu for panel Selected request' }).click();
  await page.getByText('Inspect', { exact: true }).hover();
  await page.getByText('Data', { exact: true }).click();
  await page.getByText('Data options', { exact: true }).click();
  async function toggle(name, enabled) {
    const label = page.locator('label').filter({ hasText: name });
    const input = page.locator('input[id="' + await label.getAttribute('for') + '"]');
    if (await input.isChecked() !== enabled) await label.click();
    await expect(input).toBeChecked({ checked: enabled });
  }
  await toggle('Formatted data', false);
  await toggle('Download for Excel', false);
  const exports = [];
  for (const selected of [false, true]) {
    await toggle('Apply panel transformations', selected);
    await expect(page.getByText('demo-420', { exact: true })).toHaveCount(selected ? 0 : 1);
    const pending = page.waitForEvent('download');
    await page.getByText('Download CSV', { exact: true }).click();
    const download = await pending;
    const args = ['-NoProfile', '-File', checker, '-CsvPath', await download.path()];
    if (selected) args.push('-TraceId', 'demo-42');
    execFileSync('pwsh', args, { stdio: ['ignore', 'ignore', 'inherit'] });
    exports.push(selected ? 'demo-42' : 'all');
  }
  console.log(JSON.stringify({ browser: browser.version(), renderedRows: 2, verifiedCsv: exports }));
} finally {
  await browser.close();
}
