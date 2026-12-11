using System;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace Happybar.Windows.Services;

/// <summary>
/// Resolves the user's real shell folders (Downloads, Pictures, Videos,
/// Desktop) via SHGetKnownFolderPath, which honours shell-folder
/// redirection (OneDrive Known Folder Move, moved Pictures/Videos, ...).
/// Falls back to the User Shell Folders registry values, then to the
/// conventional %USERPROFILE% locations.
/// </summary>
public static class KnownFolders
{
    private static readonly Guid FolderIdDownloads = new("374DE290-123F-4C5C-9164-39C4E4FDA5E4");
    private static readonly Guid FolderIdPictures = new("B4BFCC3A-DB2F-4C92-B23F-B636498B62F4");
    private static readonly Guid FolderIdVideos = new("18989B1D-99B5-455B-841C-AB7C74E4D98B");
    private static readonly Guid FolderIdDesktop = new("BC30309A-6162-4D97-8AD2-69556F04DFA9");

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    private static extern int SHGetKnownFolderPath(ref Guid rfid, uint dwFlags, IntPtr hToken, out IntPtr ppszPath);

    public static string Downloads => Resolve(FolderIdDownloads, FolderIdDownloads.ToString("B"), "Downloads");
    public static string Pictures => Resolve(FolderIdPictures, "My Pictures", "Pictures");
    public static string Videos => Resolve(FolderIdVideos, "My Video", "Videos");
    public static string Desktop => Resolve(FolderIdDesktop, "Desktop", "Desktop");

    private static string Resolve(Guid folderId, string registryValueName, string fallbackSubfolder)
    {
        // 1) Known-folder API (redirection aware).
        try
        {
            IntPtr pathPtr = IntPtr.Zero;
            if (SHGetKnownFolderPath(ref folderId, 0, IntPtr.Zero, out pathPtr) == 0 && pathPtr != IntPtr.Zero)
            {
                string? path = Marshal.PtrToStringUni(pathPtr);
                Marshal.FreeCoTaskMem(pathPtr);
                if (!string.IsNullOrWhiteSpace(path)) return path;
            }
        }
        catch
        {
            // Fall through to registry/defaults below.
        }

        // 2) User Shell Folders registry values (may contain %USERPROFILE% etc.).
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(
                @"Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders");
            var value = key?.GetValue(registryValueName) as string;
            if (!string.IsNullOrWhiteSpace(value))
                return Environment.ExpandEnvironmentVariables(value);
        }
        catch
        {
            // Fall through to the conventional location below.
        }

        // 3) Conventional %USERPROFILE%\<folder>.
        return Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),
            fallbackSubfolder);
    }
}
