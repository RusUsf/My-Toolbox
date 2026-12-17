const methods = ['get', 'put', 'post', 'delete', 'patch', 'head', 'options'];

function resolve(spec, value) {
  if (!value?.$ref) return value;
  if (!value.$ref.startsWith('#/')) throw new Error(`Only local $ref values are supported: ${value.$ref}`);
  return value.$ref.slice(2).split('/').reduce((node, key) => node?.[key.replace(/~1/g, '/').replace(/~0/g, '~')], spec);
}

function schemaType(schema) {
  const types = Array.isArray(schema?.type) ? schema.type : [schema?.type];
  return types.filter(Boolean).filter(type => type !== 'null').sort().join('|');
}

function nullable(schema) {
  return schema?.nullable === true || (Array.isArray(schema?.type) && schema.type.includes('null'));
}

function operationEntries(spec) {
  return Object.entries(spec.paths || {}).flatMap(([path, item]) => methods
    .filter(method => item?.[method]).map(method => ({ path, method, operation: item[method], item })));
}

export function lintSpec(spec) {
  const issues = [];
  const add = (ruleId, location, message) => issues.push({ ruleId, location, message });
  if (!['3.0.3', '3.1.0'].includes(spec?.openapi)) add('OAS_VERSION', 'openapi', 'Use OpenAPI 3.0.3 or 3.1.0.');
  for (const { path, method, operation } of operationEntries(spec)) {
    const at = `paths.${path}.${method}`;
    if (!operation.operationId) add('OPERATION_ID', at, 'Every operation must declare operationId.');
    for (const code of ['400', '404', '500']) {
      const response = resolve(spec, operation.responses?.[code]);
      const media = response?.content?.['application/problem+json'];
      if (!media) add('PROBLEM_MEDIA_TYPE', `${at}.responses.${code}`, 'Response must use application/problem+json.');
      else {
        const schema = resolve(spec, media.schema);
        const required = schema?.required || [];
        for (const key of ['type', 'title', 'status', 'detail', 'traceId']) {
          if (!schema?.properties?.[key] || !required.includes(key)) add('RFC9457_PROBLEM_DETAILS', `${at}.responses.${code}`, `ProblemDetails must require ${key}.`);
        }
      }
    }
  }
  const visit = (raw, location, seen = new Set()) => {
    const schema = resolve(spec, raw);
    if (!schema || seen.has(schema)) return;
    seen.add(schema);
    const types = Array.isArray(schema.type) ? schema.type : [schema.type];
    if (types.includes('object')) {
      if (!schema.properties || typeof schema.properties !== 'object') add('OBJECT_PROPERTIES', location, 'Object schemas must declare properties.');
      if (!Array.isArray(schema.required)) add('OBJECT_REQUIRED', location, 'Object schemas must declare required, including an empty array when appropriate.');
      if (typeof schema.additionalProperties !== 'boolean') add('OBJECT_ADDITIONAL_PROPERTIES', location, 'Object schemas must declare a boolean additionalProperties policy.');
      for (const [name, child] of Object.entries(schema.properties || {})) visit(child, `${location}.properties.${name}`, new Set(seen));
    }
    if (types.includes('array')) visit(schema.items, `${location}.items`, new Set(seen));
  };
  for (const [name, schema] of Object.entries(spec?.components?.schemas || {})) visit(schema, `components.schemas.${name}`);
  return issues;
}

function responseSchemas(spec, operation) {
  return Object.entries(operation.responses || {}).flatMap(([status, raw]) => {
    const response = resolve(spec, raw);
    return Object.entries(response?.content || {}).map(([media, entry]) => ({ status, media, schema: resolve(spec, entry.schema) }));
  });
}

function requestParameters(spec, item, operation) {
  return [...(item.parameters || []), ...(operation.parameters || [])].map(raw => resolve(spec, raw));
}

