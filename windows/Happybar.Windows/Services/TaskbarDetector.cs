using System;
using System.Runtime.InteropServices;
using Windows.UI;
using Windows.UI.ViewManagement;

namespace Happybar.Windows.Services;

/// <summary>
/// Detects the Windows taskbar so the peeking strip can blend into it:
/// position/edge/height via SHAppBarMessage(ABM_GETTASKBARPOS), light/dark
/// theme and accent colour via UISettings. The strip background is derived
/// from those values, so it tracks the taskbar automatically (including
/// when the user switches theme or moves the taskbar to another edge —
/// re-query on settings/display changes and reposition).
/// </summary>
public static class TaskbarDetector
{
    public readonly record struct Rect(int Left, int Top, int Right, int Bottom)
    {
        public int Width => Right - Left;
        public int Height => Bottom - Top;
    }

    public readonly record struct Info(Rect Rect, uint Edge, bool IsDark, Color Accent, Color BarColor);

    private const uint ABM_GETTASKBARPOS = 5;
    private const uint ABE_BOTTOM = 3;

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

        var settings = new UISettings();
        Color background = settings.GetColorValue(UIColorType.Background);
        bool isDark = (0.2126 * background.R + 0.7152 * background.G + 0.0722 * background.B) < 128;
        Color accent = settings.GetColorValue(UIColorType.AccentColor);

        // Blend with the taskbar: near-opaque dark/light grey tinted
        // slightly toward the user's accent colour.
        Color bar = isDark
            ? Blend(Color.FromArgb(255, 24, 28, 38), accent, 0.08f)
            : Blend(Color.FromArgb(255, 243, 247, 250), accent, 0.08f);

        return new Info(rect, data.UEdge, isDark, accent, bar);
    }

    public static bool IsBottom => GetInfo().Edge == ABE_BOTTOM;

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
