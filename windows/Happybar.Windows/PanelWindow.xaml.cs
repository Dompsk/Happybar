using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Happybar.Windows.Services;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Input;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.ApplicationModel.DataTransfer;
using Windows.Graphics;
using Windows.Storage;
using Windows.Storage.Pickers;
using Windows.Storage.Streams;
using Windows.UI.ViewManagement;
using WinRT.Interop;
using VirtualKey = Windows.System.VirtualKey;

namespace Happybar.Windows;

public sealed partial class PanelWindow : Window
{
    private readonly MediaService _media = new();
    private readonly DownloadsMonitor _downloads = new();
    private readonly CapturesMonitor _captures = new();
    private readonly ClipboardMonitor _clipboard = new();
    private readonly ShelfService _shelf = new();
    private readonly HotkeyService _hotkeys = new();
    private readonly SparkleHandleWindow _handle;
    private readonly DispatcherQueueTimer _mediaTimer;
    private readonly DispatcherQueueTimer _seekTimer;
    private readonly DispatcherQueueTimer _pointerTimer;
    private readonly UISettings _systemSettings = new();
    private readonly IntPtr _hwnd;
    private IRandomAccessStreamReference? _artwork;
    private bool _updatingProgress;
    private bool _expanded;
    private bool _sectionOpen;
    private bool _pinned;
    private bool _filePickerOpen;
    private bool _animating;
    private HappybarTab _activeTab = HappybarTab.YouTube;
    private RectInt32 _panelBounds;
    private int _lastY = int.MinValue;
    private double _reveal;
    private double _motionStart;
    private long _motionStartedAt;
    private long _pointerLeftAt;
    private long _previewBlockedUntil;

    private const int PanelWidthDip = 720;
    private const int SectionHeightDip = 340;
    private const int ToolbarHeightDip = 64;
    private const int HotkeyToggle = 100;
    private const int FirstTabHotkey = 101;

    internal PanelWindow(SparkleHandleWindow handle)
    {
        _handle = handle;
        InitializeComponent();
        _hwnd = WindowNative.GetWindowHandle(this);
        EdgeWindowing.Configure(AppWindow, _hwnd);

        _pointerTimer = DispatcherQueue.CreateTimer();
        _pointerTimer.Interval = TimeSpan.FromMilliseconds(75);
        _pointerTimer.Tick += (_, _) => CheckPointer();

        _mediaTimer = DispatcherQueue.CreateTimer();
        _mediaTimer.Interval = TimeSpan.FromMilliseconds(500);
        _mediaTimer.Tick += (_, _) => UpdateTimeline();
        _seekTimer = DispatcherQueue.CreateTimer();
        _seekTimer.Interval = TimeSpan.FromMilliseconds(350);
        _seekTimer.IsRepeating = false;
        _seekTimer.Tick += async (_, _) =>
        {
            if (_media.CanSeek) await RunMediaCommandAsync(() => _media.SeekAsync(TimeSpan.FromSeconds(Progress.Value)));
        };
        _media.Changed += Media_Changed;
        _ = _media.InitAsync();
        PlayButton.Click += async (_, _) => await RunMediaCommandAsync(_media.TogglePlayAsync);
        NextButton.Click += async (_, _) => await RunMediaCommandAsync(_media.NextAsync);
        PrevButton.Click += async (_, _) => await RunMediaCommandAsync(_media.PreviousAsync);

        _downloads.Changed += (_, _) => DispatcherQueue.TryEnqueue(PopulateFiles);
        _captures.Changed += (_, _) => DispatcherQueue.TryEnqueue(PopulateFiles);
        _clipboard.Changed += (_, _) => PopulateClipboard();
        _shelf.Changed += (_, _) => PopulateShelf();
        PopulateFiles();
        PopulateClipboard();
        PopulateShelf();
        _clipboard.Start();

        if (_hotkeys.Attach(_hwnd))
        {
            _hotkeys.HotkeyPressed += id => DispatcherQueue.TryEnqueue(() => HandleHotkey(id));
            _hotkeys.Register(HotkeyToggle, HotkeyService.MOD_ALT, HotkeyService.VK_SPACE);
            foreach (var tab in Enum.GetValues<HappybarTab>())
                _hotkeys.Register(FirstTabHotkey + (int)tab, HotkeyService.MOD_ALT, (uint)('1' + (int)tab));
        }

        Root.AddHandler(UIElement.KeyDownEvent, new KeyEventHandler(Root_KeyDown), true);
        Closed += (_, _) =>
        {
            _mediaTimer.Stop();
            _seekTimer.Stop();
            StopMotion();
            _pointerTimer.Stop();
            _media.Dispose();
            _clipboard.Stop();
            _hotkeys.Dispose();
            _captures.Dispose();
            _downloads.Dispose();
        };
    }

