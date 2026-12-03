using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using System.Threading;
#if NET8_0_OR_GREATER
using System.Text.Json;
#else
using System.Web.Script.Serialization;
#endif

// All executable downloads originate at the pinned upstream publishers;
// LabVolt does not rehost Python, ONNX Runtime, eSpeak or model assets.
sealed class KokoroAsset
{
    public KokoroAsset() {}
    public string name { get; set; }
    public string url { get; set; }
    public string sha256 { get; set; }
    public long size { get; set; }
    public string kind { get; set; }
}
sealed class KokoroManifest
{
    public KokoroManifest() {}
    public string version { get; set; }
    public KokoroAsset[] assets { get; set; }
}
sealed class KokoroInstaller
{
    public const string Version = "kokoro-0.6.1-cpu-win64-v2";
    readonly string root;
    readonly Action<string> report;
    readonly Action<int> progress;
    string Runtime { get { return Path.Combine(root, Version); } }
    string Marker { get { return Path.Combine(root, "local-selected"); } }
    public KokoroInstaller(string root, Action<string> report, Action<int> progress)
    {
        this.root = root; this.report = report; this.progress = progress;
    }
    public static string DefaultRoot
    {
        get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "LabVolt Launcher", "optional-voices"); }
    }
    static string Resource(string name)
    {
        using (var stream = typeof(KokoroInstaller).Assembly.GetManifestResourceStream(name))
        {
            if (stream == null) throw new InvalidDataException("Missing local voice installer resource: " + name);
            using (var reader = new StreamReader(stream)) return reader.ReadToEnd();
        }
    }
    public bool Selected { get { return File.Exists(Marker); } }
    public bool Installed
    {
        get
        {
            try
            {
                var marker = Path.Combine(Runtime, "ready");
                return File.Exists(marker) && File.ReadAllText(marker).Trim() == Version &&
                    new[] { "python.exe", "worker.py", "kokoro-v1.0.onnx", "voices-v1.0.bin",
                        "Lib/site-packages/kokoro_onnx/__init__.py" }.All(name =>
                        File.Exists(Path.Combine(Runtime, name)) && new FileInfo(Path.Combine(Runtime, name)).Length > 0);
            }
            catch (IOException) { return false; }
            catch (UnauthorizedAccessException) { return false; }
        }
    }
    public void SelectLocal(bool enabled)
    {
        Directory.CreateDirectory(root);
        if (enabled) File.WriteAllText(Marker, Version); else File.Delete(Marker);
    }
    public void ApplyEnvironment(ProcessStartInfo launch)
    {
        // Explicit local selection must fail locally, never fall through to cloud.
        launch.UseShellExecute = false;
        launch.EnvironmentVariables["LABVOLT_SPEECH_PROVIDER"] = Selected ? "kokoro" : "openai";
        // Export installed asset paths even when the launcher defaults to cloud.
        launch.EnvironmentVariables["LABVOLT_KOKORO_PYTHON"] = Path.Combine(Runtime, "python.exe");
        launch.EnvironmentVariables["LABVOLT_KOKORO_WORKER"] = Path.Combine(Runtime, "worker.py");
        launch.EnvironmentVariables["LABVOLT_KOKORO_MODEL"] = Path.Combine(Runtime, "kokoro-v1.0.onnx");
        launch.EnvironmentVariables["LABVOLT_KOKORO_VOICES"] = Path.Combine(Runtime, "voices-v1.0.bin");
        launch.EnvironmentVariables["LABVOLT_KOKORO_THREADS"] = "2";
    }
    // A file lease coordinates the launcher and every running game process.
    // It is automatically released on process exit; an empty lock file is harmless.
    FileStream Acquire()
    {
        Directory.CreateDirectory(root);
        try { return new FileStream(Path.Combine(root, "install.lock"), FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None); }
        catch (IOException error) { throw new IOException("Another Kokoro installation or removal may be running. Close it or retry when it finishes.", error); }
    }
    public void Remove()
    {
        using (Acquire())
        {
            // Only delete installer-owned paths; never touch the game or saves.
            foreach (var folder in new[] { Runtime, Runtime + ".staging", Path.Combine(root, "kokoro-0.6.1-cpu-win64-v1"), Path.Combine(root, "downloads") })
                if (Directory.Exists(folder)) Directory.Delete(folder, true);
            SelectLocal(false);
        }
    }
    static KokoroManifest Manifest()
    {
#if NET8_0_OR_GREATER
        var m = JsonSerializer.Deserialize<KokoroManifest>(Resource("LabVolt.KokoroManifest"));
#else
        var m = new JavaScriptSerializer().Deserialize<KokoroManifest>(Resource("LabVolt.KokoroManifest"));
#endif
        if (m == null || m.version != Version || m.assets == null || m.assets.Length < 10 || m.assets.Length > 30)
            throw new InvalidDataException("Invalid local voice manifest.");
        var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var a in m.assets)
        {
            Uri uri;
            if (a == null || !Regex.IsMatch(a.name ?? "", @"\A[A-Za-z0-9_.-]+\z") || a.name == "." || a.name == ".." ||
                !names.Add(a.name) || !Regex.IsMatch(a.sha256 ?? "", @"\A[0-9a-f]{64}\z") ||
                a.size < 0 || a.size > 400000000 || !new[] { "python", "wheel", "model" }.Contains(a.kind) ||
                !Uri.TryCreate(a.url, UriKind.Absolute, out uri) || uri.Scheme != "https" ||
                !new[] { "www.python.org", "files.pythonhosted.org", "github.com" }.Contains(uri.Host))
                throw new InvalidDataException("Invalid pinned local voice asset.");
        }
        return m;
    }
    static bool Verified(string path, KokoroAsset a)
    {
        if (!File.Exists(path)) return false;
        var size = new FileInfo(path).Length;
        if (size <= 0 || (a.size > 0 && size != a.size) || (a.size == 0 && size > 1048576)) return false;
        using (var stream = File.OpenRead(path))
        using (var sha = SHA256.Create())
            return BitConverter.ToString(sha.ComputeHash(stream)).Replace("-", "").ToLowerInvariant() == a.sha256;
    }
    static void Fetch(KokoroAsset a, string destination, Action<long> received)
    {
        if (Verified(destination, a)) { received(new FileInfo(destination).Length); return; }
        File.Delete(destination);
        var partial = destination + ".partial";
        var limit = a.size > 0 ? a.size : 1048576;
        for (int attempt = 0; attempt < 3; attempt++)
        {
            try
            {
                long offset = File.Exists(partial) ? new FileInfo(partial).Length : 0;
                if (offset >= limit) { if (Verified(partial, a)) { File.Move(partial, destination); received(offset); return; } File.Delete(partial); offset = 0; }
                received(offset);
                var req = (HttpWebRequest)WebRequest.Create(a.url);
                req.Timeout = 30000; req.ReadWriteTimeout = 30000;
                req.UserAgent = "LabVolt optional local voice installer";
                req.AllowAutoRedirect = true;
                if (offset > 0) req.AddRange(offset);
                using (var response = (HttpWebResponse)req.GetResponse())
                {
                    if (response.ResponseUri.Scheme != "https") throw new InvalidDataException("Insecure redirect.");
                    if (response.StatusCode != HttpStatusCode.PartialContent) { offset = 0; received(0); }
                    else if (!Regex.IsMatch(response.Headers["Content-Range"] ?? "", "^bytes " + offset + "-"))
                        throw new InvalidDataException("Invalid resume range.");
                    using (var input = response.GetResponseStream())
                    using (var output = new FileStream(partial, offset > 0 ? FileMode.Append : FileMode.Create, FileAccess.Write))
                    {
                        byte[] buffer = new byte[65536]; int read; long count = offset;
                        while ((read = input.Read(buffer, 0, buffer.Length)) > 0)
                        {
                            count += read;
                            if (count > limit) throw new InvalidDataException("Oversized local voice download.");
                            output.Write(buffer, 0, read);
                            received(count);
                        }
                    }
                }
                if (!Verified(partial, a))
                {
                    // Resume a short transfer; discard a complete corrupt file.
                    if (a.size == 0 || new FileInfo(partial).Length >= a.size) File.Delete(partial);
                    throw new IOException("Local voice asset did not match its pinned SHA-256: " + a.name);
                }
                File.Move(partial, destination); return;
            }
            catch (Exception error)
            {
                if (attempt == 2 || !(error is WebException || error is IOException || error is InvalidDataException)) throw;
                Thread.Sleep(500 * (attempt + 1));
            }
        }
    }
    // Only verified archives reach this routine. Still enforce extraction
    // boundaries and a size budget, and never invoke arbitrary wheel scripts.
    internal static void Extract(string archive, string runtime, bool wheel)
    {
        string root = Path.GetFullPath(runtime).TrimEnd(Path.DirectorySeparatorChar) + Path.DirectorySeparatorChar;
        string site = Path.Combine(root, "Lib", "site-packages");
        long total = 0;
        using (var zip = new ZipArchive(File.OpenRead(archive), ZipArchiveMode.Read))
        {
            if (zip.Entries.Count > 30000) throw new InvalidDataException("Too many archive entries.");
            foreach (var entry in zip.Entries)
            {
                string name = entry.FullName.Replace('\\', '/');
                if (name.EndsWith("/")) continue;
                if (name.StartsWith("/") || name.Contains(":") || name.Split('/').Any(part => part == ".." || part == "." || part == ""))
                    throw new InvalidDataException("Unsafe local voice archive path.");
                string target = wheel ? site : root;
                if (wheel && name.Split('/')[0].EndsWith(".data", StringComparison.Ordinal))
                {
                    var segments = name.Split('/');
                    if (segments.Length < 3) throw new InvalidDataException("Invalid wheel data path.");
                    if (segments[1] == "scripts" || segments[1] == "headers") continue;
                    if (segments[1] == "data") target = root;
                    else if (segments[1] != "purelib" && segments[1] != "platlib") throw new InvalidDataException("Unsupported wheel path.");
                    name = String.Join("/", segments.Skip(2));
                }
                string path = Path.GetFullPath(Path.Combine(target, name.Replace('/', Path.DirectorySeparatorChar)));
                if (!path.StartsWith(root, StringComparison.OrdinalIgnoreCase)) throw new InvalidDataException("Archive escaped runtime.");
                if (entry.Length > 400000000 || (total += entry.Length) > 1500000000) throw new InvalidDataException("Oversized archive.");
                Directory.CreateDirectory(Path.GetDirectoryName(path));
                using (var input = entry.Open())
                using (var output = File.Create(path)) input.CopyTo(output);
            }
        }
    }
    public void Install(bool selectLocal = true)
    {
        using (Acquire())
        {
            if (Installed)
            {
                if (selectLocal) SelectLocal(true);
                progress(100);
                report("Local Kokoro is already installed.");
                return;
            }
            InstallLocked(selectLocal);
        }
    }
    void InstallLocked(bool selectLocal)
    {
        if (!Environment.Is64BitOperatingSystem) throw new PlatformNotSupportedException("Local speech requires 64-bit Windows.");
#if !NET8_0_OR_GREATER
        ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
#endif
        var manifest = Manifest();
        string downloads = Path.Combine(root, "downloads"), staging = Runtime + ".staging";
        Directory.CreateDirectory(downloads);
        // Weight the first 80% by bytes (not file count): the model is far larger
        // than the wheels. Unknown-size pinned wheels have a 1 MiB bound.
        long total = manifest.assets.Sum(a => a.size > 0 ? a.size : 1048576L), done = 0;
        int previous = -1;
        foreach (var a in manifest.assets)
        {
            long weight = a.size > 0 ? a.size : 1048576L;
            report("Downloading and verifying " + a.name + "…");
            Fetch(a, Path.Combine(downloads, a.name), bytes =>
            {
                int percent = (int)((done + Math.Min(weight, bytes)) * 80 / total);
                if (percent != previous) { previous = percent; progress(percent); }
            });
            done += weight;
            progress((int)(done * 80 / total));
        }
        if (Directory.Exists(staging)) Directory.Delete(staging, true);
        Directory.CreateDirectory(staging);
        try
        {
            int extracted = 0;
            report("Installing verified Python, dependencies and models…");
            foreach (var a in manifest.assets)
            {
                var file = Path.Combine(downloads, a.name);
                if (a.kind == "model") File.Copy(file, Path.Combine(staging, a.name), true);
                else Extract(file, staging, a.kind == "wheel");
                progress(80 + (++extracted * 15 / manifest.assets.Length));
            }
            File.WriteAllText(Path.Combine(staging, "python312._pth"), "python312.zip\r\n.\r\nLib/site-packages\r\nimport site\r\n");
            File.WriteAllText(Path.Combine(staging, "worker.py"), Resource("LabVolt.KokoroWorker"));
            File.WriteAllText(Path.Combine(staging, "runtime-manifest.json"), Resource("LabVolt.KokoroManifest"));
            // A real synthesis must succeed before the installer marks this
            // version ready, so a missing native dependency cannot silently activate.
            progress(95);
            report("Checking local voice synthesis on your CPU…");
            var start = new ProcessStartInfo(Path.Combine(staging, "python.exe"), "-I worker.py --self-test --self-test-report performance.json --model kokoro-v1.0.onnx --voices voices-v1.0.bin --threads 2")
                { WorkingDirectory = staging, UseShellExecute = false, CreateNoWindow = true };
            using (var process = Process.Start(start))
            {
                if (!process.WaitForExit(180000)) { process.Kill(); throw new IOException("Local voice self-test timed out."); }
                if (process.ExitCode != 0) throw new IOException("Local voice self-test failed.");
            }
            string measurement = File.ReadAllText(Path.Combine(staging, "performance.json"));
#if NET8_0_OR_GREATER
            double rtf;
            using (var measured = JsonDocument.Parse(measurement))
                rtf = measured.RootElement.GetProperty("real_time_factor").GetDouble();
#else
            var measured = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(measurement);
            double rtf = Convert.ToDouble(measured["real_time_factor"]);
#endif
            if (double.IsNaN(rtf) || double.IsInfinity(rtf) || rtf <= 0)
                throw new InvalidDataException("Invalid local speech CPU test measurement.");
            File.WriteAllText(Path.Combine(staging, "ready"), Version);
            if (Directory.Exists(Runtime)) Directory.Delete(Runtime, true);
            Directory.Move(staging, Runtime);
            if (selectLocal) SelectLocal(true);
            progress(100);
            report("Local Kokoro installed. CPU test: " + rtf.ToString("0.00") + "x real time." + (rtf > 1.0 ? " Your CPU may need longer to generate dialogue." : ""));
        }
        finally { if (Directory.Exists(staging)) Directory.Delete(staging, true); }
    }
}
