#nullable enable
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Text.Json;
using System.Security.Cryptography;
using Godot;
using GDictionary = Godot.Collections.Dictionary;

/// <summary>Reads diagnostic data, never scripts or engine resources. Every
/// stream is bounded while decompressing; ZIP directory size claims are not
/// trusted. Nothing is extracted to a caller-controlled filesystem path.</summary>
public partial class AnimationDebugArchive : RefCounted
{
    public const int MaxEntries = 1024;
    public const long MaxArchiveBytes = 128L * 1024 * 1024;
    public const long MaxTotalBytes = 192L * 1024 * 1024;
    public const int MaxEntryBytes = 16 * 1024 * 1024;
    public const int MaxJsonNodes = 1_000_000;
    public const int MaxTotalJsonNodes = 4_000_000;
    private static readonly UTF8Encoding StrictUtf8 = new(false, true);

    public GDictionary ReadPackage(string path)
    {
        try
        {
            using var input = new FileStream(path, FileMode.Open, System.IO.FileAccess.Read, FileShare.Read);
            if (input.Length < 22 || input.Length > MaxArchiveBytes)
                return Failure("archive_size", "The ZIP is empty or exceeds the 128 MiB archive limit.");
            using var zip = new ZipArchive(input, ZipArchiveMode.Read, false);
            if (zip.Entries.Count == 0 || zip.Entries.Count > MaxEntries)
                return Failure("entry_count", "The diagnostic ZIP has too many entries.");
            var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            long declaredTotal = 0;
            foreach (var entry in zip.Entries)
            {
                if (!SafeName(entry.FullName) || !names.Add(entry.FullName))
                    return Failure("unsafe_path", "Unsafe, duplicate or ambiguous ZIP entry name.");
                // Reject links and non-regular Unix file types. Windows files
                // normally leave the high mode bits at zero.
                int kind = (entry.ExternalAttributes >> 16) & 0xF000;
                if (kind != 0 && kind != 0x8000)
                    return Failure("entry_type", "Only ordinary diagnostic files are accepted.");
                if (entry.Length < 0 || entry.Length > MaxEntryBytes || entry.CompressedLength > MaxArchiveBytes)
                    return Failure("entry_size", "A diagnostic entry exceeds the 16 MiB file limit.");
                declaredTotal = checked(declaredTotal + entry.Length);
                if (declaredTotal > MaxTotalBytes)
                    return Failure("expanded_size", "The ZIP exceeds the 192 MiB expanded limit.");
            }
            if (!names.Contains("manifest.json") || !names.Contains("animation.json") || !names.Contains("timeline.json"))
                return Failure("missing_required_file", "The ZIP needs manifest.json, animation.json and timeline.json.");
            var files = new GDictionary();
            var images = new GDictionary();
            var inventory = new GDictionary();
            long actualTotal = 0;
            int totalJsonNodes = 0;
            var buffer = new byte[65536];
            foreach (var entry in zip.Entries)
            {
                using var source = entry.Open();
                using var output = new MemoryStream((int)Math.Min(entry.Length, 1024 * 1024));
                int read;
                while ((read = source.Read(buffer, 0, buffer.Length)) != 0)
                {
                    actualTotal += read;
                    if (output.Length + read > MaxEntryBytes || actualTotal > MaxTotalBytes)
                        return Failure("decompression_limit", "Expanded ZIP data exceeds the safe limit.");
                    output.Write(buffer, 0, read);
                }
                if (output.Length != entry.Length)
                    return Failure("length_mismatch", "A ZIP entry's actual length disagrees with its directory.");
                byte[] data = output.ToArray();
                inventory[entry.FullName] = new GDictionary { ["bytes"] = data.Length,
                    ["sha256"] = Convert.ToHexString(SHA256.HashData(data)).ToLowerInvariant() };
                string extension = Path.GetExtension(entry.FullName).ToLowerInvariant();
                if (extension is ".png" or ".jpg" or ".jpeg")
                {
                    if (!ImageSize(data, out int width, out int height) || width < 1 || height < 1 ||
                        width > 4096 || height > 8192 || (long)width * height > 20_000_000)
                        return Failure("image_size", "An image has invalid or excessive dimensions.");
                    images[entry.FullName] = new GDictionary { ["width"] = width, ["height"] = height, ["bytes"] = data };
                }
                else if (extension is ".json" or ".txt")
                {
                    if (extension == ".json")
                    {
                        // Scan before Godot creates Variant arrays/dictionaries.
                        // A small compressed flat array can otherwise allocate
                        // millions of engine objects despite the byte limit.
                        string? error = ValidateJson(data, ref totalJsonNodes);
                        if (error != null) return Failure("json_structure", error);
                    }
                    files[entry.FullName] = StrictUtf8.GetString(data);
                }
                // HTML and optional video are deliberately NOT loaded/opened.
                // The importer builds its own viewer from validated data.
            }
            return new GDictionary { ["ok"] = true, ["files"] = files, ["images"] = images,
                ["inventory"] = inventory, ["expanded_bytes"] = actualTotal, ["entries"] = names.Count };
        }
        catch (Exception error) when (error is IOException or InvalidDataException or ArgumentException or
            UnauthorizedAccessException or NotSupportedException or OverflowException or JsonException)
        {
            return Failure("invalid_archive", "The diagnostic ZIP could not be read safely: " + error.GetType().Name);
        }
    }

