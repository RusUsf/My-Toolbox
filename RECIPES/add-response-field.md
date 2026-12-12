# Add a field to a Data API response

**Question** Can the order page show a friendly name without disrupting existing clients?

Practice with the [local JSON comparison](../FUNDAMENTALS/README.md), the [OIDC and gateway allowlist lab](../APIs/Gateway/README.md), and the [standalone Playwright lab](../UI/Playwright/README.md). The gateway lab proves that `/v1/orders/order-7` can silently strip `displayName` while `/v2/orders/order-7` exposes it and still hides `internalCost`. The browser lab serves pages under /orders and JSON under /api/orders and verifies the heading, null fallback and failure states. Adapt the examples to your application and keep workplace evidence in the approved project workspace.

## 1. Agree on observable behavior

For GET /orders/order-7, the front end needs displayName. In this example the response always includes the key. A missing name serializes as null and the page falls back to the ID. Confirm nullability, visibility rules, naming and fallback with the consumer before coding.

| Observation | Before | Target |
| --- | --- | --- |
| Response | `{"id":"order-7","status":"ready"}` | `{"id":"order-7","status":"ready","displayName":"Sample order"}` |
| Heading | order-7 | Sample order |
| Unnamed order | order-8 | order-8 |

## 2. Capture the baseline

Copy the [change record](../TEMPLATES/change.md). Record commit, deployed build, flag state, UTC time, environment, fixture revision and role. Hold inputs constant across runs. Use separate before and after folders.

- Capture the browser request and heading, then repeat the same GET through the gateway. Save sanitized status, content type, trace ID, body and screenshot. Check [request logs](../OBSERVABILITY/Request-Logs/README.md).
- Export the current OpenAPI document. Locate the operation, response schema, required keys and nullable fields. Inspect the generated client and any gateway response allowlist.
- Follow the query through endpoint, CQRS handler, projection and source. Record where the value originates and whether another team must supply it.
- Run the current suite and record pre-existing failures. A useful starting point from the application checkout is `git grep -n -i -e displayName -e OrderResponse`. Include other repositories and owners in the impact review.

## 3. Red, green, refactor

Write a failing C# handler test for the mapped value and a separate integration test for the serialized response. Example inside an xUnit test with a seeded HttpClient named client:

```csharp
using var response = await client.GetAsync("/orders/order-7");
Assert.Equal(System.Net.HttpStatusCode.OK, response.StatusCode);
using var doc = System.Text.Json.JsonDocument.Parse(await response.Content.ReadAsStringAsync());
var order = doc.RootElement;
Assert.Equal("order-7", order.GetProperty("id").GetString());
Assert.Equal("ready", order.GetProperty("status").GetString());
Assert.True(order.TryGetProperty("displayName", out var name), "Missing displayName");
Assert.Equal("Sample order", name.GetString());
```

Run `dotnet test --filter FullyQualifiedName~OrderResponse` in the test project with matching test names. Verify a nonzero test count and the expected missing-field failure. A build or fixture failure does not establish red. Make the smallest projection, DTO and serialization changes needed. Rerun the same test, refactor, then run the full solution suite with `dotnet test` from its directory. Cover null, old fields, missing order and role restrictions.

## 4. Verify each boundary independently

| Surface | Reproduce | Evidence |
| --- | --- | --- |
| OpenAPI and Swagger UI | Diff the exported response schemas. Use Try it out for the same fixture and check the selected server | Published schema and actual wire output agree on name, type, presence and null |
| API and Postman | Repeat the gateway GET in Postman and run the saved collection with `postman collection run ./orders.postman_collection.json` in the configured checkout | Status, old values, new value and null case. Record assertion counts |
| Browser and Playwright | Run the configured project's order tests against the real test API. Check that no mock supplied the result | Heading, unchanged status, fallback, screenshot and test report |
| Observability | Compare matching trace IDs within each run and compare timings and errors across runs | Confirm route and build. Use repeated measurements for performance conclusions |

Postman post-response example for order-7:

```javascript
pm.test("Order label and existing fields", () => {
  pm.response.to.have.status(200);
  pm.expect(pm.response.json()).to.include({
    id: "order-7", status: "ready", displayName: "Sample order"
  });
});
```

Playwright TypeScript example in a test with a configured base URL:

```typescript
await page.goto('/orders/order-7');
await expect(page.getByRole('heading', { name: 'Sample order', exact: true })).toBeVisible();
await page.goto('/orders/order-8');
await expect(page.getByRole('heading', { name: 'order-8', exact: true })).toBeVisible();
```

## 5. Decide whether consumers can upgrade independently

- **Upstream** — confirm the source permits exposure and handles absent values. Check whether the projection adds extra queries or changes existing rows.
- **Gateway** — compare direct and routed responses. Check transformations, cache freshness and field filtering.
- **Downstream** — run the old client against the new payload. Strict deserializers and closed schemas can reject extra keys. Run the new UI against the old payload to exercise staggered deployment. Check generated SDKs, exports and snapshots.
- **Release** — test both flag states if applicable. Record uncovered clients, owners and rollout or rollback action. A passing UI test covers only that client.

## 6. Report the result

Illustrative stakeholder update assuming the named checks passed:

> The order page now shows “Sample order” where it previously showed “order-7”. Unnamed orders still show their ID. API and browser checks passed. The export client remains untested, so its owner will verify compatibility before rollout.

Link the completed evidence record separately. Replace every claim with observed results.
