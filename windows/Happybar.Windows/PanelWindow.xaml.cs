using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using Happybar.Windows.Services;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using WinRT.Interop;

namespace Happybar.Windows;

/// <summary>
/// Expanded panel anchored flush above the taskbar at the bottom-right.
/// Tabs: YouTube (SMTC), Files (Downloads + auto-detected Captures),
/// Shelf (persisted paths), Clipboard (history). Hotkeys: Alt+Space
/// toggles the panel, Alt+1..4 jump to tabs. First compile happens on
/// Windows — expect small fix-ups there.
/// </summary>
public sealed partial class PanelWindow : Window
{
    private readonly MediaService _media = new();
    private readonly DownloadsMonitor _downloads = new();
    private readonly CapturesMonitor _captures = new();
    private readonly ClipboardMonitor _clipboard = new();
    private readonly ShelfService _shelf = new();
    private readonly HotkeyService _hotkeys = new();
    private bool _isOpen;

    private const int PanelWidthDip = 800;
    private const int PanelHeightDip = 300;

    private const int HotkeyToggle = 100;
    private const int HotkeyYouTube = 101;
    private const int HotkeyFiles = 102;
    private const int HotkeyShelf = 103;
    private const int HotkeyClipboard = 104;

    [DllImport("user32.dll")]
    private static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int x, int y, int cx, int cy, uint uFlags);

    [DllImport("user32.dll")]
    private static extern uint GetDpiForWindow(IntPtr hwnd);

    private static readonly IntPtr HWND_TOPMOST = new(-1);
    private const uint SWP_NOACTIVATE = 0x0010;
    private const uint SWP_SHOWWINDOW = 0x0040;
    private const uint SWP_HIDEWINDOW = 0x0080;

    public PanelWindow()
    {
        InitializeComponent();
        var presenter = OverlappedPresenter.Create();
        presenter.SetBorderAndTitleBar(false, false);
        presenter.IsResizable = false;
        presenter.IsMinimizable = false;
        presenter.IsMaximizable = false;
        presenter.IsAlwaysOnTop = true;
        AppWindow.Presenter = presenter;

        _media.Changed += (_, _) =>
        {
            DispatcherQueue.TryEnqueue(() =>
            {
                TrackTitle.Text = string.IsNullOrEmpty(_media.Title) ? "Nothing playing" : _media.Title;
                TrackArtist.Text = _media.Artist;
                PlayButton.Content = _media.IsPlaying ? "❚❚" : "⏵";
            });
        };
        _ = _media.InitAsync();

        PlayButton.Click += async (_, _) => await _media.TogglePlayAsync();
        NextButton.Click += async (_, _) => await _media.NextAsync();
        PrevButton.Click += async (_, _) => await _media.PreviousAsync();

        // Files / captures / clipboard / shelf wiring.
        CaptureFolderText.Text =
            "Captures auto-detected:\n" +
            "Screenshots: " + string.Join("  ·  ", CaptureFolderLocator.ScreenshotFolders) + "\n" +
            "Recordings: " + string.Join("  ·  ", CaptureFolderLocator.RecordingFolders);
        _downloads.Changed += (_, _) => DispatcherQueue.TryEnqueue(PopulateDownloads);
        _captures.Changed += (_, _) => DispatcherQueue.TryEnqueue(PopulateCaptures);
        _clipboard.Changed += (_, _) => DispatcherQueue.TryEnqueue(PopulateClipboard);
        _shelf.Changed += (_, _) => DispatcherQueue.TryEnqueue(PopulateShelf);
        PopulateDownloads();
        PopulateCaptures();
        PopulateClipboard();
        PopulateShelf();
        _clipboard.Start();

        // Global hotkeys: Alt+Space toggle, Alt+1..4 tabs.
        try
        {
            IntPtr hwnd = WindowNative.GetWindowHandle(this);
            if (_hotkeys.Attach(hwnd))
            {
                _hotkeys.HotkeyPressed += id => DispatcherQueue.TryEnqueue(() => HandleHotkey(id));
                _hotkeys.Register(HotkeyToggle, HotkeyService.MOD_ALT, HotkeyService.VK_SPACE);
                _hotkeys.Register(HotkeyYouTube, HotkeyService.MOD_ALT, 0x31);
                _hotkeys.Register(HotkeyFiles, HotkeyService.MOD_ALT, 0x32);
                _hotkeys.Register(HotkeyShelf, HotkeyService.MOD_ALT, 0x33);
                _hotkeys.Register(HotkeyClipboard, HotkeyService.MOD_ALT, 0x34);
            }
        }
        catch
        {
            // Hotkeys are best-effort (e.g. another app owns Alt+Space).
        }
    }

    private void HandleHotkey(int id)
    {
        switch (id)
        {
            case HotkeyToggle:
                Toggle();
                break;
            case HotkeyYouTube: ShowPane("youtube"); break;
            case HotkeyFiles: ShowPane("files"); break;
            case HotkeyShelf: ShowPane("shelf"); break;
            case HotkeyClipboard: ShowPane("clipboard"); break;
        }
    }

    private void ShowPane(string name)
    {
        if (!_isOpen) Toggle();
        YouTubePane.Visibility = name == "youtube" ? Visibility.Visible : Visibility.Collapsed;
        FilesPane.Visibility = name == "files" ? Visibility.Visible : Visibility.Collapsed;
        ShelfPane.Visibility = name == "shelf" ? Visibility.Visible : Visibility.Collapsed;
        ClipboardPane.Visibility = name == "clipboard" ? Visibility.Visible : Visibility.Collapsed;
    }

    private void TabButton_Click(object sender, RoutedEventArgs e)
    {
        if (sender is Button button && button.Tag is string tag)
            ShowPane(tag);
    }

    private void PauseButton_Click(object sender, RoutedEventArgs e)
    {
        if (_clipboard.History.IsPaused)
        {
            _clipboard.History.Resume();
            PauseButton.Content = "Pause";
        }
        else
        {
            _clipboard.History.Pause();
            PauseButton.Content = "Resume";
        }
    }

    private void ClearClipboard_Click(object sender, RoutedEventArgs e)
    {
        _clipboard.History.Clear();
        PopulateClipboard();
    }

    // MARK: - Population

    private void PopulateDownloads()
    {
        DownloadsList.Children.Clear();
        foreach (var item in _downloads.RecentFiles)
            DownloadsList.Children.Add(MakeRow(item.Name, $"{FormatSize(item.Size)} · {item.Modified:d MMM HH:mm}", item.FullPath));
        foreach (var item in _downloads.RecentImages)
            DownloadsList.Children.Add(MakeRow(item.Name, $"{FormatSize(item.Size)} · {item.Modified:d MMM HH:mm}", item.FullPath));
        if (DownloadsList.Children.Count == 0)
            DownloadsList.Children.Add(MakeEmptyRow("No recent downloads"));
    }

    private void PopulateCaptures()
    {
        ScreenshotsList.Children.Clear();
        foreach (var item in _captures.RecentScreenshots)
            ScreenshotsList.Children.Add(MakeRow(item.Name, $"{FormatSize(item.Size)} · {item.Modified:d MMM HH:mm}", item.FullPath));
        if (ScreenshotsList.Children.Count == 0)
            ScreenshotsList.Children.Add(MakeEmptyRow("No screenshots yet — press Win+PrtSc"));

        RecordingsList.Children.Clear();
        foreach (var item in _captures.RecentRecordings)
            RecordingsList.Children.Add(MakeRow("▶ " + item.Name, $"{FormatSize(item.Size)} · {item.Modified:d MMM HH:mm}", item.FullPath));
        if (RecordingsList.Children.Count == 0)
            RecordingsList.Children.Add(MakeEmptyRow("No recordings yet — press Win+G / Win+Shift+S record"));
    }

    private void PopulateClipboard()
    {
        ClipboardList.Children.Clear();
        foreach (var entry in _clipboard.History.Entries)
        {
            var captured = entry;
            ClipboardList.Children.Add(MakeRow(entry.Text, entry.Date.ToString("HH:mm"), null, async () => await _clipboard.CopyAsync(captured)));
        }
        if (ClipboardList.Children.Count == 0)
            ClipboardList.Children.Add(MakeEmptyRow(
                _clipboard.History.IsPaused ? "Clipboard tracking paused" : "No copied text yet"));
    }

    private void PopulateShelf()
    {
        ShelfList.Children.Clear();
        ShelfErrorText.Text = _shelf.LastError ?? "";
        foreach (var record in _shelf.Records)
        {
            bool exists = ShelfService.Exists(record);
            string meta = exists ? record.FullPath : record.FullPath + "  (unavailable)";
            ShelfList.Children.Add(MakeRow(record.Name, meta, exists ? record.FullPath : null));
        }
        if (ShelfList.Children.Count == 0)
            ShelfList.Children.Add(MakeEmptyRow("Shelf is empty"));
    }

    private Border MakeRow(string title, string meta, string? openPath, Func<Task>? onClick = null)
    {
        var panel = new StackPanel();
        var titleBlock = new TextBlock
        {
            Text = title,
            FontSize = 13.5,
            FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
            Foreground = new SolidColorBrush(Microsoft.UI.Colors.White),
            TextTrimming = TextTrimming.CharacterEllipsis,
            MaxLines = 1
        };
        var metaBlock = new TextBlock
        {
            Text = meta,
            FontSize = 11.5,
            Foreground = new SolidColorBrush(Microsoft.UI.Colors.Gray),
            TextTrimming = TextTrimming.CharacterEllipsis,
            MaxLines = 1
        };
        panel.Children.Add(titleBlock);
        panel.Children.Add(metaBlock);

        var border = new Border
        {
            Background = new SolidColorBrush(Windows.UI.Color.FromArgb(14, 255, 255, 255)),
            Padding = new Thickness(12, 10, 12, 10),
            Margin = new Thickness(0, 4, 0, 4),
            CornerRadius = new CornerRadius(14),
            Child = panel
        };
        if (openPath != null || onClick != null)
        {
            border.PointerPressed += async (_, _) =>
            {
                if (onClick != null) await onClick();
                else if (openPath != null) OpenPath(openPath);
            };
        }
        return border;
    }

    private Border MakeEmptyRow(string text)
    {
        return new Border
        {
            Padding = new Thickness(12, 10, 12, 10),
            Margin = new Thickness(0, 4, 0, 4),
            Child = new TextBlock
            {
                Text = text,
                FontSize = 12,
                Foreground = new SolidColorBrush(Microsoft.UI.Colors.Gray)
            }
        };
    }

    private static void OpenPath(string path)
    {
        try
        {
            Process.Start(new ProcessStartInfo(path) { UseShellExecute = true });
        }
        catch
        {
            // File moved/deleted since the scan — ignore.
        }
    }

    private static string FormatSize(long bytes)
    {
        string[] units = { "B", "KB", "MB", "GB" };
        double size = bytes;
        int unit = 0;
        while (size >= 1024 && unit < units.Length - 1) { size /= 1024; unit++; }
        return unit == 0 ? $"{bytes} B" : $"{size:0.#} {units[unit]}";
    }

    // MARK: - Positioning / toggle (unchanged behaviour)

    public void Position()
    {
        var info = TaskbarDetector.GetInfo();
        IntPtr hwnd = WindowNative.GetWindowHandle(this);
        double scale = GetDpiForWindow(hwnd) / 96.0;
        int width = (int)(PanelWidthDip * scale);
        int height = (int)(PanelHeightDip * scale);
        int x = info.Rect.Right - width;
        int y = info.Rect.Top - height;
        SetWindowPos(hwnd, HWND_TOPMOST, x, y, width, height, SWP_NOACTIVATE);
    }

    public void Toggle()
    {
        IntPtr hwnd = WindowNative.GetWindowHandle(this);
        if (_isOpen)
        {
            SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOACTIVATE | SWP_HIDEWINDOW);
            _isOpen = false;
        }
        else
        {
            Position();
            SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOACTIVATE | SWP_SHOWWINDOW);
            _isOpen = true;
        }
    }

    private async void UpdateButton_Click(object sender, RoutedEventArgs e)
    {
        var original = (string)UpdateButton.Content;
        UpdateButton.IsEnabled = false;
        UpdateButton.Content = "Checking…";
        try
        {
            var latest = await new UpdateService().GetLatestVersionAsync();
            UpdateButton.Content = latest != null && UpdateService.IsNewer(latest, UpdateService.CurrentVersion)
                ? $"Update v{latest} available"
                : "Up to date";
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