    private void HandleHotkey(int id)
    {
        if (id == HotkeyToggle)
        {
            Toggle();
            return;
        }
        var tab = (HappybarTab)(id - FirstTabHotkey);
        if (Enum.IsDefined(tab)) Open(tab);
    }

    private void UpdateToolbarSelection()
    {
        YouTubeTabButton.IsChecked = _sectionOpen && _activeTab == HappybarTab.YouTube;
        FilesTabButton.IsChecked = _sectionOpen && _activeTab == HappybarTab.Files;
        ShelfTabButton.IsChecked = _sectionOpen && _activeTab == HappybarTab.Shelf;
        ClipboardTabButton.IsChecked = _sectionOpen && _activeTab == HappybarTab.Clipboard;
    }

    private void SelectTab(HappybarTab tab)
    {
        if (_activeTab == tab) { UpdateToolbarSelection(); return; }
        _activeTab = tab;
        UpdateToolbarSelection();
        YouTubePane.Visibility = ToVisibility(tab == HappybarTab.YouTube);
        FilesPane.Visibility = ToVisibility(tab == HappybarTab.Files);
        ShelfPane.Visibility = ToVisibility(tab == HappybarTab.Shelf);
        ClipboardPane.Visibility = ToVisibility(tab == HappybarTab.Clipboard);
        MediaStatus.Text = "";
        if (tab == HappybarTab.Shelf) PopulateShelf();
        UpdateTimeline();
    }

    private async void Media_Changed(object? sender, EventArgs e)
    {
        TrackTitle.Text = !string.IsNullOrWhiteSpace(_media.Title) ? _media.Title :
            _media.HasSession ? "Media session" : "Nothing playing";
        TrackArtist.Text = _media.HasSession ? _media.Artist : "Open YouTube or play media in another app.";
        PlayIcon.Symbol = _media.IsPlaying ? Symbol.Pause : Symbol.Play;
        AutomationProperties.SetName(PlayButton, _media.IsPlaying ? "Pause" : "Play");
        PlayButton.IsEnabled = _media.CanTogglePlay;
        NextButton.IsEnabled = _media.CanGoNext;
        PrevButton.IsEnabled = _media.CanGoPrevious;
        UpdateTimeline();

        var artwork = _media.Artwork;
        if (Equals(artwork, _artwork)) return;
        _artwork = artwork;
        TrackArtwork.Source = null;
        if (artwork == null) return;

        try
        {
            using var stream = await artwork.OpenReadAsync();
            var image = new BitmapImage { DecodePixelWidth = 180 };
            await image.SetSourceAsync(stream);
            if (Equals(artwork, _artwork)) TrackArtwork.Source = image;
        }
        catch (Exception ex)
        {
            Debug.WriteLine(ex);
        }
    }

    private void UpdateTimeline()
    {
        if (_activeTab != HappybarTab.YouTube) return;
        _updatingProgress = true;
        try
        {
            TimeSpan duration = _media.Duration;
            Timeline.Visibility = ToVisibility(duration > TimeSpan.Zero);
            Progress.IsEnabled = _media.CanSeek;
            if (duration <= TimeSpan.Zero || _seekTimer.IsRunning) return;
            Progress.Maximum = Math.Max(1, duration.TotalSeconds);
            Progress.Value = _media.Position.TotalSeconds;
            UpdateTrackTime(_media.Position);
        }
        finally
        {
            _updatingProgress = false;
        }
    }

