using System;
using Happybar.Windows.Services;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Input;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Windows.Graphics;
using WinRT.Interop;

namespace Happybar.Windows;

/// <summary>
/// The sparkle handle window: a small borderless topmost window resting
/// flush on top of the taskbar at the bottom-right (never inside it).
/// Hovering it previews the toolbar; clicking toggles the pinned section
/// (handled by <see cref="PanelWindow"/> via <see cref="HandleClicked"/>).
/// </summary>
public sealed partial class SparkleHandleWindow : Window
{
    private readonly DispatcherQueueTimer _hoverTimer;

    internal IntPtr Handle { get; }
    internal RectInt32 HandleBounds { get; private set; }
    internal event Action? HandleHovered;
    internal event Action? HandleClicked;
    internal event EventHandler<DragEventArgs>? FilesDropped;

    public SparkleHandleWindow()
    {
        InitializeComponent();
        Handle = WindowNative.GetWindowHandle(this);
        EdgeWindowing.Configure(AppWindow, Handle);
        _hoverTimer = DispatcherQueue.CreateTimer();
        _hoverTimer.Interval = TimeSpan.FromMilliseconds(120);
        _hoverTimer.IsRepeating = false;
        _hoverTimer.Tick += (_, _) => HandleHovered?.Invoke();
        Closed += (_, _) => _hoverTimer.Stop();
    }

    internal void Position()
    {
        ApplyThemeColors();
        var bounds = EdgeWindowing.GetBottomBounds(
            Handle, EdgeWindowing.HandleWidth, EdgeWindowing.HandleHeight, EdgeWindowing.RightMargin);
        if (bounds.Equals(HandleBounds)) return;
        AppWindow.MoveAndResize(bounds);
        HandleBounds = bounds;
    }

    /// White line art on dark taskbars, black on light ones — follows the
    /// Windows theme automatically (re-queried on every Position()).
    private void ApplyThemeColors()
    {
        bool isDark = TaskbarDetector.GetInfo().IsDark;
        var brush = new SolidColorBrush(isDark ? Microsoft.UI.Colors.White : Microsoft.UI.Colors.Black);
        StarPath.Fill = brush;
        MiniStar.Fill = brush;
        TrailLine.Fill = brush;
        DashLine.Fill = brush;
    }

    internal void ShowHandle()
    {
        Position();
        AppWindow.Show(false);
    }

    /// Rotates the star 45° while the toolbar/section is visible.
    internal void SetActive(bool active) => StarRotate.Angle = active ? 45 : 0;

    private void Root_PointerEntered(object sender, PointerRoutedEventArgs e)
    {
        if (e.Pointer.PointerDeviceType != PointerDeviceType.Mouse) return;
        _hoverTimer.Stop();
        _hoverTimer.Start();
    }

    private void Root_PointerExited(object sender, PointerRoutedEventArgs e) => _hoverTimer.Stop();

    private void Root_PointerPressed(object sender, PointerRoutedEventArgs e)
    {
        if (e.GetCurrentPoint(Root).Properties.IsLeftButtonPressed)
        {
            _hoverTimer.Stop();
            HandleClicked?.Invoke();
        }
    }

    private void Quit_Click(object sender, RoutedEventArgs e) => Application.Current.Exit();

    private void Startup_Click(object sender, RoutedEventArgs e) =>
        StartupService.SetEnabled(!StartupService.IsEnabled);

    private void ContextFlyout_Opening(object sender, RoutedEventArgs e) =>
        StartupMenuItem.Text = StartupService.IsEnabled ? "✓ Launch at login" : "Launch at login";

    private void Root_DragOver(object sender, DragEventArgs e) => PanelWindow.AcceptFileDrop(e);

    private void Root_Drop(object sender, DragEventArgs e) => FilesDropped?.Invoke(this, e);
}
