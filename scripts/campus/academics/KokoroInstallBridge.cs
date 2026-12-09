using Godot;
using System;
using System.Runtime.InteropServices;
using System.Threading.Tasks;

/// <summary>Process-wide optional installation, independent of the settings panel's lifetime.</summary>
public partial class KokoroInstallBridge : RefCounted
{
    private static readonly object Gate = new();
    private static string state = "idle", message = "";
    private static int progress;

    // The settings panel owns only this native bridge. Installation state and
    // work are process-wide and do not depend on a live GodotObject wrapper.
    public void Release() => Dispose();
    public bool Supported() => OperatingSystem.IsWindows() && RuntimeInformation.OSArchitecture == Architecture.X64;

    // No Godot objects, UI calls, or file/network work on the game thread.
    public bool StartInstall()
    {
        lock (Gate)
        {
            if (state == "running") return true;
            if (!Supported())
            {
                state = "error"; message = "Automatic Kokoro installation requires Windows x64."; progress = 0;
                return false;
            }
            state = "running"; message = "Preparing optional local voices…"; progress = 0;
        }
        _ = Task.Run(static () =>
        {
            try
            {
                var installer = new KokoroInstaller(KokoroInstaller.DefaultRoot,
                    text => { lock (Gate) message = text; },
                    value => { lock (Gate) progress = value; });
                // The game owns its preferences; don't change the launcher's separate default.
                installer.Install(false);
                if (!installer.Installed) throw new System.IO.IOException("Kokoro did not finish installing.");
                lock (Gate) { state = "complete"; progress = 100; }
            }
            catch (Exception error)
            {
                lock (Gate) { state = "error"; message = error.Message; }
            }
        });
        return true;
    }

    public Godot.Collections.Dictionary GetStatus()
    {
        lock (Gate)
            return new Godot.Collections.Dictionary
            {
                ["state"] = state, ["message"] = message, ["progress"] = progress
            };
    }
}
