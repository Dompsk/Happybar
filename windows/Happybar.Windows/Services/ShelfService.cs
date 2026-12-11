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

    private List<ShelfRecord> _records = new();
    public IReadOnlyList<ShelfRecord> Records => _records;
    public string? LastError { get; private set; }

    public event EventHandler? Changed;

    public ShelfService() => Load();

    public void Add(IEnumerable<string> paths)
    {
        var updated = new List<ShelfRecord>(_records);
        foreach (string path in paths)
        {
            if (!File.Exists(path)) continue;
            updated.RemoveAll(r => string.Equals(r.FullPath, path, StringComparison.OrdinalIgnoreCase));
            updated.Insert(0, new ShelfRecord(path, Path.GetFileName(path)));
        }
        if (!updated.SequenceEqual(_records)) Persist(updated);
    }

    public void Remove(ShelfRecord record)
    {
        Persist(_records.Where(item => !string.Equals(item.FullPath, record.FullPath, StringComparison.OrdinalIgnoreCase)).ToList());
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

    private void Persist(List<ShelfRecord> updated)
    {
        string destination = StoragePath;
        string tempFile = $"{destination}.{Guid.NewGuid():N}.tmp";
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(destination)!);
            File.WriteAllText(tempFile, JsonSerializer.Serialize(updated));
            File.Move(tempFile, destination, overwrite: true);
            _records = updated;
            LastError = null;
        }
        catch (Exception ex)
        {
            LastError = $"Could not save shelf: {ex.Message}";
        }
        finally
        {
            try { File.Delete(tempFile); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
        Changed?.Invoke(this, EventArgs.Empty);
    }
}
