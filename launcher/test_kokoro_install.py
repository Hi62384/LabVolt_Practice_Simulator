"""Exercise real installation, model synthesis and launcher environment on Windows."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
HARNESS = r'''
using System;
using System.Diagnostics;
using System.IO;
class KokoroHarness
{
    static void Main(string[] args)
    {
        var root = args[0];
        var install = new KokoroInstaller(root, Console.WriteLine, i => Console.WriteLine("Progress " + i));
        if (args[1] == "unsafe")
        {
            try { KokoroInstaller.Extract(args[2], root, false); }
            catch (InvalidDataException) { Console.WriteLine("Traversal rejected"); return; }
            throw new Exception("Traversal was not rejected.");
        }
        if (args[1] == "busy")
        {
            Directory.CreateDirectory(root);
            using (var lease = new FileStream(Path.Combine(root, "install.lock"), FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None))
            {
                try { install.Install(false); }
                catch (IOException error)
                {
                    if (!error.Message.Contains("Another Kokoro")) throw;
                    if (install.Selected || install.Installed) throw new Exception("Busy install changed state");
                    Console.WriteLine("KOKORO_BUSY_PASS");
                    return;
                }
                throw new Exception("Concurrent install was not rejected.");
            }
        }
        install.Install();
        if (!install.Installed || !install.Selected) throw new Exception("Installation not activated");
        var launch = new ProcessStartInfo("unused") { UseShellExecute = false };
        install.ApplyEnvironment(launch);
        if (launch.EnvironmentVariables["LABVOLT_SPEECH_PROVIDER"] != "kokoro" ||
            !File.Exists(launch.EnvironmentVariables["LABVOLT_KOKORO_WORKER"]))
            throw new Exception("Local launch not configured");
        install.SelectLocal(false);
        if (install.Selected) throw new Exception("Cloud selection failed");
        var performance = Path.Combine(root, KokoroInstaller.Version, "performance.json");
        var stamp = File.GetLastWriteTimeUtc(performance);
        install.Install(false);
        if (install.Selected || !install.Installed || File.GetLastWriteTimeUtc(performance) != stamp)
            throw new Exception("Game install should reuse the installed runtime without changing launcher preference.");
        install.SelectLocal(true);
        Console.WriteLine("KOKORO_INSTALL_PASS");
    }
}
'''
def main():
    if os.name != "nt":
        raise RuntimeError("Windows required")
    output = Path(sys.argv[1]).resolve()
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as scratch:
        scratch = Path(scratch)
        source = scratch / "Harness.cs"
        source.write_text(HARNESS, encoding="utf-8")
        exe = scratch / "Harness.exe"
        compiler = Path(os.environ["WINDIR"]) / "Microsoft.NET/Framework64/v4.0.30319/csc.exe"
        subprocess.run([str(compiler), "/nologo", "/main:KokoroHarness", "/out:" + str(exe),
                        "/reference:System.Web.Extensions.dll", "/reference:System.IO.Compression.dll",
                        "/resource:" + str(HERE / "kokoro-runtime.json") + ",LabVolt.KokoroManifest",
                        "/resource:" + str(ROOT / "tools/kokoro/worker.py") + ",LabVolt.KokoroWorker",
                        str(HERE / "KokoroInstaller.cs"), str(source)], check=True)
        unsafe = scratch / "unsafe.zip"
        with zipfile.ZipFile(unsafe, "w") as zip_file:
            zip_file.writestr("../escape.txt", "bad")
        subprocess.run([str(exe), str(scratch / "unsafe-target"), "unsafe", str(unsafe)], check=True)
        subprocess.run([str(exe), str(scratch / "busy-target"), "busy"], check=True)
        subprocess.run([str(exe), str(output), "install"], check=True, timeout=600)

if __name__ == "__main__":
    main()
