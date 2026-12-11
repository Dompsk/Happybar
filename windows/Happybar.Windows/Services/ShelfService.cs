using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;

namespace Happybar.Windows.Services;

public sealed record ShelfRecord(string FullPath, string Name);

/// <summary>
/// File Shelf: ordered file paths persisted as JSON under
/// %LOCALAPPDATA%\Happybar\shelf.json (no security-scoped bookmarks on
/// Windows — plain paths, like the macOS fallback). Missing files are
/// kept and flagged unavailable instead of being silently dropped.
/// De-duplicated case-insensitively, most-recently-added first.
/// </summary>
public sealed class ShelfService
{
    private static string StoragePath => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "Happybar", "shelf.json");

    private readonly List<ShelfRecord> _records = new();
    public IReadOnlyList<ShelfRecord> Records => _records;
    public string? LastError { get; private set; }

    public event EventHandler? Changed;

    public ShelfService() => Load();

    public void Add(IEnumerable<string> paths)
    {
        foreach (string path in paths)
        {
            _records.RemoveAll(r => string.Equals(r.FullPath, path, StringComparison.OrdinalIgnoreCase));
            _records.Insert(0, new ShelfRecord(path, Path.GetFileName(path)));
        }
        Persist();
        Changed?.Invoke(this, EventArgs.Empty);
    }

    public void Remove(ShelfRecord record)
    {
        _records.RemoveAll(r => r.FullPath == record.FullPath);
        Persist();
        Changed?.Invoke(this, EventArgs.Empty);
    }

    public void Clear()
    {
        _records.Clear();
        Persist();
        Changed?.Invoke(this, EventArgs.Empty);
    }

    public static bool Exists(ShelfRecord record) => File.Exists(record.FullPath);

    private void Load()
    {
        try
        {
            if (!File.Exists(StoragePath)) return;
            var json = File.ReadAllText(StoragePath);
            var loaded = JsonSerializer.Deserialize<List<ShelfRecord>>(json);
            if (loaded != null)
            {
                _records.Clear();
                _records.AddRange(loaded);
            }
            LastError = null;
        }
        catch (Exception ex)
        {
            LastError = $"Could not load shelf: {ex.Message}";
        }
    }

    private void Persist()
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(StoragePath)!);
            File.WriteAllText(StoragePath, JsonSerializer.Serialize(_records));
            LastError = null;
        }
        catch (Exception ex)
        {
            LastError = $"Could not save shelf: {ex.Message}";
        }
    }
}
