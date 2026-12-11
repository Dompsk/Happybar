using System;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Input;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Windows.Graphics;
using WinRT.Interop;

namespace Happybar.Windows;

public sealed partial class StripWindow : Window
{
    private readonly DispatcherQueueTimer _hoverTimer;
    private readonly SolidColorBrush _normalIcon = new(global::Windows.UI.Color.FromArgb(255, 208, 227, 231));
    private readonly SolidColorBrush _selectedIcon = new(global::Windows.UI.Color.FromArgb(255, 177, 246, 226));
    private HappybarTab _hoveredTab;

    internal IntPtr Handle { get; }
    internal RectInt32 RailBounds { get; private set; }
    internal event Action<HappybarTab>? TabClicked;
    internal event Action<HappybarTab>? TabHovered;
    internal event EventHandler<DragEventArgs>? FilesDropped;

    public StripWindow()
    {
        InitializeComponent();
        Handle = WindowNative.GetWindowHandle(this);
        EdgeWindowing.Configure(AppWindow, Handle);
        _hoverTimer = DispatcherQueue.CreateTimer();
        _hoverTimer.Interval = TimeSpan.FromMilliseconds(120);
        _hoverTimer.IsRepeating = false;
        _hoverTimer.Tick += (_, _) => TabHovered?.Invoke(_hoveredTab);
        Closed += (_, _) => _hoverTimer.Stop();
        SetSelection(null);
    }

    internal void Position()
    {
        // WinUI enforces a minimum HWND width. Only expose the 48-DIP rail.
        var bounds = EdgeWindowing.GetBounds(Handle, EdgeWindowing.RailWidth, EdgeWindowing.RailHeight);
        if (bounds.Equals(RailBounds)) return;
        var host = EdgeWindowing.GetBounds(Handle, 168, EdgeWindowing.RailHeight);
        AppWindow.MoveAndResize(host);
        RailBounds = bounds;
        EdgeWindowing.ClipRail(Handle, host.Width - bounds.Width, host.Width, host.Height, bounds.Width / 2);
    }

    internal void ShowRail()
    {
        Position();
        AppWindow.Show(false);
    }

    internal void SetSelection(HappybarTab? tab)
    {
        SetButtonSelection(YouTubeButton, tab == HappybarTab.YouTube);
        SetButtonSelection(FilesButton, tab == HappybarTab.Files);
        SetButtonSelection(ShelfButton, tab == HappybarTab.Shelf);
        SetButtonSelection(ClipboardButton, tab == HappybarTab.Clipboard);
    }

    private void SetButtonSelection(ToggleButton button, bool selected)
    {
        button.IsChecked = selected;
        if (button.Content is Microsoft.UI.Xaml.Controls.IconElement icon)
            icon.Foreground = selected ? _selectedIcon : _normalIcon;
    }

    private void Tab_PointerEntered(object sender, PointerRoutedEventArgs e)
    {
        if (e.Pointer.PointerDeviceType != PointerDeviceType.Mouse || sender is not ToggleButton button ||
            !Enum.TryParse(button.Tag as string, out _hoveredTab)) return;
        _hoverTimer.Stop();
        _hoverTimer.Start();
    }

    private void Tab_PointerExited(object sender, PointerRoutedEventArgs e) => _hoverTimer.Stop();

    private void Tab_Click(object sender, RoutedEventArgs e)
    {
        _hoverTimer.Stop();
        if (sender is ToggleButton button && Enum.TryParse(button.Tag as string, out HappybarTab tab))
            TabClicked?.Invoke(tab);
    }

    private void Quit_Click(object sender, RoutedEventArgs e) => Application.Current.Exit();

    private void Root_DragOver(object sender, DragEventArgs e) => PanelWindow.AcceptFileDrop(e);

    private void Root_Drop(object sender, DragEventArgs e) => FilesDropped?.Invoke(this, e);
}
