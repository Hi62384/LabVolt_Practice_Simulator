# Campus OS

Campus OS runs on the existing workstation session and virtual drive. Workstations preserve windows while powered on. Power-off clears temporary files and per-student desktop preferences. Without a USB, wallpaper, theme, pins and volume stay with the current workstation only for its powered-on lifetime (or the current game session for unpowered classroom workspaces). A mounted USB stores portable preferences independently; blank USB drives start with defaults. Legacy global preference files are no longer read or written. Attachments, saved files, and assignment actions continue through the existing device and school authority.

Files and Terminal share the same virtual workspace. Terminal commands are help, clear, pwd, ls, cd, mkdir, touch, cat, echo, open, and date. Folder mutations require a device that supports folders. The workstation's internal drive supports recoverable deletion. The USB workflow continues to use its existing explicit permanent-delete confirmation and archive writes. In Files, Ctrl/Shift-select ordinary files or folders and choose Export (also in the context menu). Choose a real destination folder locally. The exporter preserves bytes and folder hierarchy, confirms overwrites, rejects unsafe/managed paths and links, and never deletes virtual originals.

## Browser assistant

Use the AI button at the right of the browser toolbar to open the assistant.
Drag the divider to resize it; the website fills the browser again when it is
closed. On narrow phone windows the assistant uses the screen. Create, switch,
rename or delete chats in the conversation selector. Enter sends, Shift+Enter
adds a line. Current-page context is optional. Attach up to four supported
virtual text/code files (bounded excerpts), or one photo from the phone. The
assistant uses recent conversation turns and the host's configured text/image
model with a bounded 2,048–4,096-token output budget. The host retains the
existing usage accounting and moderation; no client receives an API key.

Small generated text/code/CSV/JSON/Markdown files appear as individual
downloadable attachments in the chat. Computer downloads use the virtual
Downloads folder; phones and computers without a virtual download destination
use an explicit native Save dialog. Binary document and image generation is
not implemented by this text assistant.

History is private to the student and persists on owned in-game phones and
the USB currently mounted in the open computer session. Independent chats and
deletion records merge when a USB is reopened. Without either storage device,
chats are temporary and scoped to the workstation's powered-on session. A
bounded 128 KiB archive supports up to 32 active chats and 100 turns each;
storage errors are shown rather than silently dropping older conversations.

## Code Editor and runtimes

The Windows desktop uses the bundled Monaco Editor 0.55.1. Its MIT license and third-party notices are inside the asset ZIP. The editor serves these fixed assets from a temporary loopback address. Workspace files stay in the game's virtual drive and enter the editor as source text. A native text editor remains available if Chromium cannot start.

Use **Run** or **Ctrl+Enter** in the Code Editor, or `run <file>` in Terminal. JSON validation works locally. Previously saved `.campus` files still open as text.

To enable remote execution on the game host, set `LABVOLT_JUDGE0_URL` to an HTTPS Judge0 CE deployment before starting LabVolt. Set `LABVOLT_JUDGE0_TOKEN` only if the deployment requires an authentication token. A token-free loopback endpoint is supported for local testing. Configure the deployment to deny outbound networking from submissions and enforce its own execution quotas. Clients cannot configure a compiler endpoint or receive the host token.

**Settings → Programming → Test Connection** lists the runtimes returned by the provider. **Run** asks before sending the selected source file and optional standard input. **Stop** ends locally tracked execution. An accepted remote job may continue until its provider-enforced limit. The integration supports single-file submissions on the host.

| Source | Editing | Execution |
| --- | --- | --- |
| HTML, CSS, JavaScript | Monaco language services include contextual suggestions and diagnostics. The JavaScript worker resolves imports from available workspace sources in the current folder and its subfolders. | Offline preview in a separate Campus OS window |
| TypeScript | Monaco checks types across imports from available workspace sources in the current folder and its subfolders. | Requires a compatible Judge0 runtime |
| JSON | Monaco schema-aware editing and diagnostics where a schema is available | Local validation |
| Python, C, C++, C#, Java, Go, Rust, Ruby, Lua, PHP, Kotlin and other mapped extensions | Monaco syntax support where available and word-based completion | The selected Judge0 deployment determines the available runtimes |
| Other files | Plain text or the available Monaco language mode | A compatible provider runtime may be selected explicitly |

The opt-in live test at `tests/campus/computers/test_ide_live.gd` submits original Python, C, C++, C#, and Java fixtures to the configured Judge0 endpoint. It uses no workspace files. The graphical test at `tests/campus/computers/test_ide_project_symbols.gd` verifies that Monaco resolves an imported TypeScript symbol and reports its type mismatch.

## Application packages and Windows files

A `.campusapp` file is a ZIP archive under 8 MiB. It contains a root `manifest.json` with `schema: 1`, a namespaced `id`, `name`, `publisher`, a three-part `version`, `description`, `runtime: "web"`, and an `entry` pointing to a packaged HTML file. An optional `icon` points to a PNG. Packages can contain HTML, CSS, JavaScript, WebAssembly and supported media assets. The preview checks archive paths, file/directory conflicts, file types, an unpacked size limit of 16 MiB, and unsupported permissions or dependencies. Publisher text is self-reported.

