using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;

namespace Happybar.Windows.Services;

/// <summary>
/// Watches the auto-detected screenshot/recording folders and publishes
/// the latest 15 screenshots + latest 2 recordings. Re-resolves the
/// folders on every rescan, so changing the capture location (or moving
/// Pictures/Videos) while running is picked up within one fallback cycle
/// (30s) even if no watcher event fires in the old folder first.
/// </summary>
public sealed class CapturesMonitor : IDisposable
{
    private readonly List<FileSystemWatcher> _watchers = new();
    private readonly Timer _debounce;
    private readonly Timer _fallback;
    private string _watchedKey = "";

    public IReadOnlyList<FileItem> RecentScreenshots { get; private set; } = Array.Empty<FileItem>();
    public IReadOnlyList<FileItem> RecentRecordings { get; private set; } = Array.Empty<FileItem>();
    public string? LastError { get; private set; }

    public event EventHandler? Changed;

    public CapturesMonitor()
    {
        _debounce = new Timer(_ => Rescan(), null, Timeout.Infinite, Timeout.Infinite);
        Rescan();
        _fallback = new Timer(_ => Rescan(), null, TimeSpan.FromSeconds(30), TimeSpan.FromSeconds(30));
    }

    public void Rescan()
    {
        var folders = CaptureFolderLocator.ScreenshotFolders
            .Concat(CaptureFolderLocator.RecordingFolders)
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToList();
        string key = string.Join(";", folders);
        if (key != _watchedKey)
        {
            _watchedKey = key;
            RebuildWatchers(folders);
        }

        var items = new List<FileItem>();
        string? error = null;
        foreach (string folder in folders)
        {
            try
            {
                foreach (string path in Directory.EnumerateFiles(folder))
                {
                    bool isShot = CaptureDetection.IsScreenshot(path);
                    bool isRec = CaptureDetection.IsScreenRecording(path);
                    if (!isShot && !isRec) continue;
                    var info = new FileInfo(path);
                    items.Add(FileItem.FromFile(info, isShot, isRec));
                }
            }
            catch (Exception ex)
            {
                error = $"Could not read captures folder: {ex.Message}";
            }
        }

        var shots = CaptureDetection.LatestScreenshots(items);
        var recs = CaptureDetection.LatestRecordings(items);
        LastError = error;
        bool changed = !Same(RecentScreenshots, shots) || !Same(RecentRecordings, recs);
        RecentScreenshots = shots;
        RecentRecordings = recs;
        if (changed) Changed?.Invoke(this, EventArgs.Empty);
    }

    private static bool Same(IReadOnlyList<FileItem> a, IReadOnlyList<FileItem> b) =>
        a.Count == b.Count && a.Zip(b).All(pair => pair.First.FullPath == pair.Second.FullPath && pair.First.Modified == pair.Second.Modified);

    private void RebuildWatchers(List<string> folders)
    {
        foreach (var watcher in _watchers)
        {
            watcher.EnableRaisingEvents = false;
            watcher.Dispose();
        }
        _watchers.Clear();

        foreach (string folder in folders)
        {
            try
            {
                var watcher = new FileSystemWatcher(folder)
                {
                    NotifyFilter = NotifyFilters.LastWrite | NotifyFilters.FileName | NotifyFilters.Size,
                    IncludeSubdirectories = false
                };
                watcher.Created += (_, _) => ScheduleRescan();
                watcher.Changed += (_, _) => ScheduleRescan();
                watcher.Deleted += (_, _) => ScheduleRescan();
                watcher.Renamed += (_, _) => ScheduleRescan();
                watcher.EnableRaisingEvents = true;
                _watchers.Add(watcher);
            }
            catch
            {
                // Folder vanished between listing and watching — the 30s
                // fallback rescan will pick it up when it returns.
            }
        }
    }

    private void ScheduleRescan() => _debounce.Change(250, Timeout.Infinite);

    public void Dispose()
    {
        _debounce.Dispose();
        _fallback.Dispose();
        foreach (var watcher in _watchers) watcher.Dispose();
        _watchers.Clear();
    }
}
