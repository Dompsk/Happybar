using System;
using System.Collections.Generic;
using System.IO;

namespace Happybar.Windows.Services;

/// <summary>
/// Auto-detects where this machine's screenshots and screen recordings
/// actually live. Defaults (which the candidates cover):
/// - Screenshots (Win+PrtSc / Snipping Tool): Pictures\Screenshots
/// - Screen recordings (Game Bar Win+G / Snipping Tool): Videos\Captures
/// Because Pictures/Videos themselves are resolved through Known Folders,
/// OneDrive redirection and moved shell folders (e.g. D:\Pictures) are
/// followed automatically. Only existing folders are watched/listed.
/// </summary>
public static class CaptureFolderLocator
{
    public static IReadOnlyList<string> ScreenshotFolders => Existing(
        Path.Combine(KnownFolders.Pictures, "Screenshots"),
        Path.Combine(KnownFolders.Pictures, "Screen captures"),
        Path.Combine(KnownFolders.Desktop, "Screenshots"));

    public static IReadOnlyList<string> RecordingFolders => Existing(
        Path.Combine(KnownFolders.Videos, "Captures"),
        Path.Combine(KnownFolders.Videos, "Screen Recordings"),
        Path.Combine(KnownFolders.Videos, "Screen recordings"));

    /// <summary>All candidate folders (existing or not), for diagnostics/UI text.</summary>
    public static IReadOnlyList<string> AllScreenshotCandidates => new[]
    {
        Path.Combine(KnownFolders.Pictures, "Screenshots"),
        Path.Combine(KnownFolders.Pictures, "Screen captures"),
        Path.Combine(KnownFolders.Desktop, "Screenshots")
    };

    public static IReadOnlyList<string> AllRecordingCandidates => new[]
    {
        Path.Combine(KnownFolders.Videos, "Captures"),
        Path.Combine(KnownFolders.Videos, "Screen Recordings"),
        Path.Combine(KnownFolders.Videos, "Screen recordings")
    };

    private static IReadOnlyList<string> Existing(params string[] candidates)
    {
        var result = new List<string>();
        foreach (var candidate in candidates)
        {
            try
            {
                if (Directory.Exists(candidate) && !result.Contains(candidate))
                    result.Add(candidate);
            }
            catch
            {
                // Unreadable profile paths etc. — skip silently.
            }
        }
        return result;
    }
}
