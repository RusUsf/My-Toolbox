import { defineConfig } from '@playwright/test';
import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('.', import.meta.url));
const roots = [process.env['ProgramFiles(x86)'], process.env.ProgramFiles, process.env.LOCALAPPDATA].filter(Boolean);
const candidates = {
  msedge: [...roots.map(p => join(p, 'Microsoft/Edge/Application/msedge.exe')),
    '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge', '/opt/microsoft/msedge/msedge'],
  chrome: [...roots.map(p => join(p, 'Google/Chrome/Application/chrome.exe')),
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '/opt/google/chrome/chrome']
};
const channel = process.env.LAB_BROWSER ||
  Object.keys(candidates).find(name => candidates[name].some(path => existsSync(path)));
if (!['msedge', 'chrome', 'chromium'].includes(channel)) {
  throw Error('Set LAB_BROWSER to an installed msedge, chrome or provisioned chromium.');
}
const baseURL = 'http://127.0.0.1:43217';
const dir = join(root, 'artifacts', process.env.LAB_DIAGNOSE === '1' ? 'diagnosis' : 'normal');
export default defineConfig({
  testDir: './tests',
  workers: 1,
  retries: 0,
  projects: [{ name: channel }],
  use: {
    baseURL, browserName: 'chromium', channel: channel === 'chromium' ? undefined : channel,
    trace: 'retain-on-failure'
  },
  outputDir: join(dir, 'results'),
  reporter: [['list'], ['json', { outputFile: join(dir, 'report.json') }]],
  webServer: {
    command: 'node server.mjs', cwd: root, url: baseURL + '/health',
    reuseExistingServer: false, timeout: 10000
  }
});
