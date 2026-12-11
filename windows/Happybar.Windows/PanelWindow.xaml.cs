using System;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using Happybar.Windows.Services;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using WinRT.Interop;

namespace Happybar.Windows;

/// <summary>
/// Expanded panel anchored flush above the taskbar at the bottom-right,
/// growing from the peeking strip. Borderless, topmost, hidden by default.
/// TODO: tab switching (Files/Shelf/Clipboard), WebView2 Mini Player,
/// auto-collapse on deactivate/hover-out (like the macOS notch).
/// </summary>
public sealed partial class PanelWindow : Window
{
    private readonly MediaService _media = new();
    private bool _isOpen;

    private const int PanelWidthDip = 800;
    private const int PanelHeightDip = 300;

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
}
