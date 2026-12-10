using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Xml;
using Godot;
using PDFtoImage;
using SkiaSharp;
using Dictionary = Godot.Collections.Dictionary;

// Local desktop print pipeline. Only explicitly selected printable file types enter
// this worker. No Godot objects are constructed on its background thread.
[GlobalClass]
public partial class CampusPrintRenderer : RefCounted
{
    public const int PageLimit = 100;
    private const long InputLimit = 64L * 1024 * 1024;
    private const long OutputLimit = 160L * 1024 * 1024;
    private const int TextLimit = 350_000;
    private static readonly HashSet<string> Office = new(StringComparer.OrdinalIgnoreCase)
    { ".doc", ".docx", ".odt", ".rtf", ".ppt", ".pptx", ".odp", ".xls", ".xlsx", ".ods" };
    private static readonly HashSet<string> Pictures = new(StringComparer.OrdinalIgnoreCase)
    { ".png", ".jpg", ".jpeg", ".webp", ".bmp" };
    private static readonly HashSet<string> TextFiles = new(StringComparer.OrdinalIgnoreCase)
    { ".txt", ".md", ".csv", ".tsv", ".log" };
    private record Result(int Pages, string Mode, string Error);
    private Task<Result> _job;
    private CancellationTokenSource _cancellation;

    public bool Begin(string source, string destination)
    {
        if (_job != null) return false;
        _cancellation = new CancellationTokenSource();
        var token = _cancellation.Token;
        _job = Task.Run(() => Render(source, destination, token));
        return true;
    }

    public void Cancel() => _cancellation?.Cancel();

    public Dictionary Poll()
    {
        if (_job == null) return new Dictionary { ["done"] = false };
        if (!_job.IsCompleted) return new Dictionary { ["done"] = false };
        var result = _job.GetAwaiter().GetResult();
        _job = null;
        _cancellation.Dispose();
        _cancellation = null;
        return new Dictionary { ["done"] = true, ["pages"] = result.Pages,
            ["mode"] = result.Mode, ["error"] = result.Error };
    }

