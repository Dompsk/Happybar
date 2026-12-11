using System;
using System.Collections.Generic;
using System.IO;
using System.Threading.Tasks;
using Windows.ApplicationModel.DataTransfer;
using Windows.Storage;
using WinRT.Interop;

namespace Happybar.Windows.Services;

/// <summary>
/// Shares files through the Windows share UI (the closest equivalent to
/// AirDrop available to desktop apps; Nearby Sharing appears there when
/// enabled on both machines).
/// </summary>
public static class ShareService
{
    public static async Task ShareFilesAsync(IntPtr hwnd, IEnumerable<string> paths)
    {
        var files = new List<IStorageItem>();
        foreach (string path in paths)
        {
            try
            {
                if (File.Exists(path))
                    files.Add(await StorageFile.GetFileFromPathAsync(path));
            }
            catch
            {
                // Skip files that vanished or cannot be shared.
            }
        }
        if (files.Count == 0) return;

        var manager = DataTransferManagerHelper.CreateForWindow(hwnd);
        void OnRequested(DataTransferManager sender, DataRequestedEventArgs args)
        {
            manager.DataRequested -= OnRequested;
            var request = args.Request;
            request.Data.Properties.Title = "Happybar";
            request.Data.SetStorageItems(files, readOnly: true);
        }
        manager.DataRequested += OnRequested;
        DataTransferManager.ShowShareUIForWindow(hwnd);
    }
}
