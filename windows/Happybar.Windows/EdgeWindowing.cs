using System;
using System.Runtime.InteropServices;
using Microsoft.UI.Windowing;
using Windows.Graphics;

namespace Happybar.Windows;

internal enum HappybarTab { YouTube, Files, Shelf, Clipboard }

internal static class EdgeWindowing
{
    internal const int HandleWidth = 214;
    internal const int HandleHeight = 44;
    internal const int RightMargin = 24;
    private const int TopMargin = 12;
    private const uint NoSize = 0x0001;
    private const uint NoActivate = 0x0010;
    private const uint NoOwnerZOrder = 0x0200;
    private const int DwmBorderColor = 34;
    private const uint DwmColorNone = 0xFFFFFFFE;

    internal static void Configure(AppWindow window, IntPtr hwnd)
    {
        var presenter = OverlappedPresenter.Create();
        presenter.SetBorderAndTitleBar(false, false);
        presenter.IsResizable = false;
        presenter.IsMinimizable = false;
        presenter.IsMaximizable = false;
        presenter.IsAlwaysOnTop = true;
        window.SetPresenter(presenter);
        window.IsShownInSwitchers = false;
        uint noBorder = DwmColorNone;
        DwmSetWindowAttribute(hwnd, DwmBorderColor, ref noBorder, sizeof(uint));
    }

    internal static RectInt32 GetBounds(IntPtr hwnd, int widthDip, int heightDip, int rightOffsetDip = 0)
    {
        uint dpi = GetDpiForWindow(hwnd);
        double scale = dpi == 0 ? 1 : dpi / 96.0;
        var display = DisplayArea.Primary;
        var screen = display.OuterBounds;
        var work = display.WorkArea;
        int margin = (int)Math.Round(TopMargin * scale);
        int rightOffset = (int)Math.Round(rightOffsetDip * scale);
        int width = Math.Min(screen.Width - rightOffset, (int)Math.Round(widthDip * scale));
        int height = Math.Min(work.Height - margin, (int)Math.Round(heightDip * scale));
        return new RectInt32(screen.X + screen.Width - rightOffset - width, screen.Y + work.Y + margin, width, height);
    }

    /// Bounds anchored to the bottom-right of the work area (i.e. sitting
    /// flush on top of the taskbar, never inside it). `bottomOffsetDip`
    /// stacks windows upward (handle -> toolbar panel -> section panel is
    /// one window whose height grows, so offsets are 0 or HandleHeight).
    internal static RectInt32 GetBottomBounds(IntPtr hwnd, int widthDip, int heightDip, int rightMarginDip, int bottomOffsetDip = 0)
    {
        uint dpi = GetDpiForWindow(hwnd);
        double scale = dpi == 0 ? 1 : dpi / 96.0;
        var work = DisplayArea.Primary.WorkArea;
        int margin = (int)Math.Round(rightMarginDip * scale);
        int bottomOffset = (int)Math.Round(bottomOffsetDip * scale);
        int width = Math.Min(work.Width - margin, (int)Math.Round(widthDip * scale));
        int height = Math.Min(work.Height - bottomOffset, (int)Math.Round(heightDip * scale));
        return new RectInt32(
            work.X + work.Width - margin - width,
            work.Y + work.Height - bottomOffset - height,
            width, height);
    }

    internal static bool HasDisplayOnRight(int edge)
    {
        var displays = DisplayArea.FindAll();
        for (int index = 0; index < displays.Count; index++)
        {
            var display = displays[index];
            if (!display.IsPrimary && display.OuterBounds.X >= edge) return true;
        }
        return false;
    }

    internal static void MoveDrawer(IntPtr hwnd, IntPtr rail, int x, int y) =>
        SetWindowPos(hwnd, rail, x, y, 0, 0, NoSize | NoActivate | NoOwnerZOrder);

    internal static bool ContainsPointer(RectInt32 bounds) =>
        GetCursorPos(out var cursor) && cursor.X >= bounds.X && cursor.X < bounds.X + bounds.Width &&
        cursor.Y >= bounds.Y && cursor.Y < bounds.Y + bounds.Height;

    internal static void ClipRail(IntPtr hwnd, int left, int right, int height, int diameter)
    {
        // Extend the rounded rectangle past the window so only the inner corners are rounded.
        ApplyRegion(hwnd, CreateRoundRectRgn(left, 0, right + diameter, height, diameter, diameter));
    }

    internal static void ClipDrawerToScreen(IntPtr hwnd, int visibleWidth, int height) =>
        ApplyRegion(hwnd, CreateRectRgn(0, 0, visibleWidth, height));

    internal static void ClearClip(IntPtr hwnd) => SetWindowRgn(hwnd, IntPtr.Zero, true);

    private static void ApplyRegion(IntPtr hwnd, IntPtr region)
    {
        // Windows takes ownership of the region only when SetWindowRgn succeeds.
        if (region != IntPtr.Zero && SetWindowRgn(hwnd, region, true) == 0) DeleteObject(region);
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct Point
    {
        public int X;
        public int Y;
    }

    [DllImport("user32.dll")]
    private static extern uint GetDpiForWindow(IntPtr hwnd);

    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref uint value, int size);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetCursorPos(out Point point);

    [DllImport("user32.dll")]
    private static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y, int width, int height, uint flags);

    [DllImport("user32.dll")]
    private static extern int SetWindowRgn(IntPtr hwnd, IntPtr region, [MarshalAs(UnmanagedType.Bool)] bool redraw);

    [DllImport("gdi32.dll")]
    private static extern IntPtr CreateRoundRectRgn(int left, int top, int right, int bottom, int width, int height);

    [DllImport("gdi32.dll")]
    private static extern IntPtr CreateRectRgn(int left, int top, int right, int bottom);

    [DllImport("gdi32.dll")]
    private static extern bool DeleteObject(IntPtr handle);
}