    private void Progress_ValueChanged(object sender, RangeBaseValueChangedEventArgs e)
    {
        if (_seekTimer == null || _updatingProgress || !_media.CanSeek) return;
        UpdateTrackTime(TimeSpan.FromSeconds(e.NewValue));
        _seekTimer.Stop();
        _seekTimer.Start();
    }

    private void UpdateTrackTime(TimeSpan position)
    {
        string format = _media.Duration.TotalHours >= 1 ? @"h\:mm\:ss" : @"m\:ss";
        TrackTime.Text = $"{position.ToString(format)} / {_media.Duration.ToString(format)}";
    }

    private async Task RunMediaCommandAsync(Func<Task<bool>> command) =>
        MediaStatus.Text = await command() ? "" : "This media app could not perform that action.";

    private void FileSearch_TextChanged(object sender, TextChangedEventArgs e) => PopulateFiles();

    private void PopulateFiles()
    {
        if (DownloadsList == null) return;
        string query = FileSearch.Text.Trim();
        DownloadsList.Children.Clear();
        ScreenshotsList.Children.Clear();
        RecordingsList.Children.Clear();
        AddFileSection(DownloadsList, _downloads.RecentFiles.Concat(_downloads.RecentImages));
        AddFileSection(ScreenshotsList, _captures.RecentScreenshots);
        AddFileSection(RecordingsList, _captures.RecentRecordings);
        if (DownloadsList.Children.Count == 0)
            DownloadsList.Children.Add(MakeMessage(query.Length == 0 ? "No recent downloads" : "No matching downloads"));
        if (ScreenshotsList.Children.Count == 0)
            ScreenshotsList.Children.Add(MakeMessage(query.Length == 0 ? "No screenshots yet" : "No matching screenshots"));
        if (RecordingsList.Children.Count == 0)
            RecordingsList.Children.Add(MakeMessage(query.Length == 0 ? "No recordings yet" : "No matching recordings"));

        void AddFileSection(StackPanel list, IEnumerable<FileItem> items)
        {
            var matches = items.Where(item =>
                item.Name.Contains(query, StringComparison.OrdinalIgnoreCase)).OrderByDescending(item => item.Modified);
            foreach (var item in matches)
            {
                list.Children.Add(MakeRow(item.Name, $"{FormatSize(item.Size)} · {item.Modified:g}", item.FullPath,
                    MakeButton("Open", item.Name, () => OpenPath(item.FullPath)),
                    MakeButton("Share", item.Name, () => { _ = ShareService.ShareFilesAsync(_hwnd, new[] { item.FullPath }); }),
                    MakeButton("Save to Shelf", item.Name, () => _shelf.Add(new[] { item.FullPath }))));
            }
        }
    }

    private void Shelf_DragOver(object sender, DragEventArgs e) => AcceptFileDrop(e);

    internal static void AcceptFileDrop(DragEventArgs e)
    {
        e.AcceptedOperation = e.DataView.Contains(StandardDataFormats.StorageItems)
            ? DataPackageOperation.Copy : DataPackageOperation.None;
        e.Handled = true;
    }

    private async void Shelf_Drop(object sender, DragEventArgs e) => await ReceiveFilesAsync(e);

    internal async Task ReceiveFilesAsync(DragEventArgs e)
    {
        if (!e.DataView.Contains(StandardDataFormats.StorageItems)) return;
        var deferral = e.GetDeferral();
        e.Handled = true;
        try
        {
            SelectTab(HappybarTab.Shelf);
            var items = await e.DataView.GetStorageItemsAsync();
            AddStorageFiles(items.OfType<StorageFile>());
        }
        catch (Exception ex)
        {
            ShowShelfError($"Could not add the dropped files: {ex.Message}");
        }
        finally
        {
            deferral.Complete();
        }
    }

