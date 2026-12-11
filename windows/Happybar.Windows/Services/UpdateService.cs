using System;
using System.Linq;
using System.Net.Http;
using System.Threading.Tasks;

namespace Happybar.Windows.Services;

/// <summary>
/// Update check mirroring the macOS app: read the raw VERSION file from
/// GitHub main (low rate-limit risk), compare semantically with the
/// running version, and only then offer the matching GitHub Release.
/// TODO: HEAD-verify the release zip exists before prompting (parity
/// with the macOS "Update Coming Soon" guard), then download/install.
/// </summary>
public sealed class UpdateService
{
    public const string CurrentVersion = "0.1.0";
    private const string VersionUrl = "https://raw.githubusercontent.com/Dompsk/Happybar/main/VERSION";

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
