using System;
using System.Diagnostics;
using System.Threading.Tasks;
using Microsoft.UI.Dispatching;
using Windows.ApplicationModel.DataTransfer;

namespace Happybar.Windows.Services;

/// <summary>Captures text clipboard changes into session-only history.</summary>
public sealed class ClipboardMonitor
{
    private const string InternalCopyFormat = "Happybar.InternalCopy";
    private readonly DispatcherQueue _dispatcher = DispatcherQueue.GetForCurrentThread();
    private bool _running;
    private int _captureVersion;

    public ClipboardHistory History { get; } = new();
    public event EventHandler? Changed;

    public void Start()
    {
        Clipboard.ContentChanged += OnContentChanged;
        _running = true;
        _ = CaptureCurrentAsync();
    }

    public void Stop()
    {
        _running = false;
        Clipboard.ContentChanged -= OnContentChanged;
    }

    public void SetPaused(bool paused)
    {
        _captureVersion++;
        if (paused) History.Pause();
        else History.Resume();
        Changed?.Invoke(this, EventArgs.Empty);
    }

    public void Clear()
    {
        _captureVersion++;
        History.Clear();
        Changed?.Invoke(this, EventArgs.Empty);
    }

    public void Remove(Guid id)
    {
        History.Remove(id);
        Changed?.Invoke(this, EventArgs.Empty);
    }

    private void OnContentChanged(object? sender, object e) =>
        _dispatcher.TryEnqueue(async () => await CaptureCurrentAsync());

    private async Task CaptureCurrentAsync()
    {
        if (!_running || History.IsPaused) return;
        int version = ++_captureVersion;
        try
        {
            var content = Clipboard.GetContent();
            if (content.Contains(InternalCopyFormat) || !content.Contains(StandardDataFormats.Text)) return;
            var text = await content.GetTextAsync();
            if (_running && version == _captureVersion && History.Add(text))
                Changed?.Invoke(this, EventArgs.Empty);
        }
        catch (Exception ex)
        {
            Debug.WriteLine(ex);
        }
    }

    public bool Copy(ClipboardEntry entry)
    {
        try
        {
            var data = new DataPackage { RequestedOperation = DataPackageOperation.Copy };
            data.SetText(entry.Text);
            data.SetData(InternalCopyFormat, "1");
            Clipboard.SetContent(data);
            return true;
        }
        catch (Exception ex)
        {
            Debug.WriteLine(ex);
            return false;
        }
    }
}
