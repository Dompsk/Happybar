using Happybar.Windows.Services;
using Microsoft.UI.Xaml;

namespace Happybar.Windows;

public partial class App : Application
{
    private SparkleHandleWindow? _handle;
    private PanelWindow? _panel;
    private TrayIconService? _tray;

    public App()
    {
        InitializeComponent();
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        _handle = new SparkleHandleWindow();
        _panel = new PanelWindow(_handle);

        // Hovering the sparkle previews the horizontal toolbar;
        // clicking it toggles the pinned section above the toolbar.
        _handle.HandleHovered += () => _panel.PreviewToolbar();
        _handle.HandleClicked += () => _panel.ToggleFromHandle();
        _handle.FilesDropped += async (_, args) =>
        {
            await _panel.ReceiveFilesAsync(args);
            _panel.Open(HappybarTab.Shelf);
        };

        _handle.ShowHandle();

        // Tray icon: left-click toggles the panel, right-click menu has
        // Toggle / Launch at login / Quit.
        _tray = new TrayIconService();
        _tray.Attach(_handle.Handle);
        _tray.CommandSelected += command =>
        {
            switch (command)
            {
                case TrayIconService.CommandTogglePanel:
                    _panel.Toggle();
                    break;
                case TrayIconService.CommandToggleStartup:
                    StartupService.SetEnabled(!StartupService.IsEnabled);
                    break;
                case TrayIconService.CommandQuit:
                    Exit();
                    break;
            }
        };
        _tray.Add();
    }
}
