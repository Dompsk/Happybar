using System;
using System.Threading.Tasks;
using Windows.Media.Control;

namespace Happybar.Windows.Services;

/// <summary>
/// Now Playing via Windows System Media Transport Controls (SMTC) —
/// the Windows equivalent of macOS MediaRemote/NowPlayingController.
/// Covers browsers, Spotify, Windows Media Player, etc.
/// </summary>
public sealed class MediaService
{
    private GlobalSystemMediaTransportControlsSession? _session;

    public string Title { get; private set; } = "";
    public string Artist { get; private set; } = "";
    public bool IsPlaying { get; private set; }

    public event EventHandler? Changed;

    public async Task InitAsync()
    {
        try
        {
            var manager = await GlobalSystemMediaTransportControlsSessionManager.RequestAsync();
            _session = manager.GetCurrentSession();
            if (_session == null) return;
            _session.MediaPropertiesChanged += (_, _) => _ = RefreshAsync();
            _session.PlaybackInfoChanged += (_, _) => _ = RefreshAsync();
            await RefreshAsync();
        }
        catch
        {
            // No media session (or API unavailable) — UI stays in idle state.
        }
    }

    private async Task RefreshAsync()
    {
        if (_session == null) return;
        try
        {
            var props = await _session.TryGetMediaPropertiesAsync();
            Title = props.Title ?? "";
            Artist = props.Artist ?? "";
            IsPlaying = _session.GetPlaybackInfo().PlaybackStatus
                        == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing;
            Changed?.Invoke(this, EventArgs.Empty);
        }
        catch
        {
            // Session ended between calls; ignore.
        }
    }

    public async Task TogglePlayAsync()
    {
        if (_session == null) return;
        if (IsPlaying) await _session.TryPauseAsync();
        else await _session.TryPlayAsync();
    }

    public async Task NextAsync() { if (_session != null) await _session.TrySkipNextAsync(); }
    public async Task PreviousAsync() { if (_session != null) await _session.TrySkipPreviousAsync(); }
}
