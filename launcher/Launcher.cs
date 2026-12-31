using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("Pure Chaos Launcher")]
[assembly: AssemblyProduct("Pure Chaos")]
[assembly: AssemblyDescription("Launch Pure Chaos")]
[assembly: AssemblyVersion("1.0.0.0")]

namespace PureChaos
{
    internal static class Program
    {
        internal static readonly string Root = AppDomain.CurrentDomain.BaseDirectory;
        private static readonly string GameDir = Path.Combine(Root, "Game");
        private static readonly string GameFile = Path.Combine(GameDir, "Pure Chaos.exe");
        private const string Upscaler = "godot_latency_upscaling.windows.template_release.x86_64.dll";

        private static string CheckGame()
        {
            if (!File.Exists(GameFile))
                return "The game is missing. Extract the full Pure Chaos folder and keep the Game folder next to this launcher.";
            if (!File.Exists(Path.Combine(GameDir, Upscaler)))
                return "The game is missing a runtime file. Extract the full release again, including the contents of the Game folder.";
            return null;
        }

        internal static string GameVersion()
        {
            return "v" + Installer.GameVersion(Root);
        }

        private static Process Launch()
        {
            string problem = CheckGame();
            if (problem != null) throw new FileNotFoundException(problem);
            var start = new ProcessStartInfo(GameFile);
            start.WorkingDirectory = GameDir;
            start.UseShellExecute = false;
            var process = Process.Start(start);
            if (process == null) throw new InvalidOperationException("Windows could not start the game.");
            return process;
        }

        internal static void ShowError(string message)
        {
            MessageBox.Show(message, "Pure Chaos", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }

        [STAThread]
        private static int Main(string[] args)
        {
            bool check = args.Length == 1 && args[0] == "--check";
            bool direct = args.Length == 1 && args[0] == "--play";
            try
            {
                if (args.Length == 1 && args[0] == "--finish-update")
                    return Installer.FinishUpdate();
                if (check) return CheckGame() == null ? 0 : 2;
                using (var gate = new InstallLock(Root))
                {
                    if (!gate.Enter(3000)) return 1;
                    var installer = new Installer(Root);
                    // The previous helper may still be exiting. Wait briefly
                    // for its executable to become available for cleanup.
                    for (int attempt = 0; ; attempt++)
                    {
                        try { installer.Recover(); break; }
                        catch (IOException)
                        {
                            if (attempt == 5) throw;
                            System.Threading.Thread.Sleep(100);
                        }
                    }
                    string problem = CheckGame();
                    if (problem != null)
                    {
                        if (!direct) ShowError(problem);
                        return 2;
                    }
                    if (direct)
                    {
                        Launch().Dispose();
                        return 0;
                    }
                    Application.EnableVisualStyles();
                    Application.SetCompatibleTextRenderingDefault(false);
                    using (var form = new Launcher(GameVersion(), Launch))
                    {
                        form.UpdateResult = args.Length == 1 ? args[0] : "";
                        Application.Run(form);
                    }
                    return 0;
                }
            }
            catch (Exception error)
            {
                if (!check && !direct) ShowError("Pure Chaos could not start. " + error.Message);
                return 1;
            }
        }
    }

    internal sealed partial class Launcher : Form
    {
        private const int LayoutWidth = 1040;
        private const int LayoutHeight = 585;
        private static readonly Color Ivory = Color.FromArgb(255, 242, 221);
        private static readonly Color Gold = Color.FromArgb(231, 180, 134);
        private static readonly Color Background = Color.FromArgb(13, 9, 17);
        private string version;
        private readonly Func<Process> start;
        private readonly Button exit;
        private LauncherPage page;
        private Preferences preferences;
        private readonly Bitmap titleArt;
        private readonly Button play;
        private readonly float scale;
        private Point? anchor;

        public Launcher(string gameVersion, Func<Process> launch)
        {
            version = gameVersion;
            start = launch;
            Text = "Pure Chaos";
            AutoScaleMode = AutoScaleMode.None;
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Background;
            DoubleBuffered = true;
            Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            using (var resource = Assembly.GetExecutingAssembly().GetManifestResourceStream("TitleArt.png"))
            using (var image = Image.FromStream(resource))
                titleArt = new Bitmap(image);

            Rectangle screen = Screen.FromPoint(Cursor.Position).WorkingArea;
            using (Graphics display = Graphics.FromHwnd(IntPtr.Zero))
                scale = Math.Min(display.DpiX / 96f, Math.Min(screen.Width * .93f / LayoutWidth, screen.Height * .93f / LayoutHeight));
            ClientSize = new Size(Pixels(LayoutWidth), Pixels(LayoutHeight));
            play = AddButton("Play", 604, 307, 320, 60, true);
            play.Click += Play;
            var settings = AddButton("Settings", 604, 383, 154, 48, false);
            var controls = AddButton("Controls", 770, 383, 154, 48, false);
            settings.Click += delegate { OpenPage(false); };
            controls.Click += delegate { OpenPage(true); };
            AddUpdateControls();
            var changelog = AddButton("Changelog", 711, 446, 128, 44, false);
            changelog.Click += delegate { OpenChangelog(false); };
            exit = AddButton("Exit", 849, 446, 75, 44, false);
            exit.Click += delegate { Close(); };
            AcceptButton = play;
            CancelButton = exit;
            ActiveControl = play;
        }