function compareSchema(baseSpec, nextSpec, baseRaw, nextRaw, location, direction, result) {
  const base = resolve(baseSpec, baseRaw); const next = resolve(nextSpec, nextRaw);
  if (!base || !next) return;
  if (schemaType(base) !== schemaType(next)) result.breaking.push(`${location}: incompatible type ${schemaType(base)} -> ${schemaType(next)}`);
  if (direction === 'response' && !nullable(base) && nullable(next)) result.breaking.push(`${location}: response became nullable`);
  const beforeEnum = base.enum || []; const afterEnum = next.enum || [];
  if (direction === 'request') for (const value of beforeEnum) if (!afterEnum.includes(value)) result.breaking.push(`${location}: removed request enum value ${JSON.stringify(value)}`);
  if (direction === 'response') {
    const added = afterEnum.filter(value => !beforeEnum.includes(value));
    if (added.length) {
      if (base['x-open-enum-tolerant'] === true) result.additive.push(`${location}: response enum expanded (${added.join(', ')}) with open-enum tolerance`);
      else result.breaking.push(`${location}: response enum expanded without open-enum tolerance (${added.join(', ')})`);
    }
  }
  if (schemaType(base) === 'object' && schemaType(next) === 'object') {
    const baseRequired = base.required || []; const nextRequired = next.required || [];
    for (const [name, child] of Object.entries(base.properties || {})) {
      if (!next.properties?.[name]) {
        if (direction === 'response' && baseRequired.includes(name)) result.breaking.push(`${location}.${name}: removed required response property`);
        else if (direction === 'request') result.breaking.push(`${location}.${name}: removed request property`);
        continue;
      }
      compareSchema(baseSpec, nextSpec, child, next.properties[name], `${location}.${name}`, direction, result);
    }
    for (const [name] of Object.entries(next.properties || {})) if (!base.properties?.[name]) {
      if (direction === 'request' && nextRequired.includes(name)) result.breaking.push(`${location}.${name}: added required request property`);
      else result.additive.push(`${location}.${name}: added ${nextRequired.includes(name) ? 'required response' : 'optional'} property`);
    }
  }
}

export function diffSpecs(baseSpec, nextSpec) {
  const result = { breaking: [], additive: [] };
  for (const { path, method, operation, item } of operationEntries(baseSpec)) {
    const nextItem = nextSpec.paths?.[path]; const nextOperation = nextItem?.[method];
    if (!nextOperation) { result.breaking.push(`${method.toUpperCase()} ${path}: removed operation`); continue; }
    const oldParams = requestParameters(baseSpec, item, operation);
    const newParams = requestParameters(nextSpec, nextItem, nextOperation);
    for (const parameter of oldParams) {
      const next = newParams.find(candidate => candidate.name === parameter.name && candidate.in === parameter.in);
      if (!next) result.breaking.push(`${method.toUpperCase()} ${path}: removed request parameter ${parameter.in}.${parameter.name}`);
      else {
        if (!parameter.required && next.required) result.breaking.push(`${method.toUpperCase()} ${path}: request parameter ${parameter.in}.${parameter.name} became required`);
        compareSchema(baseSpec, nextSpec, parameter.schema, next.schema, `${method.toUpperCase()} ${path} parameter ${parameter.name}`, 'request', result);
      }
    }
    for (const parameter of newParams) if (parameter.required && !oldParams.some(candidate => candidate.name === parameter.name && candidate.in === parameter.in)) {
      result.breaking.push(`${method.toUpperCase()} ${path}: added required request parameter ${parameter.in}.${parameter.name}`);
    }
    const oldBody = operation.requestBody ? resolve(baseSpec, operation.requestBody) : undefined;
    const newBody = nextOperation.requestBody ? resolve(nextSpec, nextOperation.requestBody) : undefined;
    if (oldBody && !newBody) result.breaking.push(`${method.toUpperCase()} ${path}: removed request body`);
    if (!oldBody && newBody?.required) result.breaking.push(`${method.toUpperCase()} ${path}: added required request body`);
    if (oldBody && newBody) {
      if (!oldBody.required && newBody.required) result.breaking.push(`${method.toUpperCase()} ${path}: request body became required`);
      for (const [media, entry] of Object.entries(oldBody.content || {})) {
        const nextEntry = newBody.content?.[media];
        if (!nextEntry) result.breaking.push(`${method.toUpperCase()} ${path}: removed request media type ${media}`);
        else compareSchema(baseSpec, nextSpec, entry.schema, nextEntry.schema, `${method.toUpperCase()} ${path} request ${media}`, 'request', result);
      }
    }
    const oldResponses = responseSchemas(baseSpec, operation);
    const newResponses = responseSchemas(nextSpec, nextOperation);
    for (const old of oldResponses) {
      const next = newResponses.find(candidate => candidate.status === old.status && candidate.media === old.media);
      if (!next) result.breaking.push(`${method.toUpperCase()} ${path}: removed response ${old.status} ${old.media}`);
      else compareSchema(baseSpec, nextSpec, old.schema, next.schema, `${method.toUpperCase()} ${path} response ${old.status}`, 'response', result);
    }
  }
  for (const { path, method } of operationEntries(nextSpec)) if (!baseSpec.paths?.[path]?.[method]) result.additive.push(`${method.toUpperCase()} ${path}: added operation`);
  return result;
}