    private static string? ValidateJson(byte[] data, ref int totalNodes)
    {
        var reader = new Utf8JsonReader(data, new JsonReaderOptions { MaxDepth = 64 });
        int nodes = 0;
        while (reader.Read())
        {
            if (reader.TokenType is JsonTokenType.EndArray or JsonTokenType.EndObject or JsonTokenType.PropertyName)
                continue;
            if (++nodes > MaxJsonNodes || ++totalNodes > MaxTotalJsonNodes)
                return "Diagnostic JSON exceeds its bounded node count.";
            if (reader.TokenType == JsonTokenType.Number &&
                (!reader.TryGetDouble(out double number) || !double.IsFinite(number)))
                return "Diagnostic JSON contains a non-finite numeric value.";
        }
        return nodes == 0 ? "Diagnostic JSON is empty." : null;
    }

    public static bool SafeName(string name)
    {
        if (string.IsNullOrWhiteSpace(name) || name.Length > 200 || name[0] == '/' || name.EndsWith('/') ||
            name.Contains('\\') || name.Contains(':') || name.Contains('%') || name.Contains('\0')) return false;
        foreach (char c in name) if (c < 32 || c > 126) return false;
        foreach (string part in name.Split('/')) if (part is "" or "." or ".." || part.EndsWith('.') || part.EndsWith(' ')) return false;
        string extension = Path.GetExtension(name).ToLowerInvariant();
        return extension is ".json" or ".txt" or ".png" or ".jpg" or ".jpeg" or ".html" or ".mp4";
    }

    private static bool ImageSize(byte[] data, out int width, out int height)
    {
        width = height = 0;
        if (data.Length >= 24 && data[0] == 137 && data[1] == 80 && data[2] == 78 && data[3] == 71 &&
            data[4] == 13 && data[5] == 10 && data[6] == 26 && data[7] == 10 &&
            data[12] == 73 && data[13] == 72 && data[14] == 68 && data[15] == 82)
        {
            width = System.Buffers.Binary.BinaryPrimitives.ReadInt32BigEndian(data.AsSpan(16, 4));
            height = System.Buffers.Binary.BinaryPrimitives.ReadInt32BigEndian(data.AsSpan(20, 4));
            return true;
        }
        if (data.Length < 4 || data[0] != 255 || data[1] != 216) return false;
        int at = 2;
        while (at + 3 < data.Length)
        {
            if (data[at++] != 255) return false;
            while (at < data.Length && data[at] == 255) at++;
            if (at >= data.Length) return false;
            int marker = data[at++];
            if (marker is 0xD9 or 0xDA) return false;
            if (marker == 0x01 || marker >= 0xD0 && marker <= 0xD7) continue;
            if (at + 1 >= data.Length) return false;
            int size = data[at] * 256 + data[at + 1];
            if (size < 2 || at + size > data.Length) return false;
            if (marker >= 0xC0 && marker <= 0xCF && marker is not (0xC4 or 0xC8 or 0xCC))
            {
                if (size < 8) return false;
                height = data[at + 3] * 256 + data[at + 4];
                width = data[at + 5] * 256 + data[at + 6];
                return true;
            }
            at += size;
        }
        return false;
    }

    private static GDictionary Failure(string code, string error) => new() { ["ok"] = false, ["code"] = code, ["error"] = error };
}
