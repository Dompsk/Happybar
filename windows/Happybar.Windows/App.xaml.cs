using Microsoft.UI.Xaml;

namespace Happybar.Windows;

public partial class App : Application
{
    private StripWindow? _strip;
    private PanelWindow? _panel;

    public App()
    {
        InitializeComponent();
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        _strip = new StripWindow();
        _panel = new PanelWindow(_strip);

        _strip.TabHovered += _panel.Preview;
        _strip.TabClicked += _panel.Open;
        _strip.FilesDropped += async (_, args) =>
        {
            await _panel.ReceiveFilesAsync(args);
            _panel.Open(HappybarTab.Shelf);
        };

        _strip.ShowRail();
    }
}
