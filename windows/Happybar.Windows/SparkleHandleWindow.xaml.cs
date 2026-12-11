using System;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Input;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Input;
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
        var bounds = EdgeWindowing.GetBottomBounds(
            Handle, EdgeWindowing.HandleWidth, EdgeWindowing.HandleHeight, EdgeWindowing.RightMargin);
        if (bounds.Equals(HandleBounds)) return;
        AppWindow.MoveAndResize(bounds);
        HandleBounds = bounds;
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

    private void Root_DragOver(object sender, DragEventArgs e) => PanelWindow.AcceptFileDrop(e);

    private void Root_Drop(object sender, DragEventArgs e) => FilesDropped?.Invoke(this, e);
}