    private async void AddFiles_Click(object sender, RoutedEventArgs e)
    {
        _filePickerOpen = true;
        try
        {
            var picker = new FileOpenPicker();
            InitializeWithWindow.Initialize(picker, _hwnd);
            picker.FileTypeFilter.Add("*");
            var items = await picker.PickMultipleFilesAsync();
            if (items.Count > 0) AddStorageFiles(items);
        }
        catch (Exception ex)
        {
            ShowShelfError($"Could not select files: {ex.Message}");
        }
        finally
        {
            _filePickerOpen = false;
        }
    }

    private void AddStorageFiles(IEnumerable<StorageFile> files)
    {
        string[] paths = files.Select(file => file.Path).Where(path => File.Exists(path)).ToArray();
        if (paths.Length > 0) _shelf.Add(paths);
        else ShowShelfError("Choose files with a path on this PC.");
    }

    private void PopulateShelf()
    {
        ShelfList.Children.Clear();
        ShowShelfError(_shelf.LastError);
        foreach (var record in _shelf.Records)
        {
            bool exists = ShelfService.Exists(record);
            var open = MakeButton("Open", record.Name, () => OpenPath(record.FullPath));
            open.IsEnabled = exists;
            ShelfList.Children.Add(MakeRow(record.Name, exists ? record.FullPath : $"Unavailable · {record.FullPath}",
                exists ? record.FullPath : null, open,
                MakeButton("Remove", record.Name, () => _shelf.Remove(record))));
        }
        if (ShelfList.Children.Count == 0) ShelfList.Children.Add(MakeMessage("Shelf is empty"));
    }

    private void ShowShelfError(string? error)
    {
        ShelfErrorText.Text = error ?? "";
        ShelfErrorText.Visibility = ToVisibility(!string.IsNullOrEmpty(error));
    }

    private void PauseButton_Click(object sender, RoutedEventArgs e) =>
        _clipboard.SetPaused(!_clipboard.History.IsPaused);

    private void ClearClipboard_Click(object sender, RoutedEventArgs e)
    {
        _clipboard.Clear();
        ShowClipboardStatus("");
    }

    private void PopulateClipboard()
    {
        ClipboardList.Children.Clear();
        PauseButton.Content = _clipboard.History.IsPaused ? "Resume" : "Pause";
        ClipboardCount.Text = $"{_clipboard.History.Entries.Count}/{ClipboardHistory.MaxEntries}";
        foreach (var entry in _clipboard.History.Entries)
        {
            string preview = entry.Text.Split(new[] { '\r', '\n' }, 2)[0];
            if (preview.Length > 80) preview = preview[..80] + "…";
            ClipboardList.Children.Add(MakeRow(entry.Text, entry.Date.ToString("HH:mm"), null,
                MakeButton("Copy", preview, () => ShowClipboardStatus(
                    _clipboard.Copy(entry) ? "Copied to clipboard" : "Clipboard is busy. Try again.")),
                MakeButton("Remove", preview, () => _clipboard.Remove(entry.Id))));
        }
        if (ClipboardList.Children.Count == 0)
            ClipboardList.Children.Add(MakeMessage(_clipboard.History.IsPaused ?
                "Clipboard tracking paused" : "Copy text in another app to see it here"));
    }

    private void ShowClipboardStatus(string message)
    {
        ClipboardStatus.Text = message;
        ClipboardStatus.Visibility = ToVisibility(message.Length > 0);
    }

