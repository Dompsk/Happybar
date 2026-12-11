using System;
using System.Threading.Tasks;
using Microsoft.UI.Dispatching;
using Windows.Foundation;
using Windows.Media.Control;
using Windows.Storage.Streams;

namespace Happybar.Windows.Services;

/// <summary>Tracks whichever app is playing through Windows system media controls.</summary>
public sealed class MediaService : IDisposable
{
    private readonly DispatcherQueue _dispatcher = DispatcherQueue.GetForCurrentThread();
    private GlobalSystemMediaTransportControlsSessionManager? _manager;
    private GlobalSystemMediaTransportControlsSession? _session;
    private GlobalSystemMediaTransportControlsSessionTimelineProperties? _timeline;
    private GlobalSystemMediaTransportControlsSessionPlaybackInfo? _playback;
    private int _metadataRequest;
    private bool _disposed;

    public string Title { get; private set; } = "";
    public string Artist { get; private set; } = "";
    public IRandomAccessStreamReference? Artwork { get; private set; }
    public bool HasSession => _session != null;
    public bool IsPlaying => _playback?.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing;
    public bool CanTogglePlay => _playback?.Controls is { } controls &&
        (IsPlaying ? controls.IsPauseEnabled : controls.IsPlayEnabled);
    public bool CanGoNext => _playback?.Controls.IsNextEnabled == true;
    public bool CanGoPrevious => _playback?.Controls.IsPreviousEnabled == true;
    public bool CanSeek => _playback?.Controls.IsPlaybackPositionEnabled == true && Duration > TimeSpan.Zero;
    public TimeSpan Duration => _timeline == null ? TimeSpan.Zero : _timeline.EndTime - _timeline.StartTime;

    public TimeSpan Position
    {
        get
        {
            if (_timeline == null || Duration <= TimeSpan.Zero) return TimeSpan.Zero;
            var position = _timeline.Position - _timeline.StartTime;
            if (IsPlaying && _timeline.LastUpdatedTime > DateTimeOffset.UnixEpoch)
                position += (DateTimeOffset.UtcNow - _timeline.LastUpdatedTime) * (_playback?.PlaybackRate ?? 1);
            return TimeSpan.FromTicks(Math.Clamp(position.Ticks, 0, Duration.Ticks));
        }
    }

    public event EventHandler? Changed;

    public async Task InitAsync()
    {
        try
        {
            var manager = await GlobalSystemMediaTransportControlsSessionManager.RequestAsync();
            if (_disposed) return;
            _manager = manager;
            manager.CurrentSessionChanged += CurrentSessionChanged;
            await UseCurrentSessionAsync();
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine(ex);
        }
    }

    private void CurrentSessionChanged(GlobalSystemMediaTransportControlsSessionManager sender, CurrentSessionChangedEventArgs args) =>
        _dispatcher.TryEnqueue(async () => await UseCurrentSessionAsync());

    private async Task UseCurrentSessionAsync()
    {
        if (_disposed) return;
        GlobalSystemMediaTransportControlsSession? session;
        try { session = _manager?.GetCurrentSession(); }
        catch (Exception ex) { System.Diagnostics.Debug.WriteLine(ex); session = null; }

        if (Equals(session, _session)) return;
        DetachSession();
        _session = session;
        Title = Artist = "";
        Artwork = null;
        _playback = null;
        _timeline = null;

        if (session == null)
        {
            Changed?.Invoke(this, EventArgs.Empty);
            return;
        }

        session.MediaPropertiesChanged += MediaPropertiesChanged;
        session.PlaybackInfoChanged += PlaybackInfoChanged;
        session.TimelinePropertiesChanged += TimelinePropertiesChanged;
        RefreshPlayback(session);
        await RefreshMediaAsync(session);
    }

    private void MediaPropertiesChanged(GlobalSystemMediaTransportControlsSession sender, MediaPropertiesChangedEventArgs args) =>
        _dispatcher.TryEnqueue(async () => await RefreshMediaAsync(sender));

    private void PlaybackInfoChanged(GlobalSystemMediaTransportControlsSession sender, PlaybackInfoChangedEventArgs args) =>
        _dispatcher.TryEnqueue(() => RefreshPlayback(sender));

    private void TimelinePropertiesChanged(GlobalSystemMediaTransportControlsSession sender, TimelinePropertiesChangedEventArgs args) =>
        _dispatcher.TryEnqueue(() => RefreshPlayback(sender));

    private async Task RefreshMediaAsync(GlobalSystemMediaTransportControlsSession session)
    {
        if (!Equals(session, _session)) return;
        int request = ++_metadataRequest;
        try
        {
            var props = await session.TryGetMediaPropertiesAsync();
            if (request != _metadataRequest || !Equals(session, _session)) return;
            Title = props.Title ?? "";
            Artist = props.Artist ?? "";
            Artwork = props.Thumbnail;
            Changed?.Invoke(this, EventArgs.Empty);
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine(ex);
        }
    }

    private void RefreshPlayback(GlobalSystemMediaTransportControlsSession session)
    {
        if (!Equals(session, _session)) return;
        try
        {
            _playback = session.GetPlaybackInfo();
            _timeline = session.GetTimelineProperties();
        }
        catch (Exception ex)
        {
            _playback = null;
            _timeline = null;
            System.Diagnostics.Debug.WriteLine(ex);
        }
        Changed?.Invoke(this, EventArgs.Empty);
    }

    public Task<bool> TogglePlayAsync() => RunCommandAsync(session =>
        IsPlaying ? session.TryPauseAsync() : session.TryPlayAsync());

    public Task<bool> NextAsync() => RunCommandAsync(session => session.TrySkipNextAsync());
    public Task<bool> PreviousAsync() => RunCommandAsync(session => session.TrySkipPreviousAsync());

    public Task<bool> SeekAsync(TimeSpan position) => RunCommandAsync(session =>
        session.TryChangePlaybackPositionAsync((_timeline!.StartTime + position).Ticks));

    private async Task<bool> RunCommandAsync(Func<GlobalSystemMediaTransportControlsSession, IAsyncOperation<bool>> command)
    {
        if (_session is not { } session) return false;
        try { return await command(session); }
        catch (Exception ex) { System.Diagnostics.Debug.WriteLine(ex); return false; }
    }

    private void DetachSession()
    {
        if (_session == null) return;
        _session.MediaPropertiesChanged -= MediaPropertiesChanged;
        _session.PlaybackInfoChanged -= PlaybackInfoChanged;
        _session.TimelinePropertiesChanged -= TimelinePropertiesChanged;
        _session = null;
    }

    public void Dispose()
    {
        _disposed = true;
        DetachSession();
        if (_manager != null) _manager.CurrentSessionChanged -= CurrentSessionChanged;
    }
}