function validateValue(spec, rawSchema, value, location, errors) {
  const schema = resolve(spec, rawSchema);
  if (!schema) { errors.push(`${location}: missing schema`); return; }
  if (value === null) { if (!nullable(schema)) errors.push(`${location}: null is not allowed`); return; }
  const type = schemaType(schema);
  const valid = type === 'object' ? value && typeof value === 'object' && !Array.isArray(value)
    : type === 'array' ? Array.isArray(value) : type === 'integer' ? Number.isInteger(value)
      : type === 'number' ? typeof value === 'number' && Number.isFinite(value)
        : type === 'boolean' ? typeof value === 'boolean' : type === 'string' ? typeof value === 'string' : true;
  if (!valid) { errors.push(`${location}: expected ${type}, received ${Array.isArray(value) ? 'array' : typeof value}`); return; }
  if (schema.enum && !schema.enum.includes(value)) errors.push(`${location}: value ${JSON.stringify(value)} is outside enum`);
  if (type === 'object') {
    for (const key of schema.required || []) if (!Object.hasOwn(value, key)) errors.push(`${location}.${key}: required key is missing`);
    if (schema.additionalProperties === false) for (const key of Object.keys(value)) if (!schema.properties?.[key]) errors.push(`${location}.${key}: additional property is not allowed`);
    for (const [key, child] of Object.entries(schema.properties || {})) if (Object.hasOwn(value, key)) validateValue(spec, child, value[key], `${location}.${key}`, errors);
  }
  if (type === 'array') value.forEach((item, index) => validateValue(spec, schema.items, item, `${location}[${index}]`, errors));
}

export function validateExchange(spec, { method, pathTemplate, status, contentType, body }) {
  const operation = spec.paths?.[pathTemplate]?.[String(method).toLowerCase()];
  if (!operation) return { valid: false, errors: [`${method} ${pathTemplate}: operation is not documented`] };
  const response = resolve(spec, operation.responses?.[String(status)] || operation.responses?.default);
  if (!response) return { valid: false, errors: [`HTTP ${status}: status is not documented`] };
  const mediaType = String(contentType || '').split(';')[0].trim().toLowerCase();
  const media = response.content?.[mediaType];
  if (!media) return { valid: false, errors: [`Content-Type ${mediaType || '(missing)'} is not documented for HTTP ${status}`] };
  const errors = [];
  validateValue(spec, media.schema, body, '$', errors);
  return { valid: errors.length === 0, errors };
}

export function assertExchange(spec, exchange) {
  const result = validateExchange(spec, exchange);
  if (!result.valid) throw new Error(`OpenAPI contract violation: ${result.errors.join('; ')}`);
  return exchange.body;
}
