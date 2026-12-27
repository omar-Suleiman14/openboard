using Microsoft.UI.Xaml.Media.Imaging;
using OpenBoard.Core;
using Windows.Storage.Streams;

namespace OpenBoard.App;

/// Loads an attached image for a preview, or null when the file is missing, unsafe, or too big.
static class PreviewImage
{
    private const long MaxBytes = 20 * 1024 * 1024;

    public static async Task<BitmapImage?> LoadAsync(string fullPath, int? decodePixelHeight = null)
    {
        try
        {
            if (!NoteImages.IsSafeExistingFile(fullPath)) return null;
            var info = new FileInfo(fullPath);
            if (info.Length <= 0 || info.Length > MaxBytes) return null;
            var bytes = await File.ReadAllBytesAsync(fullPath);
            using var stream = new InMemoryRandomAccessStream();
            using (var writer = new DataWriter(stream.GetOutputStreamAt(0)))
            {
                writer.WriteBytes(bytes);
                await writer.StoreAsync();
                await writer.FlushAsync();
                writer.DetachStream();
            }
            stream.Seek(0);
            var bitmap = new BitmapImage();
            if (decodePixelHeight is { } height) bitmap.DecodePixelHeight = height;
            await bitmap.SetSourceAsync(stream);
            return bitmap;
        }
        catch
        {
            return null;
        }
    }
}
