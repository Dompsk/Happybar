using System;
using System.Runtime.InteropServices;
using Windows.UI;
using Windows.UI.ViewManagement;

namespace Happybar.Windows.Services;

/// <summary>
/// Detects the taskbar so the sparkle handle can blend into it:
/// rect/edge/auto-hide via SHAppBarMessage, light/dark theme and accent
/// colour via UISettings. The handle's colours are derived from this, so
/// it follows theme changes automatically (re-queried on every Position()).
/// </summary>
public static class TaskbarDetector
{
    public readonly record struct Rect(int Left, int Top, int Right, int Bottom)
    {
        public int Width => Right - Left;
        public int Height => Bottom - Top;
    }

    public readonly record struct Info(Rect Rect, uint Edge, bool IsAutoHide, bool IsDark, Color Accent, Color BarColor);

    private const uint ABM_GETSTATE = 4;
    private const uint ABM_GETTASKBARPOS = 5;
    private const uint ABS_AUTOHIDE = 0x00000001;

    [StructLayout(LayoutKind.Sequential)]
    private struct APPBARDATA
    {
        public uint CbSize;
        public IntPtr HWnd;
        public uint UCallbackMessage;
        public uint UEdge;
        public RECT Rc;
        public IntPtr LParam;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct RECT
    {
        public int Left, Top, Right, Bottom;
    }

    [DllImport("shell32.dll")]
    private static extern UIntPtr SHAppBarMessage(uint dwMessage, ref APPBARDATA pData);

    public static Info GetInfo()
    {
        var data = new APPBARDATA { CbSize = (uint)Marshal.SizeOf<APPBARDATA>() };
        SHAppBarMessage(ABM_GETTASKBARPOS, ref data);
        var rect = new Rect(data.Rc.Left, data.Rc.Top, data.Rc.Right, data.Rc.Bottom);

        var stateData = new APPBARDATA { CbSize = (uint)Marshal.SizeOf<APPBARDATA>() };
        uint stateValue = (uint)SHAppBarMessage(ABM_GETSTATE, ref stateData);
        bool autoHide = (stateValue & ABS_AUTOHIDE) != 0;

        var settings = new UISettings();
        Color background = settings.GetColorValue(UIColorType.Background);
        bool isDark = (0.2126 * background.R + 0.7152 * background.G + 0.0722 * background.B) < 128;
        Color accent = settings.GetColorValue(UIColorType.AccentColor);

        Color bar = isDark
            ? Blend(Color.FromArgb(255, 24, 28, 38), accent, 0.08f)
            : Blend(Color.FromArgb(255, 243, 247, 250), accent, 0.08f);

        return new Info(rect, data.UEdge, autoHide, isDark, accent, bar);
    }

    private static Color Blend(Color baseColor, Color overlay, float amount)
    {
        float t = Math.Clamp(amount, 0f, 1f);
        return Color.FromArgb(
            255,
            (byte)(baseColor.R + (overlay.R - baseColor.R) * t),
            (byte)(baseColor.G + (overlay.G - baseColor.G) * t),
            (byte)(baseColor.B + (overlay.B - baseColor.B) * t));
    }
}