Open a package in **Files** and choose **Install**. The confirmation shows the package details, size, and installation folder on the active virtual drive. Choose whether to add a shortcut to the desktop or Start menu. If the package is already installed, this workflow offers update or repair. You can also launch apps from **Settings → Installed Apps**. Uninstall from Installed Apps and choose whether to keep saved application data. Packages and app data on a USB drive follow that drive. A public workstation's internal drive remains temporary.

[Campus Notes](../../../tests/campus/computers/sample_apps/campus-notes.campusapp) is a sample package. Open its raw download URL in the Campus OS Browser and use the Browser's download command. The [source files](../../../tests/campus/computers/sample_apps/campus_notes) show the manifest, interface, and storage API.

Web previews resolve assets from the selected file's folder in the virtual drive. HTML previews start from the selected page. JavaScript and CSS previews use `index.html` when present and otherwise start from a generated page that loads the selected file. Run compiles no web assets and sends no web source to the provider.

Each app runs in a separate Chromium context at `https://campus-app.invalid/`. Only its packaged resources are served. Fetch `/__campus__/state.json` to read its saved JSON object, or PUT a replacement JSON object up to 4 KiB. The desktop submits changes to the active virtual drive through the same session authority used for file saves. No host filesystem paths are passed to the app. The runtime disables outgoing requests, privileged game bindings, external navigation, and downloads in app windows. The bundled Windows gdCEF build runs without Chromium's OS-level subprocess sandbox.

Windows executables and MSI, MSIX, and MSIX bundle packages can be stored and transferred in the virtual filesystem within its download limit. Opening a PE executable in Files reports its architecture, desktop or console subsystem, and native or .NET entry point. The preview parses its headers and checks file bounds without loading the executable. MSIX and MSIX bundle previews also show the manifest name, declared publisher, version and architectures. Windows file previews can copy the SHA-256 checksum.

### Native Windows apps

On Windows, open a standalone x86 or x64 desktop EXE from Files. **Run** asks for local approval before starting it inside a Campus OS window. **Install portable copy** copies the original bytes to the active virtual drive's Program Files and adds shortcuts. Running an installed app asks for approval again. Uninstall follows the same Installed Apps workflow as web packages.

**Run setup** runs a compatible EXE installer on the same isolated desktop. Setup must write its standalone executable into the approved working directory, and exit successfully. Campus OS then offers explicit buttons to import compatible EXE output into Downloads. Review that output in Files before installing or running it. This workflow currently exports executables only, without DLL or other dependency bundles.

**Install into Campus OS** preserves a package's EXE, DLLs and assets as a single managed install on the active virtual drive. MSI reads its File, Directory, Component and embedded Media tables. Choose which executable the shortcut opens when the package contains multiple desktop apps. MSIX uses the desktop entry declared in its manifest and keeps its packaged files. The repository's development fixtures exercise a sibling DLL and nested asset using both formats. Installed package files are read-only in the app sandbox. The working directory is the folder that contains the selected executable.

Packages can contain up to 256 files and expand to 32 MiB. Input files use the existing 8 MiB download limit. Windows setup actions, registry changes and package identity registration are skipped. Packages that rely on these operations, external cabinets, MSIX dependencies or a required helper process need a different runtime.

The broker inherits private input and output pipes from the game. The guest inherits only its bounded output log and NUL input. Windows starts the guest in LPAC on a separate desktop, with the `registryRead` capability for graphics driver initialization, a one-process, kill-on-close Job Object, clipboard restrictions, an explicit environment, and read-only program files. The broker verifies the token before resuming the guest and forwards input only to a window owned by that guest. Native launch is limited to local sessions. [Microsoft AppContainer guidance](https://learn.microsoft.com/en-us/windows/win32/secauthz/implementing-an-appcontainer)

Installed apps receive an isolated writable data directory scoped to the local player, virtual drive and package. A standalone run or setup uses temporary storage. The guest does not receive real Campus OS drive paths. Scoped native saves currently stay on the local Windows machine and do not travel with a USB drive. General Windows registry virtualization, native audio, raw mouse capture and multi-window input are outside the current runtime.

The native test fixtures cover small desktop apps, a software-rendered game, a self-contained EXE setup wizard, portable MSI and MSIX installation, and a hardware Direct3D 11 game presenting through a windowed DXGI flip-model swap chain. The broker captures Win32 client windows and forwards ordinary mouse and keyboard input. Other graphics APIs and commercial game compatibility are unverified. Exclusive fullscreen, drivers, services, elevation, helper processes, and MSIX bundles are outside the supported path.

Use `./launcher/native/build.ps1` to build the broker for a source checkout. The Windows release workflow builds and packages the same sidecar beside the game. The project-root [CampusOS-Test-Files](../../../CampusOS-Test-Files) folder contains the original test game, installer, and file-type fixtures.
