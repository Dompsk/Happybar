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
        _panel = new PanelWindow();
        _strip = new StripWindow();

        // Clicking the peeking strip toggles the expanded panel.
        _strip.Clicked += (_, _) => _panel.Toggle();

        _strip.Activate();
        _strip.Position();
        _panel.Position();
    }
}