    private static Border MakeRow(string title, string details, string? dragPath, params Button[] buttons)
    {
        var description = new StackPanel
        {
            Padding = new Thickness(2, 3, 4, 3),
            Background = new SolidColorBrush(Microsoft.UI.Colors.Transparent),
            Children =
            {
                new TextBlock
                {
                    Text = title, FontSize = 14, TextWrapping = TextWrapping.Wrap,
                    TextTrimming = TextTrimming.CharacterEllipsis, MaxLines = 2
                },
                new TextBlock
                {
                    Text = details, FontSize = 11, TextTrimming = TextTrimming.CharacterEllipsis,
                    Foreground = new SolidColorBrush(global::Windows.UI.Color.FromArgb(255, 107, 114, 128))
                }
            }
        };
        if (dragPath != null)
        {
            description.CanDrag = true;
            description.DragStarting += async (_, args) =>
            {
                var deferral = args.GetDeferral();
                try
                {
                    var file = await StorageFile.GetFileFromPathAsync(dragPath);
                    args.Data.SetStorageItems(new[] { file }, readOnly: true);
                    args.AllowedOperations = DataPackageOperation.Copy;
                }
                catch { args.Cancel = true; }
                finally { deferral.Complete(); }
            };
        }

        var actions = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6, VerticalAlignment = VerticalAlignment.Center };
        foreach (var button in buttons) actions.Children.Add(button);
        var row = new Grid { ColumnSpacing = 8, Children = { description, actions } };
        row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        Grid.SetColumn(actions, 1);
        return new Border
        {
            Background = new SolidColorBrush(global::Windows.UI.Color.FromArgb(255, 255, 255, 255)),
            BorderBrush = new SolidColorBrush(global::Windows.UI.Color.FromArgb(255, 231, 229, 242)),
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(12),
            Padding = new Thickness(10, 4, 8, 4),
            Child = row
        };
    }

    private static Button MakeButton(string label, string item, Action action)
    {
        var button = new Button { Content = label };
        AutomationProperties.SetName(button, $"{label} {item}");
        button.Click += (_, _) => action();
        return button;
    }

    private static TextBlock MakeMessage(string text) => new()
    {
        Text = text, Margin = new Thickness(0, 4, 0, 0),
        Foreground = new SolidColorBrush(global::Windows.UI.Color.FromArgb(255, 107, 114, 128))
    };

    private static void OpenPath(string path)
    {
        try
        {
            if (File.Exists(path)) Process.Start(new ProcessStartInfo(path) { UseShellExecute = true });
        }
        catch (Exception ex)
        {
            Debug.WriteLine(ex);
        }
    }

    private static string FormatSize(long bytes)
    {
        string[] units = { "B", "KB", "MB", "GB" };
        double size = bytes;
        int unit = 0;
        while (size >= 1024 && unit < units.Length - 1)
        {
            size /= 1024;
            unit++;
        }
        return unit == 0 ? $"{bytes} B" : $"{size:0.#} {units[unit]}";
    }

    private static Visibility ToVisibility(bool visible) => visible ? Visibility.Visible : Visibility.Collapsed;

    internal void Preview(HappybarTab tab)
    {
        if (_pinned || Environment.TickCount64 < _previewBlockedUntil) return;
        _sectionOpen = true;
        SelectTab(tab);
        ShowPanel(activate: false);
    }

    /// Hovering the sparkle handle shows only the horizontal toolbar row
    /// (no section yet). Clicking a toolbar item pins its section open.
    internal void PreviewToolbar()
    {
        if (_pinned || Environment.TickCount64 < _previewBlockedUntil) return;
        _sectionOpen = false;
        UpdateToolbarSelection();
        ShowPanel(activate: false);
    }

    internal void ToggleFromHandle()
    {
        if (_expanded && _pinned) HidePanel(blockPreview: true);
        else Open(_activeTab);
    }

    private void ToolbarTab_PointerEntered(object sender, PointerRoutedEventArgs e)
    {
        if (_pinned || e.Pointer.PointerDeviceType != PointerDeviceType.Mouse ||
            sender is not ToggleButton button ||
            !Enum.TryParse(button.Tag as string, out HappybarTab tab)) return;
        Preview(tab);
    }

    private void ToolbarTab_Click(object sender, RoutedEventArgs e)
    {
        if (sender is not ToggleButton button ||
            !Enum.TryParse(button.Tag as string, out HappybarTab tab)) return;
        if (_pinned && _activeTab == tab)
        {
            // Clicking the pinned item again collapses back to toolbar-only.
            _sectionOpen = false;
            SetPinned(false);
            UpdateToolbarSelection();
            ShowPanel(activate: false);
        }
        else
        {
            Open(tab);
        }
    }

    private void ShowPanel(bool activate)
    {
        // The panel sits flush above the sparkle handle (which itself sits
        // flush above the taskbar) — nothing ever enters the taskbar.
        int heightDip = _sectionOpen ? SectionHeightDip + ToolbarHeightDip : ToolbarHeightDip;
        var bounds = EdgeWindowing.GetBottomBounds(
            _handle.Handle, PanelWidthDip, heightDip, EdgeWindowing.RightMargin, EdgeWindowing.HandleHeight);
        bool sizeChanged = bounds.Width != _panelBounds.Width || bounds.Height != _panelBounds.Height;
        _panelBounds = bounds;

        if (!AppWindow.IsVisible)
        {
            _handle.Position();
            AppWindow.MoveAndResize(bounds);
            _lastY = int.MinValue;
            SetReveal(_systemSettings.AnimationsEnabled ? 0 : 1);
            AppWindow.Show(activate);
            _handle.SetActive(true);
            _lastY = int.MinValue;
            SetReveal(_reveal);
        }
        else
        {
            if (sizeChanged) AppWindow.MoveAndResize(bounds);
            if (activate) AppWindow.Show(true);
            _handle.SetActive(true);
            if (sizeChanged && _expanded)
            {
                // Subtle rise/settle when growing between toolbar-only and section modes.
                _reveal = 0.82;
                _lastY = int.MinValue;
                SetReveal(_reveal);
            }
        }
        if (_expanded)
        {
            if (sizeChanged) StartMotion();
            return;
        }
        _expanded = true;
        _pointerLeftAt = 0;
        _pointerTimer.Start();
        UpdateTimeline();
        _mediaTimer.Start();
        StartMotion();
    }

    private void HidePanel(bool blockPreview = false)
    {
        if (!_expanded) return;
        _expanded = false;
        if (blockPreview) _previewBlockedUntil = Environment.TickCount64 + 500;
        _sectionOpen = false;
        SetPinned(false);
        _pointerTimer.Stop();
        _mediaTimer.Stop();
        _handle.SetActive(false);
        UpdateToolbarSelection();
        StartMotion();
    }

    private void StartMotion()
    {
        if (!_systemSettings.AnimationsEnabled)
        {
            FinishMotion(_expanded ? 1 : 0);
            return;
        }
        _motionStart = _reveal;
        _motionStartedAt = Stopwatch.GetTimestamp();
        if (!_animating)
        {
            _animating = true;
            CompositionTarget.Rendering += RenderMotion;
        }
        RenderMotion(this, null);
    }

    private void StopMotion()
    {
        if (!_animating) return;
        CompositionTarget.Rendering -= RenderMotion;
        _animating = false;
    }

    private void RenderMotion(object? sender, object? args)
    {
        double target = _expanded ? 1 : 0;
        double duration = (_expanded ? 330 : 240) * Math.Abs(target - _motionStart);
        double elapsed = Stopwatch.GetElapsedTime(_motionStartedAt).TotalMilliseconds;
        if (elapsed >= duration)
        {
            FinishMotion(target);
            return;
        }

        double position = elapsed / duration;
        double eased = position * position * (3 - 2 * position);
        SetReveal(_motionStart + (target - _motionStart) * eased);
    }

    private void FinishMotion(double target)
    {
        StopMotion();
        SetReveal(target);
        if (!_expanded) AppWindow.Hide();
    }

    private void SetReveal(double reveal)
    {
        _reveal = reveal;
        // Slide up from behind the sparkle handle: reveal 0 parks the panel
        // just below its final spot (behind the handle in z-order), reveal 1
        // is the final position flush above the handle.
        int bottom = _panelBounds.Y + _panelBounds.Height;
        int y = bottom - (int)Math.Round(_panelBounds.Height * reveal);
        if (y == _lastY) return;
        _lastY = y;
        EdgeWindowing.MoveDrawer(_hwnd, _handle.Handle, _panelBounds.X, y);
    }

    private void CheckPointer()
    {
        if (_pinned || _filePickerOpen ||
            EdgeWindowing.ContainsPointer(_handle.HandleBounds) || EdgeWindowing.ContainsPointer(_panelBounds))
        {
            _pointerLeftAt = 0;
            return;
        }

        long now = Environment.TickCount64;
        if (_pointerLeftAt == 0) _pointerLeftAt = now;
        else if (now - _pointerLeftAt >= 280) HidePanel();
    }

    private void SetPinned(bool pinned)
    {
        _pinned = pinned;
        PinButton.IsChecked = pinned;
        string label = pinned ? "Unpin panel" : "Pin panel";
        AutomationProperties.SetName(PinButton, label);
        ToolTipService.SetToolTip(PinButton, label);
    }

    public void Toggle()
    {
        if (_expanded) HidePanel(blockPreview: true);
        else Open(_activeTab);
    }

    internal void Open(HappybarTab tab)
    {
        _sectionOpen = true;
        SelectTab(tab);
        SetPinned(true);
        ShowPanel(activate: true);
    }

    private void PinButton_Click(object sender, RoutedEventArgs e)
    {
        bool pinned = PinButton.IsChecked == true;
        _sectionOpen = pinned;
        UpdateToolbarSelection();
        ShowPanel(activate: false);
        SetPinned(pinned);
    }

    private void CloseButton_Click(object sender, RoutedEventArgs e) => HidePanel(blockPreview: true);

    private void Root_KeyDown(object sender, KeyRoutedEventArgs e)
    {
        if (e.Handled || e.Key != VirtualKey.Escape) return;
        HidePanel(blockPreview: true);
        e.Handled = true;
    }

    private MiniPlayerWindow? _miniPlayer;

    private async void MiniPlayerButton_Click(object sender, RoutedEventArgs e)
    {
        // Pause SMTC playback so audio does not double up (same guard as macOS).
        if (_media.IsPlaying) await _media.TogglePlayAsync();

        string query = string.IsNullOrWhiteSpace(_media.Title)
            ? ""
            : Uri.EscapeDataString($"{_media.Title} {_media.Artist}".Trim());
        var url = string.IsNullOrEmpty(query)
            ? new Uri("https://www.youtube.com/")
            : new Uri($"https://www.youtube.com/results?search_query={query}");
        (_miniPlayer ??= new MiniPlayerWindow()).Open(url);
    }

    private async void UpdateButton_Click(object sender, RoutedEventArgs e)
    {
        var original = (string)UpdateButton.Content;
        UpdateButton.IsEnabled = false;
        UpdateButton.Content = "Checking…";
        try
        {
            var service = new UpdateService();
            var latest = await service.GetLatestVersionAsync();
            if (latest == null || !UpdateService.IsNewer(latest, UpdateService.CurrentVersion))
            {
                UpdateButton.Content = "Up to date";
            }
            else if (!await service.AssetExistsAsync(latest))
            {
                UpdateButton.Content = $"Coming soon v{latest}";
            }
            else
            {
                UpdateButton.Content = "Downloading…";
                string? path = await service.DownloadZipAsync(latest);
                if (path != null)
                {
                    UpdateButton.Content = $"v{latest} downloaded";
                    try { Process.Start("explorer.exe", $"/select,\"{path}\""); } catch { /* user can find it in %TEMP% */ }
                }
                else
                {
                    UpdateButton.Content = "Download failed — retry";
                }
            }
        }
        catch
        {
            UpdateButton.Content = "Check failed — retry";
        }
        await Task.Delay(2500);
        UpdateButton.Content = original;
        UpdateButton.IsEnabled = true;
    }

}
