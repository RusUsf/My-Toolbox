import { mkdir, writeFile } from 'node:fs/promises';
import assert from 'node:assert/strict';

const base = 'http://127.0.0.1:5187';
async function read(path) {
  const response = await fetch(base + path, { redirect: 'error', signal: AbortSignal.timeout(5000) });
  assert.equal(response.status, 200, path);
  return response.json();
}
assert.equal((await read('/lab')).lab, 'hospital-sqlite-v1');
const spec = await read('/swagger/v1/swagger.json');
const event = (listen, ...exec) => ({ listen, script: { type: 'text/javascript', exec } });
const schema = {
  type: 'object', required: ['id', 'name', 'treatments'],
  properties: { id: { type: 'integer', minimum: 1 }, name: { type: 'string' }, treatments: { type: 'array' } }
};
for (const key of schema.required) {
  assert.equal(spec.components.schemas.Doctor.properties[key].type, schema.properties[key].type);
}
function step(name, method, route, status, checks = [], body) {
  if (route !== '/lab') assert.ok(spec.paths[route]?.[method.toLowerCase()], method + ' ' + route);
  const request = { method, url: '{{baseUrl}}' + route.replace('{id}', '{{createdId}}') };
  if (body) {
    request.header = [{ key: 'Content-Type', value: 'application/json' }];
    request.body = { mode: 'raw', raw: JSON.stringify(body, null, 2) };
  }
  return { name, request, event: [event('test',
    'pm.test("HTTP ' + status + '", () => pm.response.to.have.status(' + status + '));', ...checks)] };
}
const doctor = '/api/Doctor';
const byId = doctor + '/{id}';
const denied = step('Missing lab key', 'GET', doctor, 401);
denied.request.auth = { type: 'noauth' };
const lists = Object.keys(spec.paths).filter(p => /^\/api\/\w+$/.test(p)).sort();
assert.equal(lists.length, 6);
const validate = 'pm.test("Doctor shape", () => pm.response.to.have.jsonSchema(' + JSON.stringify(schema) + '));';
const collection = {
  variable: [
    { key: 'baseUrl', value: base, type: 'string' },
    { key: 'labKey', value: 'fixture-only', type: 'string' }
  ],
  info: {
    name: 'Hospital | Local regression',
    schema: 'https://schema.getpostman.com/json/collection/v2.1.0/collection.json',
    description: [
      '## Run locally in Postman desktop',
      'Start the API from Automation_Tools with `dotnet run --project APIs/Postman/HospitalLab`.',
      'Select **Hospital | Loopback** or **No environment**. Run all three folders in order, once.',
      'Expect **14 requests and 26 passing assertions**. The 401 and final 404 are intentional.',
      'The Runner carries a new doctor ID between requests, checks the update, then removes that row.',
      'The fixture-only header is public sample data. Never use your Postman account key here.'
    ].join('\n\n')
  },
  auth: { type: 'apikey', apikey: [
    { key: 'key', value: 'X-Lab-Key', type: 'string' },
    { key: 'value', value: '{{labKey}}', type: 'string' },
    { key: 'in', value: 'header', type: 'string' }
  ] },
  event: [event('prerequest',
    'if (pm.variables.get("baseUrl") !== "' + base + '") { pm.execution.skipRequest(); }',
    'pm.variables.set("sampleName", pm.iterationData.get("labName") || "Sample Alpha");'
  )],
  item: [
    { name: '01 | Verify host and access',
      description: 'Check the loopback host. Compare the deliberate No Auth override with inherited API Key authorization in folder 02. A 401 here is expected.',
      item: [
      step('Check disposable host', 'GET', '/lab', 200, [
        'pm.variables.unset("createdId");',
        'pm.test("Lab host", () => pm.expect(pm.response.json().lab).to.equal("hospital-sqlite-v1"));'
      ]), denied
    ] },
    { name: '02 | Controller lists',
      description: 'These six GET requests come from the running Swagger document. An empty JSON array is a valid result for the disposable database.',
      item: lists.map(route =>
      step(route, 'GET', route, 200, ['pm.test("Array", () => pm.expect(pm.response.json()).to.be.an("array"));'])) },
    { name: '03 | Doctor lifecycle',
      description: 'Use Run in order. The Create post-response script stores createdId for this run only. Verify the Updated designation, then check the 404 after deletion.',
      item: [
      step('Create', 'POST', doctor, 201, [validate,
        'pm.test("Created name", () => pm.expect(pm.response.json().name).to.equal(pm.variables.get("sampleName")));',
        'if (pm.response.code === 201) pm.variables.set("createdId", pm.response.json().id);'
      ], { name: '{{sampleName}}' }),
      step('Read created', 'GET', byId, 200, [validate,
        'pm.test("Same record", () => pm.expect(pm.response.json().id).to.equal(pm.variables.get("createdId")));'
      ]),
      step('Update', 'PUT', byId, 204, [], { id: '{{createdId}}', name: '{{sampleName}}', designation: 'Updated' }),
      step('Verify update', 'GET', byId, 200, [
        'pm.test("Persisted update", () => pm.expect(pm.response.json().designation).to.equal("Updated"));'
      ]),
      step('Delete created record', 'DELETE', byId, 204),
      step('Confirm removal', 'GET', byId, 404, ['pm.variables.unset("createdId");'])
    ] }
  ]
};
const environment = { name: 'Hospital | Loopback', _postman_variable_scope: 'environment',
  values: collection.variable.map(({ key, value }) => ({ key, value, enabled: true })) };
await mkdir('output', { recursive: true });
for (const [name, value] of Object.entries({
  'hospital.openapi': spec, 'hospital.postman_collection': collection, 'hospital.postman_environment': environment
})) await writeFile('output/' + name + '.json', JSON.stringify(value, null, 2) + '\n');
console.log('Generated Hospital collection and environment from ' + Object.keys(spec.paths).length + ' Swagger paths.');
