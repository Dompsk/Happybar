using System;
using System.Runtime.InteropServices;
using Happybar.Windows.Services;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media;
using WinRT.Interop;

namespace Happybar.Windows;

/// <summary>
/// The small strip at the bottom-right of the taskbar (before the clock).
/// It is a borderless topmost window sized to the taskbar height plus a
/// ~12 DIP tab peeking above it, coloured from TaskbarDetector so it
/// blends with the taskbar and follows light/dark + accent automatically.
/// </summary>
public sealed partial class StripWindow : Window
{
    public event EventHandler? Clicked;

    // Strip geometry in DIPs.
    private const int StripWidthDip = 76;
    private const int PeekDip = 12;          // how much sticks out above the taskbar
    private const int RightMarginDip = 108;  // gap for the clock area at the far right

    [DllImport("user32.dll")]
    private static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int x, int y, int cx, int cy, uint uFlags);

    [DllImport("user32.dll")]
    private static extern uint GetDpiForWindow(IntPtr hwnd);

    private static readonly IntPtr HWND_TOPMOST = new(-1);
    private const uint SWP_NOACTIVATE = 0x0010;
    private const uint SWP_SHOWWINDOW = 0x0040;

    public StripWindow()
    {
        InitializeComponent();
        ConfigurePresenter();
    }

    private void ConfigurePresenter()
    {
        var presenter = OverlappedPresenter.Create();
        presenter.SetBorderAndTitleBar(false, false);
        presenter.IsResizable = false;
        presenter.IsMinimizable = false;
        presenter.IsMaximizable = false;
        presenter.IsAlwaysOnTop = true;
        AppWindow.Presenter = presenter;
    }

    public void Position()
    {
        var info = TaskbarDetector.GetInfo();
        Segment.Background = new SolidColorBrush(info.BarColor);
        Root.Tag = new SolidColorBrush(info.BarColor);

        IntPtr hwnd = WindowNative.GetWindowHandle(this);
        double scale = GetDpiForWindow(hwnd) / 96.0;
        int taskbarHeightDip = (int)Math.Round(info.Rect.Height / scale);
        int width = (int)(StripWidthDip * scale);
        int height = (int)((taskbarHeightDip + PeekDip) * scale);
        int x = info.Rect.Right - (int)(RightMarginDip * scale) - width;
        int y = info.Rect.Bottom - height;

        SetWindowPos(hwnd, HWND_TOPMOST, x, y, width, height, SWP_NOACTIVATE | SWP_SHOWWINDOW);
    }

    private void Root_PointerPressed(object sender, Microsoft.UI.Xaml.Input.PointerRoutedEventArgs e)
    {
        Clicked?.Invoke(this, EventArgs.Empty);
    }
}
