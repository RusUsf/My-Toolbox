using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using Xunit;

// xUnit constructs a new test class per case. Every factory starts its own SQLite host.
public sealed class DoctorTests : IAsyncLifetime
{
    private const string Route = "/api/Doctor";
    private readonly WebApplicationFactory<Program> factory = new();
    private HttpClient client = null!;
    private sealed record Doctor(int Id, string Name, string? Designation);

    public Task InitializeAsync()
    {
        client = factory.CreateClient(new() { AllowAutoRedirect = false });
        client.DefaultRequestHeaders.Add("X-Lab-Key", "fixture-only");
        return Task.CompletedTask;
    }

    public async Task DisposeAsync()
    {
        client?.Dispose();
        await factory.DisposeAsync();
    }

    [Fact]
    public async Task CreateReadUpdateDelete()
    {
        Assert.Empty((await client.GetFromJsonAsync<Doctor[]>(Route))!);
        using var created = await client.PostAsJsonAsync(Route, new { name = "Sample" });
        Assert.Equal(HttpStatusCode.Created, created.StatusCode);
        var doctor = await created.Content.ReadFromJsonAsync<Doctor>();
        Assert.NotNull(doctor);
        Assert.True(doctor.Id > 0);
        Assert.Equal("Sample", doctor.Name);
        var path = $"{Route}/{doctor.Id}";
        Assert.Equal(path, created.Headers.Location?.AbsolutePath);
        Assert.Equal(doctor, await client.GetFromJsonAsync<Doctor>(path));

        var updated = doctor with { Designation = "Updated" };
        using var put = await client.PutAsJsonAsync(path, updated);
        Assert.Equal(HttpStatusCode.NoContent, put.StatusCode);
        Assert.Equal(updated, await client.GetFromJsonAsync<Doctor>(path));
        using var deleted = await client.DeleteAsync(path);
        Assert.Equal(HttpStatusCode.NoContent, deleted.StatusCode);
        using var missing = await client.GetAsync(path);
        Assert.Equal(HttpStatusCode.NotFound, missing.StatusCode);
    }

    [Fact]
    public async Task MissingKeyReturns401()
    {
        client.DefaultRequestHeaders.Remove("X-Lab-Key");
        using var response = await client.GetAsync(Route);
        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task UnknownIdReturns404()
    {
        using var response = await client.GetAsync($"{Route}/999");
        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }

    [Fact]
    public async Task MissingNameReturns400WithoutSaving()
    {
        using var response = await client.PostAsJsonAsync(Route, new { designation = "Sample" });
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Empty((await client.GetFromJsonAsync<Doctor[]>(Route))!);
    }
}
