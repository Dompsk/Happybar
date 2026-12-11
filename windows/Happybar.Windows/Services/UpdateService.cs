using System;
using System.Linq;
using System.Net.Http;
using System.Threading.Tasks;

namespace Happybar.Windows.Services;

/// <summary>
/// Update check mirroring the macOS app: read the raw VERSION file from
/// GitHub main (low rate-limit risk), compare semantically with the
/// running version, HEAD-verify the Windows release zip exists, then
/// download it to the temp folder for the user to extract/run.
/// (Silent self-install swap like macOS is not done yet — the Windows
/// asset is a portable publish folder, see windows/publish-release.ps1.)
/// </summary>
public sealed class UpdateService
{
    public const string CurrentVersion = "0.2.0";
    private const string VersionUrl = "https://raw.githubusercontent.com/Dompsk/Happybar/main/VERSION";

    public static string AssetFileName(string version) => $"Happybar-Windows-{version}.zip";

    public static string AssetUrl(string version) =>
        $"https://github.com/Dompsk/Happybar/releases/download/v{version}/{AssetFileName(version)}";

    /// <returns>True only on an explicit 200 from the release asset.</returns>
    public async Task<bool> AssetExistsAsync(string version)
    {
        try
        {
            using var client = new HttpClient { Timeout = TimeSpan.FromSeconds(10) };
            using var request = new HttpRequestMessage(HttpMethod.Head, AssetUrl(version));
            using var response = await client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead);
            return (int)response.StatusCode == 200;
        }
        catch
        {
            return false;
        }
    }

    /// <returns>Local path of the downloaded zip, or null on failure.</returns>
    public async Task<string?> DownloadZipAsync(string version)
    {
        try
        {
            using var client = new HttpClient { Timeout = TimeSpan.FromMinutes(3) };
            byte[] bytes = await client.GetByteArrayAsync(AssetUrl(version));
            string path = System.IO.Path.Combine(
                System.IO.Path.GetTempPath(), AssetFileName(version));
            await System.IO.File.WriteAllBytesAsync(path, bytes);
            return path;
        }
        catch
        {
            return null;
        }
    }

    public async Task<string?> GetLatestVersionAsync()
    {
        using var client = new HttpClient { Timeout = TimeSpan.FromSeconds(8) };
        var text = await client.GetStringAsync(VersionUrl);
        var cleaned = text.Trim().TrimStart('v', 'V');
        return string.IsNullOrWhiteSpace(cleaned) ? null : cleaned;
    }

    public static bool IsNewer(string candidate, string current)
    {
        static int[] Parse(string v) =>
            v.Split('.', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
             .Select(part => int.TryParse(part, out var n) ? n : 0)
             .ToArray();

        var a = Parse(candidate);
        var b = Parse(current);
        for (int i = 0; i < Math.Max(a.Length, b.Length); i++)
        {
            int av = i < a.Length ? a[i] : 0;
            int bv = i < b.Length ? b[i] : 0;
            if (av != bv) return av > bv;
        }
        return false;
    }
}
