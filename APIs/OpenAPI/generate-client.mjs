import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

const source = `// Generated from orders-data.openapi.json. Do not edit by hand.
import { assertExchange } from '../contract.mjs';

/** @typedef {'pending'|'ready'|'unknown_future_value'} KnownOrderStatus */
/** @typedef {{ value: KnownOrderStatus, raw: string }} OpenOrderStatus */
/** @typedef {{ id: string, status: OpenOrderStatus, displayName: string|null, internalCost: number }} Order */

/** @param {string} raw @returns {OpenOrderStatus} */
export function normalizeStatus(raw) {
  return { value: raw === 'pending' || raw === 'ready' ? raw : 'unknown_future_value', raw };
}

/**
 * @param {{ baseUrl: string, validationSpec: object, correlationId?: string }} options
 */
export function createOrdersDataClient({ baseUrl, validationSpec, correlationId = 'synthetic-bff-42' }) {
  return {
    /** @param {string} orderId @returns {Promise<{status:number, contentType:string, data?:Order, problem?:object}>} */
    async getOrder(orderId) {
      const response = await fetch(baseUrl + '/orders/' + encodeURIComponent(orderId), {
        headers: { 'x-correlation-id': correlationId }
      });
      const contentType = response.headers.get('content-type') || '';
      const body = await response.json();
      assertExchange(validationSpec, { method: 'GET', pathTemplate: '/orders/{orderId}', status: response.status, contentType, body });
      if (!response.ok) return { status: response.status, contentType, problem: body };
      return { status: response.status, contentType, data: { ...body, status: normalizeStatus(body.status) } };
    }
  };
}
`;

export async function generateClient() {
  const specUrl = new URL('./orders-data.openapi.json', import.meta.url);
  const spec = JSON.parse(await readFile(specUrl, 'utf8'));
  if (!spec.paths?.['/orders/{orderId}']?.get?.operationId) throw new Error('Source contract does not define getOrder.');
  const outputUrl = new URL('./output/orders-data-client.mjs', import.meta.url);
  await mkdir(new URL('./output/', import.meta.url), { recursive: true });
  await writeFile(outputUrl, source, 'utf8');
  return fileURLToPath(outputUrl);
}

if (process.argv[1] && fileURLToPath(import.meta.url) === fileURLToPath(new URL(`file:///${process.argv[1].replace(/\\/g, '/')}`))) {
  console.log(await generateClient());
}
