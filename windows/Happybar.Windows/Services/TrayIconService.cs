using System;
using System.Runtime.InteropServices;

namespace Happybar.Windows.Services;

/// <summary>
/// System-tray icon via Shell_NotifyIcon. The icon is attached to the
/// sparkle handle window and receives its callbacks through a window
/// subclass (tray messages arrive as WM_USER+100). Left-click toggles the
/// panel; right-click shows a small menu (Toggle / Launch at login / Quit).
/// Commands are surfaced through <see cref="CommandSelected"/>:
/// 1 = toggle panel, 2 = toggle launch-at-login, 3 = quit.
/// </summary>
public sealed class TrayIconService : IDisposable
{
    public const int CommandTogglePanel = 1;
    public const int CommandToggleStartup = 2;
    public const int CommandQuit = 3;

    private const int WM_USER = 0x0400;
    private const uint CallbackMessage = WM_USER + 100;
    private const uint WM_LBUTTONUP = 0x0202;
    private const uint WM_RBUTTONUP = 0x0205;

    private const uint NIM_ADD = 0x00000000;
    private const uint NIM_DELETE = 0x00000002;
    private const uint NIF_MESSAGE = 0x00000001;
    private const uint NIF_ICON = 0x00000002;
    private const uint NIF_TIP = 0x00000004;

    private const uint MF_STRING = 0x00000000;
    private const uint TPM_RETURNCMD = 0x0100;
    private const uint TPM_RIGHTBUTTON = 0x0002;

    private delegate IntPtr SubclassProc(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam, IntPtr uIdSubclass, IntPtr dwRefData);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct NOTIFYICONDATA
    {
        public uint CbSize;
        public IntPtr HWnd;
        public uint Uid;
        public uint Flags;
        public uint CallbackMessage;
        public IntPtr HIcon;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string SzTip;
        public uint DwState;
        public uint DwStateMask;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)] public string SzInfo;
        public uint UVersion;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string SzInfoTitle;
        public uint DwInfoFlags;
        public Guid GuidItem;
        public IntPtr HBalloonIcon;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct Point
    {
        public int X;
        public int Y;
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    private static extern bool Shell_NotifyIcon(uint dwMessage, ref NOTIFYICONDATA lpData);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr LoadIcon(IntPtr hInstance, IntPtr lpIconName);

    [DllImport("user32.dll")]
    private static extern bool GetCursorPos(out Point lpPoint);

    [DllImport("user32.dll")]
    private static extern IntPtr CreatePopupMenu();

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool AppendMenu(IntPtr hMenu, uint uFlags, UIntPtr uIDNewItem, string? lpNewItem);

    [DllImport("user32.dll")]
    private static extern uint TrackPopupMenu(IntPtr hMenu, uint uFlags, int x, int y, int nReserved, IntPtr hWnd, IntPtr prcRect);

    [DllImport("user32.dll")]
    private static extern bool DestroyMenu(IntPtr hMenu);

    [DllImport("user32.dll")]
    private static extern bool SetForegroundWindow(IntPtr hWnd);

    [DllImport("comctl32.dll", SetLastError = true)]
    private static extern bool SetWindowSubclass(IntPtr hWnd, SubclassProc pfnSubclass, UIntPtr uIdSubclass, IntPtr dwRefData);

    [DllImport("comctl32.dll")]
    private static extern bool RemoveWindowSubclass(IntPtr hWnd, SubclassProc pfnSubclass, UIntPtr uIdSubclass);

    [DllImport("comctl32.dll")]
    private static extern IntPtr DefSubclassProc(IntPtr hWnd, uint uMsg, IntPtr wParam, IntPtr lParam);

    private IntPtr _hwnd;
    private SubclassProc? _proc;
    private bool _added;

    public event Action<int>? CommandSelected;

    public void Attach(IntPtr hwnd)
    {
        _hwnd = hwnd;
        _proc = SubclassCallback;
        SetWindowSubclass(hwnd, _proc, UIntPtr.Zero, IntPtr.Zero);
    }

    public void Add()
    {
        if (_added || _hwnd == IntPtr.Zero) return;
        var data = new NOTIFYICONDATA
        {
            CbSize = (uint)Marshal.SizeOf<NOTIFYICONDATA>(),
            HWnd = _hwnd,
            Uid = 1,
            Flags = NIF_MESSAGE | NIF_ICON | NIF_TIP,
            CallbackMessage = CallbackMessage,
            HIcon = LoadIcon(IntPtr.Zero, new IntPtr(32512)), // IDI_APPLICATION
            SzTip = "Happybar",
            SzInfo = "",
            SzInfoTitle = ""
        };
        _added = Shell_NotifyIcon(NIM_ADD, ref data);
    }

    private IntPtr SubclassCallback(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam, IntPtr uIdSubclass, IntPtr dwRefData)
    {
        if (msg == CallbackMessage)
        {
            uint mouse = (uint)lParam.ToInt64();
            if (mouse == WM_LBUTTONUP)
            {
                CommandSelected?.Invoke(CommandTogglePanel);
                return IntPtr.Zero;
            }
            if (mouse == WM_RBUTTONUP)
            {
                ShowContextMenu();
                return IntPtr.Zero;
            }
        }
        return DefSubclassProc(hWnd, msg, wParam, lParam);
    }

    private void ShowContextMenu()
    {
        IntPtr menu = CreatePopupMenu();
        if (menu == IntPtr.Zero) return;
        try
        {
            string startupLabel = StartupService.IsEnabled ? "✓ Launch at login" : "Launch at login";
            AppendMenu(menu, MF_STRING, (UIntPtr)CommandTogglePanel, "Toggle panel");
            AppendMenu(menu, MF_STRING, (UIntPtr)CommandToggleStartup, startupLabel);
            AppendMenu(menu, MF_STRING, (UIntPtr)CommandQuit, "Quit Happybar");

            GetCursorPos(out var cursor);
            SetForegroundWindow(_hwnd);
            uint command = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON,
                cursor.X, cursor.Y, 0, _hwnd, IntPtr.Zero);
            if (command != 0) CommandSelected?.Invoke((int)command);
        }
        finally
        {
            DestroyMenu(menu);
        }
    }

    public void Dispose()
    {
        if (_added)
        {
            var data = new NOTIFYICONDATA
            {
                CbSize = (uint)Marshal.SizeOf<NOTIFYICONDATA>(),
                HWnd = _hwnd,
                Uid = 1
            };
            Shell_NotifyIcon(NIM_DELETE, ref data);
            _added = false;
        }
        if (_hwnd != IntPtr.Zero && _proc != null)
            RemoveWindowSubclass(_hwnd, _proc, UIntPtr.Zero);
    }
}
