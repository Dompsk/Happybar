using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;

namespace Happybar.Windows.Services;

/// <summary>
/// Watches the Downloads known folder and publishes the latest
/// 10 images + latest 15 other files (same caps as macOS).
/// Re-resolves the Downloads folder on every rescan.
/// </summary>
public sealed class DownloadsMonitor : IDisposable
{
    private static readonly HashSet<string> ImageExtensions = new(StringComparer.OrdinalIgnoreCase)
        { ".png", ".jpg", ".jpeg", ".gif", ".heic", ".heif", ".webp", ".tif", ".tiff", ".bmp", ".raw" };

    private static readonly HashSet<string> VideoExtensions = new(StringComparer.OrdinalIgnoreCase)
        { ".mov", ".mp4", ".m4v", ".avi", ".mkv", ".webm" };

    private FileSystemWatcher? _watcher;
    private readonly Timer _debounce;
    private readonly Timer _fallback;
    private string _watchedFolder = "";

    public IReadOnlyList<FileItem> RecentImages { get; private set; } = Array.Empty<FileItem>();
    public IReadOnlyList<FileItem> RecentFiles { get; private set; } = Array.Empty<FileItem>();
    public string? LastError { get; private set; }

    public event EventHandler? Changed;

    public DownloadsMonitor()
    {
        _debounce = new Timer(_ => Rescan(), null, Timeout.Infinite, Timeout.Infinite);
        Rescan();
        _fallback = new Timer(_ => Rescan(), null, TimeSpan.FromSeconds(30), TimeSpan.FromSeconds(30));
    }

    public void Rescan()
    {
        string folder = KnownFolders.Downloads;
        if (folder != _watchedFolder)
        {
            _watchedFolder = folder;
            RebuildWatcher(folder);
        }

        var images = new List<FileItem>();
        var files = new List<FileItem>();
        string? error = null;
        try
        {
            var infos = new DirectoryInfo(folder).EnumerateFiles()
                .OrderByDescending(f => f.LastWriteTime)
                .ToList();
            foreach (var info in infos)
            {
                string ext = info.Extension;
                bool isImage = ImageExtensions.Contains(ext);
                bool isVideo = VideoExtensions.Contains(ext);
                var item = FileItem.FromFile(info, isImage, isVideo);
                if (isImage)
                {
                    if (images.Count < 10) images.Add(item);
                }
                else if (files.Count < 15)
                {
                    files.Add(item);
                }
                if (images.Count >= 10 && files.Count >= 15) break;
            }
        }
        catch (Exception ex)
        {
            error = $"Could not read Downloads folder: {ex.Message}";
        }

        LastError = error;
        bool changed = !Same(RecentImages, images) || !Same(RecentFiles, files);
        RecentImages = images;
        RecentFiles = files;
        if (changed) Changed?.Invoke(this, EventArgs.Empty);
    }

    private static bool Same(IReadOnlyList<FileItem> a, IReadOnlyList<FileItem> b) =>
        a.Count == b.Count && a.Zip(b).All(pair => pair.First.FullPath == pair.Second.FullPath && pair.First.Modified == pair.Second.Modified);

    private void RebuildWatcher(string folder)
    {
        _watcher?.Dispose();
        _watcher = null;
        try
        {
            if (!Directory.Exists(folder)) return;
            _watcher = new FileSystemWatcher(folder)
            {
                NotifyFilter = NotifyFilters.LastWrite | NotifyFilters.FileName | NotifyFilters.Size,
                IncludeSubdirectories = false
            };
            _watcher.Created += (_, _) => ScheduleRescan();
            _watcher.Changed += (_, _) => ScheduleRescan();
            _watcher.Deleted += (_, _) => ScheduleRescan();
            _watcher.Renamed += (_, _) => ScheduleRescan();
            _watcher.EnableRaisingEvents = true;
        }
        catch
        {
            // Folder unavailable right now; 30s fallback will retry.
        }
    }

    private void ScheduleRescan() => _debounce.Change(250, Timeout.Infinite);

    public void Dispose()
    {
        _debounce.Dispose();
        _fallback.Dispose();
        _watcher?.Dispose();
    }
}