    private static Result Render(string source, string destination, CancellationToken token)
    {
        string staging = destination + ".pending-" + Guid.NewGuid().ToString("N");
        try
        {
            if (!File.Exists(source)) throw new InvalidDataException("The selected file is unavailable.");
            string extension = Path.GetExtension(source).ToLowerInvariant();
            if (extension != ".pdf" && !Office.Contains(extension) &&
                !Pictures.Contains(extension) && !TextFiles.Contains(extension))
                throw new InvalidDataException("That file type is not printable. Choose a PDF, Office document, supported image, or plain text file.");
            if (new FileInfo(source).Length is <= 0 or > InputLimit)
                throw new InvalidDataException("Choose a nonempty file no larger than 64 MB.");
            Directory.CreateDirectory(staging);
            string localSource = Path.Combine(staging, "source" + extension);
            using (var input = File.OpenRead(source))
            {
                if (input.Length is <= 0 or > InputLimit)
                    throw new InvalidDataException("The selected file exceeds the size limit.");
                using var output = File.Create(localSource);
                byte[] buffer = new byte[64 * 1024];
                long total = 0;
                int length;
                while ((length = input.Read(buffer)) > 0)
                {
                    token.ThrowIfCancellationRequested();
                    total += length;
                    if (total > InputLimit) throw new InvalidDataException("The selected file exceeds the size limit.");
                    output.Write(buffer, 0, length);
                }
            }
            int pages;
            string mode;
            if (extension == ".pdf")
            {
                pages = RenderPdf(localSource, staging, token);
                mode = "layout";
            }
            else if (Pictures.Contains(extension))
            {
                RenderPicture(localSource, Path.Combine(staging, "0000.png"));
                pages = 1;
                mode = "layout";
            }
            else if (TextFiles.Contains(extension))
            {
                pages = RenderText(ReadText(localSource), staging, token);
                mode = "text";
            }
            else
            {
                string office = FindOffice();
                if (office.Length > 0)
                {
                    string pdf = ConvertOffice(office, localSource, staging, token);
                    pages = RenderPdf(pdf, staging, token);
                    File.Delete(pdf);
                    mode = "layout";
                }
                else if (extension == ".docx" || extension == ".odt")
                {
                    pages = RenderText(ReadOfficeText(localSource, extension), staging, token);
                    mode = "text";
                }
                else
                    throw new InvalidDataException("This Office format requires LibreOffice installed on this computer. Install it or save the document as PDF and try again.");
            }
            File.Delete(localSource);
            token.ThrowIfCancellationRequested();
            if (pages < 1 || pages > PageLimit) throw new InvalidDataException("A printout must contain 1–100 pages.");
            long bytes = 0;
            foreach (string path in Directory.EnumerateFiles(staging))
            {
                bytes += new FileInfo(path).Length;
                if (bytes > OutputLimit) throw new InvalidDataException("The rendered printout exceeds 160 MB.");
            }
            token.ThrowIfCancellationRequested();
            Directory.Move(staging, destination);
            return new Result(pages, mode, "");
        }
        catch (OperationCanceledException) { return new Result(0, "", "Printing cancelled."); }
        catch (InvalidDataException e) { return new Result(0, "", e.Message); }
        catch (DllNotFoundException) { return new Result(0, "", "The PDF or image renderer is unavailable on this installation."); }
        catch (Exception) { return new Result(0, "", "The file could not be rendered. It may be damaged, encrypted, unsupported, or inaccessible. Try exporting it as PDF."); }
        finally
        {
            try { if (Directory.Exists(staging)) Directory.Delete(staging, true); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
    }

    private static int RenderPdf(string path, string output, CancellationToken token)
    {
        using var stream = File.OpenRead(path);
        int count = Conversion.GetPageCount(stream, leaveOpen: true);
        if (count is < 1 or > PageLimit) throw new InvalidDataException("PDFs must contain 1–100 pages.");
        stream.Position = 0;
        var sizes = Conversion.GetPageSizes(stream, leaveOpen: true);
        long outputBytes = 0;
        for (int i = 0; i < count; i++)
        {
            token.ThrowIfCancellationRequested();
            var size = sizes[i];
            if (!float.IsFinite(size.Width) || !float.IsFinite(size.Height) || size.Width <= 0 || size.Height <= 0)
                throw new InvalidDataException("The PDF has an invalid page size.");
            double scale = Math.Min(2.0, Math.Min(1800.0 / size.Width, 2300.0 / size.Height));
            int width = Math.Max(1, (int)Math.Round(size.Width * scale));
            int height = Math.Max(1, (int)Math.Round(size.Height * scale));
            string file = Path.Combine(output, $"{i:D4}.png");
            stream.Position = 0;
            Conversion.SavePng(file, stream, page: i, leaveOpen: true,
                options: new RenderOptions(Width: width, Height: height, WithAnnotations: true));
            outputBytes += new FileInfo(file).Length;
            if (outputBytes > OutputLimit) throw new InvalidDataException("The rendered printout exceeds 160 MB.");
        }
        return count;
    }

    private static void RenderPicture(string source, string output)
    {
        using var stream = File.OpenRead(source);
        using var codec = SKCodec.Create(stream);
        if (codec == null || codec.Info.Width <= 0 || codec.Info.Height <= 0 ||
            (long)codec.Info.Width * codec.Info.Height > 24_000_000 ||
            codec.Info.Width > 8192 || codec.Info.Height > 8192)
            throw new InvalidDataException("Choose a valid image no larger than 24 megapixels.");
        using var bitmap = SKBitmap.Decode(codec);
        if (bitmap == null) throw new InvalidDataException("The image could not be decoded.");
        double scale = Math.Min(1.0, Math.Min(1800.0 / bitmap.Width, 2300.0 / bitmap.Height));
        using var resized = new SKBitmap(Math.Max(1, (int)Math.Round(bitmap.Width * scale)),
            Math.Max(1, (int)Math.Round(bitmap.Height * scale)));
        using (var canvas = new SKCanvas(resized))
        {
            canvas.Clear(SKColors.White);
            canvas.DrawBitmap(bitmap, new SKRect(0, 0, resized.Width, resized.Height));
        }
        using var data = resized.Encode(SKEncodedImageFormat.Png, 100);
        if (data == null) throw new InvalidDataException("The image could not be encoded.");
        using var file = File.Create(output);
        data.SaveTo(file);
    }

    private static string ReadText(string path)
    {
        using var reader = new StreamReader(path, new UTF8Encoding(false, true), detectEncodingFromByteOrderMarks: true);
        var text = new StringBuilder();
        char[] buffer = new char[4096];
        int count;
        while ((count = reader.Read(buffer, 0, buffer.Length)) > 0)
        {
            text.Append(buffer, 0, count);
            if (text.Length > TextLimit) throw new InvalidDataException("The plain text exceeds the print limit.");
        }
        return text.ToString();
    }

    // Text-only fallback when LibreOffice is not available. External XML entities,
    // attachments, relationship targets, macros and embedded objects are not read.
    private static string ReadOfficeText(string path, string extension)
    {
        using var archive = ZipFile.OpenRead(path);
        var entry = archive.GetEntry(extension == ".docx" ? "word/document.xml" : "content.xml");
        if (entry == null || entry.Length > 4 * 1024 * 1024)
            throw new InvalidDataException("The Office document is invalid or too large for text-only printing.");
        using var reader = XmlReader.Create(entry.Open(), new XmlReaderSettings
        {
            DtdProcessing = DtdProcessing.Prohibit, XmlResolver = null,
            MaxCharactersInDocument = 4 * 1024 * 1024, CloseInput = true
        });
        var result = new StringBuilder();
        bool insideWordText = false;
        while (reader.Read())
        {
            if (extension == ".docx")
            {
                if (reader.NodeType == XmlNodeType.Element && reader.LocalName == "t" &&
                    reader.NamespaceURI.Contains("wordprocessingml"))
                    insideWordText = !reader.IsEmptyElement;
                else if (reader.NodeType == XmlNodeType.EndElement && reader.LocalName == "t") insideWordText = false;
                else if (insideWordText && reader.NodeType == XmlNodeType.Text) result.Append(reader.Value);
                else if (reader.NodeType == XmlNodeType.EndElement && reader.LocalName == "p") result.AppendLine();
                else if (reader.NodeType == XmlNodeType.Element && reader.LocalName == "tab") result.Append('\t');
                else if (reader.NodeType == XmlNodeType.Element && reader.LocalName == "br")
                    result.Append(reader.GetAttribute("type", "http://schemas.openxmlformats.org/wordprocessingml/2006/main") == "page" ? '\f' : '\n');
            }
            else
            {
                if (reader.NodeType == XmlNodeType.Text) result.Append(reader.Value);
                else if (reader.NodeType == XmlNodeType.EndElement && reader.LocalName is "p" or "h") result.AppendLine();
                else if (reader.NodeType == XmlNodeType.Element && reader.LocalName == "line-break") result.AppendLine();
            }
            if (result.Length > TextLimit) throw new InvalidDataException("The document exceeds the text-only print limit.");
        }
        return result.ToString();
    }

    private static int RenderText(string text, string output, CancellationToken token)
    {
        var lines = new List<string>();
        int page = 0;
        void Save()
        {
            token.ThrowIfCancellationRequested();
            if (page >= PageLimit) throw new InvalidDataException("The document exceeds 100 printable pages.");
            File.WriteAllText(Path.Combine(output, $"{page++:D4}.txt"), string.Join("\n", lines), new UTF8Encoding(false));
            lines.Clear();
        }
        void Add(string line)
        {
            if (lines.Count == 48) Save();
            lines.Add(line);
        }
        string normalized = text.Replace("\r\n", "\n").Replace('\r', '\n').Replace("\t", "    ");
        var sections = normalized.Split('\f');
        for (int s = 0; s < sections.Length; s++)
        {
            foreach (string line in sections[s].Split('\n'))
            {
                if (line.Length == 0) { Add(""); continue; }
                int offset = 0;
                while (offset < line.Length)
                {
                    int take = Math.Min(72, line.Length - offset);
                    if (offset + take < line.Length)
                    {
                        int space = line.LastIndexOf(' ', offset + take - 1, take);
                        if (space > offset) take = space - offset + 1;
                        if (char.IsHighSurrogate(line[offset + take - 1])) take--;
                    }
                    Add(line.Substring(offset, take));
                    offset += take;
                }
            }
            if (s + 1 < sections.Length || lines.Count > 0 || page == 0) Save();
        }
        return page;
    }

    private static string FindOffice()
    {
        var candidates = OperatingSystem.IsWindows()
            ? new[] { Path.Combine(System.Environment.GetFolderPath(System.Environment.SpecialFolder.ProgramFiles), "LibreOffice", "program", "soffice.exe"),
                Path.Combine(System.Environment.GetFolderPath(System.Environment.SpecialFolder.ProgramFilesX86), "LibreOffice", "program", "soffice.exe") }
            : new[] { "/usr/bin/libreoffice", "/usr/bin/soffice", "/Applications/LibreOffice.app/Contents/MacOS/soffice" };
        foreach (string candidate in candidates)
        {
            if (!Path.IsPathFullyQualified(candidate)) continue;
            if (OperatingSystem.IsWindows())
            {
                string console = Path.ChangeExtension(candidate, ".com");
                if (File.Exists(console)) return console;
            }
            if (File.Exists(candidate)) return candidate;
        }
        return "";
    }

    private static string ConvertOffice(string executable, string source, string directory, CancellationToken token)
    {
        string profile = Path.Combine(directory, "office-profile");
        Directory.CreateDirectory(Path.Combine(profile, "user"));
        // Never join the player's active LibreOffice process/profile. Use highest
        // macro security and disable automatic external document link updates.
        File.WriteAllText(Path.Combine(profile, "user", "registrymodifications.xcu"),
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?><oor:items xmlns:oor=\"http://openoffice.org/2001/registry\">" +
            "<item oor:path=\"/org.openoffice.Office.Common/Security/Scripting\"><prop oor:name=\"MacroSecurityLevel\" oor:op=\"fuse\"><value>3</value></prop></item>" +
            "<item oor:path=\"/org.openoffice.Office.Writer/Content/Update\"><prop oor:name=\"Link\" oor:op=\"fuse\"><value>0</value></prop></item>" +
            "<item oor:path=\"/org.openoffice.Office.Calc/Content/Update\"><prop oor:name=\"Link\" oor:op=\"fuse\"><value>2</value></prop></item></oor:items>");
        var start = new ProcessStartInfo(executable) { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true };
        foreach (string arg in new[] { "-env:UserInstallation=" + new Uri(profile + Path.DirectorySeparatorChar).AbsoluteUri,
            "--headless", "--nologo", "--nodefault", "--norestore", "--nofirststartwizard",
            "--convert-to", "pdf", "--outdir", directory, source })
            start.ArgumentList.Add(arg);
        using var process = Process.Start(start) ?? throw new InvalidDataException("LibreOffice could not start.");
        process.OutputDataReceived += (_, _) => { };
        process.ErrorDataReceived += (_, _) => { };
        process.BeginOutputReadLine();
        process.BeginErrorReadLine();
        var timer = Stopwatch.StartNew();
        try
        {
            while (!process.WaitForExit(250))
            {
                token.ThrowIfCancellationRequested();
                if (timer.Elapsed.TotalSeconds > 90) throw new InvalidDataException("Office conversion timed out. Save the file as PDF instead.");
            }
            string pdf = Path.Combine(directory, Path.GetFileNameWithoutExtension(source) + ".pdf");
            if (process.ExitCode != 0 || !File.Exists(pdf) || new FileInfo(pdf).Length > InputLimit)
                throw new InvalidDataException("LibreOffice could not convert this document. Save it as PDF and try again.");
            return pdf;
        }
        finally
        {
            if (!process.HasExited)
            {
                try { process.Kill(entireProcessTree: true); process.WaitForExit(5000); }
                catch (InvalidOperationException) { }
            }
            if (Directory.Exists(profile)) Directory.Delete(profile, true);
        }
    }
}
