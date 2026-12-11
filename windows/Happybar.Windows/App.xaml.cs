using Microsoft.UI.Xaml;

namespace Happybar.Windows;

public partial class App : Application
{
    private SparkleHandleWindow? _handle;
    private PanelWindow? _panel;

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
    }
}
