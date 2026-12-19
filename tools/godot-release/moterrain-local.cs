// Small portable launcher for Windows Local. It only starts the sibling game.
// Compiled with the in-box .NET Framework csc. No installer or update service.
using System;
using System.IO;
using System.Diagnostics;
using System.Windows.Forms;
using System.Text;
using System.Reflection;
[assembly:AssemblyTitle("MOTERRAIN Local")]
[assembly:AssemblyProduct("MOTERRAIN")]
[assembly:AssemblyVersion("2.0.18.1")]
internal static class StartGame {
#if COMPATIBILITY
    const string DefaultApi = "opengl3";
#elif DIRECT3D
    const string DefaultApi = "d3d12";
#else
    const string DefaultApi = "vulkan";
#endif
    // Only the launcher's three fixed backends are valid. The file is local
    // to this device, so moving a career cannot force a different driver.
    static string ReadDriver(string root, string fallback) {
        string file = Path.Combine(root, "Godot", "app_userdata", "MOTERRAIN Forward Local", "renderer.txt");
        if (!File.Exists(file) || new FileInfo(file).Length > 32) return fallback;
        string choice = File.ReadAllText(file, Encoding.UTF8).Trim();
        return choice == "vulkan" || choice == "d3d12" || choice == "opengl3" ? choice : fallback;
    }
    [STAThread] static int Main(string[] args) {
        string basePath = AppDomain.CurrentDomain.BaseDirectory;
        string folder = Path.Combine(basePath, "bin");
        string path = Path.Combine(folder, "MOTERRAIN.exe");
        string root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MOTERRAIN", "ForwardLocal");
        bool verify = args.Length == 1 && args[0] == "--verify";
        if (verify) root = Path.Combine(root, "Validation", DefaultApi);
        string log = Path.Combine(root, DefaultApi+".log");
        try {
            Directory.CreateDirectory(root);
            string api = DefaultApi;
#if VULKAN
            // The main icon remembers the last confirmed choice. The two
            // recovery icons always force their driver on the first launch.
            api = ReadDriver(root, DefaultApi);
#endif
            for (;;) {
                string method = api == "opengl3" ? "gl_compatibility" : "forward_plus";
                log = Path.Combine(root, api+".log");
                string start = DateTime.Now.ToString("s") + " " + method + " " + api + Environment.NewLine;
                File.WriteAllText(log + ".status", start, Encoding.UTF8);
                if (!File.Exists(path)) throw new FileNotFoundException("Рядом с программой запуска нужна папка bin с файлом MOTERRAIN.exe.");
                var launch = new ProcessStartInfo(path);
                launch.UseShellExecute = false;
                launch.WorkingDirectory = folder;
                launch.EnvironmentVariables["APPDATA"] = root;
                launch.EnvironmentVariables["LOCALAPPDATA"] = root;
                launch.Arguments = "--rendering-method " + method + " --rendering-driver " + api + " --log-file \"" + log + "\"";
                if (verify) launch.Arguments += " --audio-driver Dummy --position -2390,-1610 --windowed --resolution 1920x1080 --quit-after 152";
                launch.Arguments += " -- --render-driver=" + api + " --render-launcher=local";
                if (!verify) launch.Arguments += " --render-initial=fullscreen";
                int status;
                using (Process child = Process.Start(launch)) {
                    if (child == null) throw new InvalidOperationException("Не удалось запустить игру.");
                    child.WaitForExit();
                    status = child.ExitCode;
                }
                File.AppendAllText(log + ".status", "Exit " + status.ToString() + Environment.NewLine, Encoding.UTF8);
                // No retries on crashes, including the fallback guard (78).
                // Only a deliberate click in the game's menu can request code 75.
                if (status == 75) {
                    string next = ReadDriver(root, api);
                    if (next != api) {
                        api = next;
                        continue;
                    }
                }
                if (status != 0 && !verify)
                    MessageBox.Show("Запуск или работа игры прерваны. Код " + status.ToString() + ".\n\nПроверить другой режим можно из папки игры.\n\nЖурнал\n" + log, "MOTERRAIN", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return status;
            }
        } catch (Exception ex) {
            try { File.AppendAllText(log + ".status", ex.Message, Encoding.UTF8); } catch (IOException) {}
            if (!verify) MessageBox.Show(ex.Message, "MOTERRAIN", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 74;
        }
    }
}
