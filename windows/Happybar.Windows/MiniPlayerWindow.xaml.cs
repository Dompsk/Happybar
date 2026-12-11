using System;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using WinRT.Interop;

namespace Happybar.Windows;

/// <summary>
/// Floating YouTube Mini Player (WebView2), mirroring the macOS Mini
/// Player: loads the native watch page, then injects CSS that hides the
/// page chrome and pins the video full-bleed, autoplaying once.
/// Positioned bottom-right above the taskbar + sparkle handle.
/// </summary>
public sealed partial class MiniPlayerWindow : Window
{
    private bool _ready;
    private IntPtr _hwnd;

    private const int PlayerWidthDip = 420;
    private const int PlayerHeightDip = 236;

    private const string TheatreModeJs = """
        (function() {
            const styleId = 'happybar-mini-player-style';
            function applyStyle() {
                if (!document.getElementById(styleId) && document.head) {
                    const style = document.createElement('style');
                    style.id = styleId;
                    style.textContent = `
                        html, body { margin:0 !important; padding:0 !important; overflow:hidden !important; background:#000 !important; }
                        #masthead-container, #secondary, #below, #comments, #related,
                        ytd-mini-guide-renderer, tp-yt-app-drawer, .ytp-chrome-top { display:none !important; }
                        ytd-watch-flexy #player-container-outer,
                        ytd-watch-flexy #player-container-inner,
                        ytd-watch-flexy #player-container,
                        #movie_player, .html5-video-player {
                            position:fixed !important; inset:0 !important;
                            width:100vw !important; height:100vh !important;
                            max-width:100vw !important; max-height:100vh !important;
                            margin:0 !important; padding:0 !important;
                            z-index:2147483647 !important; background:#000 !important;
                        }
                        #movie_player video, .html5-main-video {
                            width:100vw !important; height:100vh !important;
                            left:0 !important; top:0 !important; object-fit:contain !important;
                        }`;
                    document.head.appendChild(style);
                }
                const video = document.querySelector('video');
                if (!autoPlayed && video) {
                    autoPlayed = true;
                    if (video.paused) video.play().catch(() => {});
                }
            }
            let autoPlayed = false;
            applyStyle();
            document.addEventListener('DOMContentLoaded', applyStyle);
            window.addEventListener('yt-navigate-finish', () => { autoPlayed = false; applyStyle(); });
            setInterval(applyStyle, 2000);
        })();
        """;

    public MiniPlayerWindow()
    {
        InitializeComponent();
        _hwnd = WindowNative.GetWindowHandle(this);
        EdgeWindowing.Configure(AppWindow, _hwnd);
    }

    public async void Open(Uri url)
    {
        AppWindow.MoveAndResize(EdgeWindowing.GetBottomBounds(
            _hwnd, PlayerWidthDip, PlayerHeightDip, EdgeWindowing.RightMargin,
            EdgeWindowing.HandleHeight + 64));
        AppWindow.Show(false);

        if (!_ready)
        {
            await WebView.EnsureCoreWebView2Async();
            WebView.CoreWebView2.Settings.AreDefaultContextMenusEnabled = false;
            WebView.CoreWebView2.AddScriptToExecuteOnDocumentCreatedEventHandler((_, args) =>
            {
                _ = args.AddScriptToExecuteOnDocumentCreatedAsync(TheatreModeJs);
            });
            _ready = true;
        }
        WebView.Source = url;
    }

    public void ClosePlayer()
    {
        WebView.Source = null;
        AppWindow.Hide();
    }
}
