using System;
using System.Threading.Tasks;
using Windows.ApplicationModel.DataTransfer;

namespace Happybar.Windows.Services;

/// <summary>
/// Listens to WinRT clipboard changes and feeds <see cref="ClipboardHistory"/>.
/// Text-only, in-memory (never written to disk), pausable — same privacy
/// model as the macOS app. History is persisted nowhere; only the user's
/// pause preference would be (TODO: persist IsPaused in settings).
/// </summary>
public sealed class ClipboardMonitor
{
    public ClipboardHistory History { get; } = new();

    public event EventHandler? Changed;

    public void Start()
    {
        Clipboard.ContentChanged += OnContentChanged;
        _ = CaptureCurrentAsync();
    }

    public void Stop() => Clipboard.ContentChanged -= OnContentChanged;

    private void OnContentChanged(object? sender, object e) => _ = CaptureCurrentAsync();

    private async Task CaptureCurrentAsync()
    {
        try
        {
            var content = Clipboard.GetContent();
            if (!content.Contains(StandardDataFormats.Text)) return;
            string? text = await content.GetTextAsync();
            if (History.Add(text))
                Changed?.Invoke(this, EventArgs.Empty);
        }
        catch
        {
            // Clipboard temporarily unavailable (locked, another app owns it).
        }
    }

    public async Task CopyAsync(ClipboardEntry entry)
    {
        var data = new DataPackage { RequestedOperation = DataPackageOperation.Copy };
        data.SetText(entry.Text);
        Clipboard.SetContent(data);

        // ContentChanged will fire for our own copy; re-adding the same text
        // is a no-op in the history model (it just moves to the front).
        await Task.CompletedTask;
    }
}