        private int Pixels(float value)
        {
            return (int)Math.Round(value * scale);
        }

        private Button AddButton(string label, int x, int y, int width, int height, bool primary)
        {
            var button = new Button();
            button.Text = label;
            button.Bounds = new Rectangle(Pixels(x), Pixels(y), Pixels(width), Pixels(height));
            button.Font = new Font("Georgia", (primary ? 25f : width < 154 ? 17f : 21f) * scale, FontStyle.Regular, GraphicsUnit.Pixel);
            button.Cursor = Cursors.Hand;
            button.FlatStyle = FlatStyle.Flat;
            button.UseVisualStyleBackColor = false;
            button.BackColor = primary ? Color.FromArgb(150, 22, 49) : Color.FromArgb(32, 20, 29);
            button.ForeColor = Ivory;
            button.FlatAppearance.BorderColor = primary ? Color.FromArgb(219, 103, 104) : Color.FromArgb(89, 60, 64);
            button.FlatAppearance.MouseOverBackColor = primary ? Color.FromArgb(186, 33, 57) : Color.FromArgb(60, 33, 41);
            button.FlatAppearance.MouseDownBackColor = Color.FromArgb(106, 17, 37);
            button.FlatAppearance.BorderSize = 1;
            button.AccessibleName = label;
            Controls.Add(button);
            return button;
        }

        private void Play(object sender, EventArgs args)
        {
            if (pending != null) return;
            play.Enabled = false;
            try
            {
                start().Dispose();
                Close();
            }
            catch (Exception error)
            {
                Program.ShowError("Pure Chaos could not start. " + error.Message);
                play.Enabled = true;
                play.Focus();
            }
        }

        private bool ReadPreferences()
        {
            try
            {
                string data = Environment.GetEnvironmentVariable("APPDATA")
                    ?? Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
                preferences = new Preferences(Path.Combine(data, "PureChaos", "preferences.ini"));
                return true;
            }
            catch (Exception error)
            {
                Program.ShowError("Pure Chaos could not read your preferences. " + error.Message);
                return false;
            }
        }

        protected override void OnShown(EventArgs args)
        {
            base.OnShown(args);
            if (!ReadPreferences()) return;
            if (preferences.Get("launcher", "hardware_prompt_seen", "false") != "true")
            {
                preferences.Set("launcher", "hardware_prompt_seen", "true");
                ShowHardware(true);
            }
            else preferences = null;
            CheckOnStartup();
        }

        private void OpenPage(bool controls)
        {
            if (pending != null || page != null || !ReadPreferences()) return;
            if (controls) ShowPage(new ControlsPage(scale, preferences, ReturnHome));
            else ShowSettings();
        }

        private void ShowSettings()
        {
            ShowPage(new OptionsPage(scale, preferences, ReturnHome, delegate { ShowHardware(false); }));
        }

        private void ShowHardware(bool first)
        {
            Action finish = first ? (Action)ReturnHome : ReturnToDisplay;
            var check = new HardwarePage(scale, preferences, finish, Screen.FromControl(this).DeviceName,
                first ? titleArt : null);
            ShowPage(check);
            if (!first) check.BeginCheck();
        }

        private void ReturnToDisplay()
        {
            if (SavePreferences()) ShowSettings();
        }

        private void ShowPage(LauncherPage next)
        {
            AcceptButton = null;
            CancelButton = null;
            if (page != null) page.Dispose();
            foreach (Control button in Controls) button.Visible = false;
            page = next;
            page.Dock = DockStyle.Fill;
            Controls.Add(page);
            page.BringToFront();
            page.SelectNextControl(null, true, true, true, true);
            Invalidate();
        }

        private bool SavePreferences()
        {
            if (preferences == null || !preferences.Dirty) return true;
            try
            {
                preferences.Save();
                return true;
            }
            catch (Exception error)
            {
                Program.ShowError("Pure Chaos could not save your changes. " + error.Message);
                return false;
            }
        }

        private void ReturnHome()
        {
            if (!SavePreferences()) return;
            page.Dispose();
            page = null;
            preferences = null;
            foreach (Control control in Controls)
                control.Visible = control != cancel && control != downloadTrack;
            AcceptButton = play;
            CancelButton = exit;
            ActiveControl = play;
            Invalidate();
            CheckOnStartup();
        }

