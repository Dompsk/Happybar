using System;
using System.IO;

namespace Happybar.Windows.Services;

public sealed record FileItem(string Name, string FullPath, long Size, DateTime Modified, bool IsImage, bool IsVideo)
{
    public static FileItem FromFile(FileInfo file, bool isImage, bool isVideo) =>
        new(file.Name, file.FullName, file.Length, file.LastWriteTime, isImage, isVideo);
}
