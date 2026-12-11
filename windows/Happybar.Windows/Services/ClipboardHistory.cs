using System;
using System.Collections.Generic;
using System.Linq;

namespace Happybar.Windows.Services;

public sealed record ClipboardEntry(Guid Id, string Text, DateTime Date);

/// <summary>
/// Pure clipboard history model (mirrors the macOS HappybarCore logic):
/// text-only, most-recent-first, de-duplicated, capped at 20 entries.
/// </summary>
public sealed class ClipboardHistory
{
    public const int MaxEntries = 20;

    private readonly List<ClipboardEntry> _entries = new();
    public IReadOnlyList<ClipboardEntry> Entries => _entries;
    public bool IsPaused { get; private set; }

    /// <returns>True if the history changed.</returns>
    public bool Add(string? text)
    {
        if (IsPaused) return false;
        if (string.IsNullOrWhiteSpace(text)) return false;
        _entries.RemoveAll(e => e.Text == text);
        _entries.Insert(0, new ClipboardEntry(Guid.NewGuid(), text, DateTime.Now));
        if (_entries.Count > MaxEntries)
            _entries.RemoveRange(MaxEntries, _entries.Count - MaxEntries);
        return true;
    }

    public void Remove(Guid id) => _entries.RemoveAll(e => e.Id == id);
    public void Clear() => _entries.Clear();
    public void Pause() => IsPaused = true;
    public void Resume() => IsPaused = false;
}
