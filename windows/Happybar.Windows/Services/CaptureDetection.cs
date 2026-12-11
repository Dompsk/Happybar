using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

namespace Happybar.Windows.Services;

/// <summary>
/// Pure detection rules, mirroring the macOS HappybarCore ScreenshotDetection:
/// screenshot names are localised ("Screenshot …", "Screen Shot …",
/// Thai "ภาพถ่ายหน้าจอ …") with image extensions; recordings are
/// "Screen Recording …" / Thai "การบันทึกหน้าจอ …" with video extensions.
/// </summary>
public static class CaptureDetection
{
    public const int ScreenshotLimit = 15;
    public const int RecordingLimit = 2;

    private static readonly string[] ScreenshotPrefixes =
    {
        "screenshot", "screen shot", "screen capture",
        "ภาพถ่ายหน้าจอ", "ภาพหน้าจอ", "แคปหน้าจอ"
    };

    private static readonly string[] RecordingPrefixes =
    {
        "screen recording", "การบันทึกหน้าจอ", "บันทึกหน้าจอ", "บันทึกวิดีโอหน้าจอ"
    };

    private static readonly HashSet<string> ImageExtensions = new(StringComparer.OrdinalIgnoreCase)
        { ".png", ".jpg", ".jpeg", ".gif", ".tif", ".tiff", ".bmp", ".webp" };

    private static readonly HashSet<string> VideoExtensions = new(StringComparer.OrdinalIgnoreCase)
        { ".mov", ".mp4", ".m4v" };

    public static bool IsScreenshot(string path)
    {
        if (!ImageExtensions.Contains(Path.GetExtension(path))) return false;
        string name = Path.GetFileName(path).ToLowerInvariant();
        return ScreenshotPrefixes.Any(p => name.StartsWith(p, StringComparison.Ordinal));
    }

    public static bool IsScreenRecording(string path)
    {
        if (!VideoExtensions.Contains(Path.GetExtension(path))) return false;
        string name = Path.GetFileName(path).ToLowerInvariant();
        return RecordingPrefixes.Any(p => name.StartsWith(p, StringComparison.Ordinal));
    }

    public static IReadOnlyList<FileItem> LatestScreenshots(IEnumerable<FileItem> items, int limit = ScreenshotLimit) =>
        items.Where(i => IsScreenshot(i.FullPath))
             .OrderByDescending(i => i.Modified)
             .Take(Math.Max(0, limit))
             .ToList();

    public static IReadOnlyList<FileItem> LatestRecordings(IEnumerable<FileItem> items, int limit = RecordingLimit) =>
        items.Where(i => IsScreenRecording(i.FullPath))
             .OrderByDescending(i => i.Modified)
             .Take(Math.Max(0, limit))
             .ToList();
}
