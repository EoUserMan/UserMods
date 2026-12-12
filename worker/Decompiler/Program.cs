using System.Diagnostics;
using System.IO.Compression;
using System.Security.Cryptography;

var builder = WebApplication.CreateBuilder(args);
builder.WebHost.ConfigureKestrel(options => options.Limits.MaxRequestBodySize = 34 * 1024 * 1024);
var app = builder.Build();

const long MaxDllBytes = 32L * 1024 * 1024;
var workerToken = Environment.GetEnvironmentVariable("DECOMPILER_WORKER_TOKEN");
var ilspy = Environment.GetEnvironmentVariable("ILSPYCMD_PATH") ?? "/root/.dotnet/tools/ilspycmd";

app.MapGet("/health", () => Results.Ok(new { status = "ok", service = "usermods-decompiler", decompiler = "ILSpyCmd" }));

app.MapPost("/v1/decompile", async (HttpRequest request, CancellationToken requestAborted) =>
{
    if (string.IsNullOrWhiteSpace(workerToken))
        return Results.Problem("Worker authentication is not configured.", statusCode: 503);

    var suppliedToken = request.Headers["X-Worker-Token"].ToString();
    var suppliedTokenBytes = System.Text.Encoding.UTF8.GetBytes(suppliedToken);
    var expectedTokenBytes = System.Text.Encoding.UTF8.GetBytes(workerToken);
    if (suppliedTokenBytes.Length != expectedTokenBytes.Length ||
        !CryptographicOperations.FixedTimeEquals(suppliedTokenBytes, expectedTokenBytes))
        return Results.Unauthorized();

    if (!request.HasFormContentType)
        return Results.BadRequest(new { error = "Expected multipart/form-data with a file field named 'dll'." });

    IFormCollection form;
    try { form = await request.ReadFormAsync(requestAborted); }
    catch { return Results.BadRequest(new { error = "Invalid multipart upload." }); }

    var file = form.Files.GetFile("dll");
    if (file is null || file.Length == 0)
        return Results.BadRequest(new { error = "DLL file is missing or empty." });
    if (file.Length > MaxDllBytes)
        return Results.BadRequest(new { error = "DLL exceeds the 32 MB limit." });

    var jobDir = Path.Combine(Path.GetTempPath(), "usermods-" + Guid.NewGuid().ToString("N"));
    var inputPath = Path.Combine(jobDir, "input.dll");
    var outputDir = Path.Combine(jobDir, "decompiled");
    Directory.CreateDirectory(jobDir);

    try
    {
        await using (var input = File.Create(inputPath))
            await file.CopyToAsync(input, requestAborted);

        // Validate the PE signature only. Never load or execute the uploaded assembly.
        await using (var stream = File.OpenRead(inputPath))
        {
            var header = new byte[2];
            if (await stream.ReadAsync(header, requestAborted) != 2 || header[0] != (byte)'M' || header[1] != (byte)'Z')
                return Results.BadRequest(new { error = "The uploaded file is not a valid PE/DLL file (MZ signature missing)." });
        }

        Directory.CreateDirectory(outputDir);
        var start = new ProcessStartInfo
        {
            FileName = ilspy,
            WorkingDirectory = jobDir,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            UseShellExecute = false,
            CreateNoWindow = true
        };
        start.ArgumentList.Add("-p");
        start.ArgumentList.Add("-o");
        start.ArgumentList.Add(outputDir);
        start.ArgumentList.Add(inputPath);

        using var process = new Process { StartInfo = start };
        process.Start();
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(requestAborted);
        timeout.CancelAfter(TimeSpan.FromMinutes(2));
        var stdoutTask = process.StandardOutput.ReadToEndAsync(timeout.Token);
        var stderrTask = process.StandardError.ReadToEndAsync(timeout.Token);
        try { await process.WaitForExitAsync(timeout.Token); }
        catch (OperationCanceledException)
        {
            try { process.Kill(entireProcessTree: true); } catch { }
            return Results.Problem("Decompilation timed out or was cancelled.", statusCode: 408);
        }

        var stderr = await stderrTask;
        _ = await stdoutTask;
        if (process.ExitCode != 0)
            return Results.Problem("ILSpy could not decompile this DLL: " + Limit(stderr, 3000), statusCode: 422);

        var csproj = Directory.EnumerateFiles(outputDir, "*.csproj", SearchOption.AllDirectories).FirstOrDefault();
        var sourceFiles = Directory.EnumerateFiles(outputDir, "*.cs", SearchOption.AllDirectories).ToArray();
        if (csproj is null || sourceFiles.Length == 0)
            return Results.Problem("ILSpy finished but did not produce a C# project.", statusCode: 422);

        var zipPath = Path.Combine(jobDir, "decompiled-source.zip");
        ZipFile.CreateFromDirectory(outputDir, zipPath);
        var bytes = await File.ReadAllBytesAsync(zipPath, requestAborted);
        return Results.File(bytes, "application/zip", "decompiled-source.zip");
    }
    catch (OperationCanceledException) { return Results.Problem("Request cancelled.", statusCode: 408); }
    catch (Exception ex) { return Results.Problem("Decompiler worker error: " + Limit(ex.Message, 1000), statusCode: 500); }
    finally
    {
        try { Directory.Delete(jobDir, recursive: true); } catch { }
    }
});

app.Run();

static string Limit(string value, int max) => value.Length <= max ? value : value[..max];
