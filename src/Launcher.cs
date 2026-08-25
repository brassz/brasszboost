using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;

[assembly: AssemblyTitle("Brassz Boost")]
[assembly: AssemblyDescription("Painel de boost CS2")]
[assembly: AssemblyCompany("Brassz")]
[assembly: AssemblyProduct("Brassz Boost")]
[assembly: AssemblyCopyright("Brassz")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]

internal static class Native {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int MessageBox(IntPtr hWnd, string text, string caption, uint type);
}

internal static class Program {
    private const string AppFolder = "BrasszBoost";

    [STAThread]
    private static int Main() {
        try {
            string dir = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                AppFolder);
            string modules = Path.Combine(dir, "Modules");
            Directory.CreateDirectory(modules);

            Extract("payload.BrasszBoost.ps1", Path.Combine(dir, "BrasszBoost.ps1"));
            Extract("payload.Tweaks.ps1", Path.Combine(modules, "Tweaks.ps1"));
            Extract("payload.Helper.ps1", Path.Combine(modules, "Helper.ps1"));
            Extract("payload.License.ps1", Path.Combine(modules, "License.ps1"));
            Extract("payload.Supabase.ps1", Path.Combine(modules, "Supabase.ps1"));
            Extract("payload.license-public.xml", Path.Combine(modules, "license-public.xml"));
            ExtractOptional("payload.logo.png", Path.Combine(dir, "assets", "logo.png"));
            ExtractOptional("payload.logo.jpg", Path.Combine(dir, "assets", "logo.jpg"));
            ExtractOptional("payload.logo.ico", Path.Combine(dir, "assets", "logo.ico"));

            CopyIssuerSidecar(dir);

            string ps = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.System),
                @"WindowsPowerShell\v1.0\powershell.exe");
            if (!File.Exists(ps)) {
                throw new Exception("PowerShell nao encontrado. Instale o Windows Management Framework.");
            }

            string script = Path.Combine(dir, "BrasszBoost.ps1");
            ProcessStartInfo psi = new ProcessStartInfo();
            psi.FileName = ps;
            psi.Arguments = "-NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\"";
            psi.WorkingDirectory = dir;
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;

            Process p = Process.Start(psi);
            if (p == null) {
                throw new Exception("Nao foi possivel iniciar o Brassz Boost.");
            }
            p.WaitForExit();
            return p.ExitCode;
        } catch (Exception ex) {
            Native.MessageBox(IntPtr.Zero, ex.Message, "Brassz Boost", 0x10);
            return 1;
        }
    }

    private static void Extract(string resource, string dest) {
        Assembly asm = Assembly.GetExecutingAssembly();
        using (Stream src = asm.GetManifestResourceStream(resource)) {
            if (src == null) {
                throw new Exception("Arquivo interno ausente: " + resource);
            }
            using (FileStream dst = File.Create(dest)) {
                src.CopyTo(dst);
            }
        }
    }

    private static void ExtractOptional(string resource, string dest) {
        Assembly asm = Assembly.GetExecutingAssembly();
        using (Stream src = asm.GetManifestResourceStream(resource)) {
            if (src == null) {
                return;
            }
            string folder = Path.GetDirectoryName(dest);
            if (!string.IsNullOrEmpty(folder)) {
                Directory.CreateDirectory(folder);
            }
            using (FileStream dst = File.Create(dest)) {
                src.CopyTo(dst);
            }
        }
    }

    private static void CopyIssuerSidecar(string appDir) {
        string exeDir = Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location);
        if (string.IsNullOrEmpty(exeDir)) {
            return;
        }
        string[] candidates = new string[] {
            Path.Combine(exeDir, "private.xml"),
            Path.Combine(exeDir, "Tools", "private.xml")
        };
        foreach (string src in candidates) {
            if (File.Exists(src)) {
                string tools = Path.Combine(appDir, "Tools");
                Directory.CreateDirectory(tools);
                File.Copy(src, Path.Combine(tools, "private.xml"), true);
                return;
            }
        }
    }
}
