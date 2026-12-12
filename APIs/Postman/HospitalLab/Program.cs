using Hospital_CRUD_API1.Models;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;

var builder = WebApplication.CreateBuilder(args);
builder.WebHost.UseUrls("http://127.0.0.1:5187");
var connectionString = $"Data Source=lab-{Guid.NewGuid():N};Mode=Memory;Cache=Shared";
await using var keepAlive = new SqliteConnection(connectionString);
await keepAlive.OpenAsync();
builder.Services.AddDbContext<HospitalContext>(options => options.UseSqlite(connectionString));
builder.Services.AddControllers();
builder.Services.AddSwaggerGen();
var app = builder.Build();
using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<HospitalContext>();
    await db.Database.EnsureCreatedAsync();
}
app.UseSwagger();
app.UseSwaggerUI();
// Practice Postman's API Key tab with a public fixture value, never a Postman account key.
app.Use(async (context, next) =>
{
    if (context.Request.Path.StartsWithSegments("/api") &&
        context.Request.Headers["X-Lab-Key"] != "fixture-only")
    {
        context.Response.StatusCode = StatusCodes.Status401Unauthorized;
        return;
    }
    await next();
});
app.MapGet("/lab", () => new { lab = "hospital-sqlite-v1" });
app.MapControllers();
await app.RunAsync();

// Entry point for WebApplicationFactory. Standalone hosting stays unchanged.
public partial class Program { }