        protected override void OnFormClosing(FormClosingEventArgs args)
        {
            base.OnFormClosing(args);
            if (!args.Cancel && !SavePreferences()) args.Cancel = true;
            if (!args.Cancel && pending != null) pending.Cancel();
        }

        protected override void OnDeactivate(EventArgs args)
        {
            var controls = page as ControlsPage;
            if (controls != null) controls.CancelCapture();
            base.OnDeactivate(args);
        }

        protected override void OnPaint(PaintEventArgs args)
        {
            base.OnPaint(args);
            if (page != null) return;
            Graphics g = args.Graphics;
            g.ScaleTransform(scale, scale);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
            DrawArtwork(g, titleArt);

            using (var line = new Pen(Color.FromArgb(135, Gold), 1f))
            using (var ivory = new SolidBrush(Ivory))
            using (var gold = new SolidBrush(Gold))
            using (var titleFont = new Font("Baskerville Old Face", 70, FontStyle.Regular, GraphicsUnit.Pixel))
            using (var labelFont = new Font("Georgia", 15, FontStyle.Regular, GraphicsUnit.Pixel))
            using (var versionFont = new Font("Segoe UI", 15, FontStyle.Regular, GraphicsUnit.Pixel))
            using (var format = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
            {
                DrawCrest(g, 764, 87, 1f);
                string label = "SCARLET WITCH";
                for (int i = 0; i < label.Length; i++)
                    g.DrawString(label[i].ToString(), labelFont, gold, 764 + (i - 6) * 15f, 151, format);
                g.DrawString("Pure Chaos", titleFont, ivory, 764, 210, format);
                g.DrawLine(line, 617, 271, 748, 271);
                g.DrawLine(line, 780, 271, 911, 271);
                g.FillPolygon(gold, new Point[] { new Point(764, 266), new Point(769, 271), new Point(764, 276), new Point(759, 271) });
                g.DrawString(version, versionFont, gold, 764, 536, format);
                g.DrawRectangle(line, .5f, .5f, LayoutWidth - 1, LayoutHeight - 1);
            }
        }

        internal static void DrawArtwork(Graphics g, Bitmap titleArt)
        {
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            // The original title image contains the menu on the right. Use the city view on the left.
            g.DrawImage(titleArt, new Rectangle(0, 0, 660, LayoutHeight), 0, 0, 1218, 1080, GraphicsUnit.Pixel);
            using (var veil = new LinearGradientBrush(new Rectangle(0, 0, LayoutWidth, LayoutHeight),
                       Color.FromArgb(0, Background), Background, LinearGradientMode.Horizontal))
            {
                veil.Blend = new Blend { Positions = new[] { 0f, .35f, .62f, 1f }, Factors = new[] { 0f, 0f, 1f, 1f } };
                g.FillRectangle(veil, 0, 0, LayoutWidth, LayoutHeight);
            }
        }

        internal static void DrawCrest(Graphics g, int x, int y, float size)
        {
            var saved = g.Save();
            g.TranslateTransform(x, y);
            g.ScaleTransform(size, size);
            g.TranslateTransform(-764, -87);
            using (var line = new Pen(Color.FromArgb(135, Gold), 1f))
            using (var ivory = new SolidBrush(Ivory))
            {
                // The menu diadem and its two fine gold rules.
                using (var crest = new SolidBrush(Color.FromArgb(172, 27, 46)))
                {
                    for (int side = -1; side <= 1; side += 2)
                    {
                        var wing = new Point[] { new Point(764, 103), new Point(764 + 15 * side, 85),
                            new Point(764 + 29 * side, 78), new Point(764 + 43 * side, 52),
                            new Point(764 + 40 * side, 77), new Point(764 + 29 * side, 91),
                            new Point(764 + 19 * side, 93), new Point(764, 116) };
                        g.FillPolygon(crest, wing);
                        g.DrawPolygon(line, wing);
                        g.DrawLine(line, 764 + 55 * side, 87, 764 + 126 * side, 87);
                    }
                    g.FillPolygon(ivory, new Point[] { new Point(764, 68), new Point(766, 77),
                        new Point(777, 79), new Point(766, 81), new Point(764, 92),
                        new Point(762, 81), new Point(751, 79), new Point(762, 77) });
                }
            }
            g.Restore(saved);
        }

        protected override void OnMouseDown(MouseEventArgs args)
        {
            base.OnMouseDown(args);
            if (args.Button == MouseButtons.Left) anchor = args.Location;
        }

        protected override void OnMouseMove(MouseEventArgs args)
        {
            base.OnMouseMove(args);
            if (anchor.HasValue && args.Button == MouseButtons.Left)
                Location = new Point(Left + args.X - anchor.Value.X, Top + args.Y - anchor.Value.Y);
        }

        protected override void OnMouseUp(MouseEventArgs args)
        {
            base.OnMouseUp(args);
            anchor = null;
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                if (titleArt != null) titleArt.Dispose();
            }
            base.Dispose(disposing);
        }
    }
}
