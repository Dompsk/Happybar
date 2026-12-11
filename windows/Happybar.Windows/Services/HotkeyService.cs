using System;
using System.Runtime.InteropServices;

namespace Happybar.Windows.Services;

/// <summary>
/// Global hotkeys via RegisterHotKey + a window subclass that intercepts
/// WM_HOTKEY (WinUI apps have no message loop hook of their own, so we
/// subclass the panel/strip window proc). Alt+Space toggles the panel;
/// Alt+1..5 jump to tabs (registration happens in PanelWindow).
/// </summary>
public sealed class HotkeyService : IDisposable
{
    public const uint MOD_ALT = 0x0001;
    public const uint VK_SPACE = 0x20;

    private const uint WM_HOTKEY = 0x0312;

    private delegate IntPtr SubclassProc(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam, IntPtr uIdSubclass, IntPtr dwRefData);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UnregisterHotKey(IntPtr hWnd, int id);

    [DllImport("comctl32.dll", SetLastError = true)]
    private static extern bool SetWindowSubclass(IntPtr hWnd, SubclassProc pfnSubclass, UIntPtr uIdSubclass, IntPtr dwRefData);

    [DllImport("comctl32.dll")]
    private static extern bool RemoveWindowSubclass(IntPtr hWnd, SubclassProc pfnSubclass, UIntPtr uIdSubclass);

    [DllImport("comctl32.dll")]
    private static extern IntPtr DefSubclassProc(IntPtr hWnd, uint uMsg, IntPtr wParam, IntPtr lParam);

    private IntPtr _hwnd;
    private SubclassProc? _proc; // kept alive for the subclass
    private readonly System.Collections.Generic.HashSet<int> _registered = new();

    public event Action<int>? HotkeyPressed;

    public bool Attach(IntPtr hwnd)
    {
        _hwnd = hwnd;
        _proc = SubclassCallback;
        return SetWindowSubclass(hwnd, _proc, UIntPtr.Zero, IntPtr.Zero);
    }

    public bool Register(int id, uint modifiers, uint virtualKey)
    {
        bool ok = RegisterHotKey(_hwnd, id, modifiers, virtualKey);
        if (ok) _registered.Add(id);
        return ok;
    }

    private IntPtr SubclassCallback(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam, IntPtr uIdSubclass, IntPtr dwRefData)
    {
        if (msg == WM_HOTKEY)
        {
            HotkeyPressed?.Invoke(wParam.ToInt32());
            return IntPtr.Zero;
        }
        return DefSubclassProc(hWnd, msg, wParam, lParam);
    }

    public void Dispose()
    {
        foreach (int id in _registered)
            UnregisterHotKey(_hwnd, id);
        _registered.Clear();
        if (_hwnd != IntPtr.Zero && _proc != null)
            RemoveWindowSubclass(_hwnd, _proc, UIntPtr.Zero);
    }
}
