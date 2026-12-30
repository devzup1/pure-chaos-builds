using System;
using System.Drawing;
using System.Globalization;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace PureChaos
{
    internal sealed class HardwarePage : LauncherPage
    {
        private readonly Preferences settings;
        private readonly string displayName;
        private Bitmap artwork;
        private Button check;
        private Label prompt;
        private Label status;

        internal HardwarePage(float scale, Preferences prefs, Action finish, string display, Bitmap offerArtwork)
            : base(scale, "PC check", finish)
        {
            settings = prefs;
            displayName = display;
            artwork = offerArtwork;
            heading.Width = Pixels(380);
            back.Text = "Keep mine";
            if (artwork == null) return;

            heading.Visible = false;
            back.Text = "Skip";
            back.Bounds = Rect(604, 410, 320, 46);
            prompt = TextAt(this, "Pure Chaos can check your PC and suggest graphics settings for smoother fights. You'll see the changes before applying them.",
                568, 190, 392, 133, 18, Ivory);
            prompt.TextAlign = ContentAlignment.MiddleCenter;
            check = ButtonAt(this, "Check my PC", 604, 338, 320, 56, 21);
            Mark(check, true);
            check.Click += delegate { BeginCheck(); };
            check.TabIndex = 0;
            back.TabIndex = 1;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            if (artwork == null)
            {
                base.OnPaint(e);
                return;
            }
            var g = e.Graphics;
            g.ScaleTransform(scale, scale);
            g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
            Launcher.DrawArtwork(g, artwork);
            Launcher.DrawCrest(g, 764, 73, .85f);
            using (var font = new Font("Georgia", 29, FontStyle.Regular, GraphicsUnit.Pixel))
            using (var text = new SolidBrush(Ivory))
            using (var format = new StringFormat { Alignment = StringAlignment.Center })
                g.DrawString("Recommended settings", font, text, 764, 132, format);
            using (var rule = new Pen(Color.FromArgb(135, Gold)))
                g.DrawRectangle(rule, .5f, .5f, 1039, 584);
        }

        internal void BeginCheck()
        {
            if (artwork != null)
            {
                artwork = null;
                prompt.Dispose();
                check.Dispose();
                heading.Visible = true;
                back.Text = "Keep mine";
                back.Bounds = Rect(32, 523, 178, 42);
                Invalidate();
            }
            status = TextAt(this, "Checking your PC…", 32, 205, 976, 80, 22, Ivory);
            status.TextAlign = ContentAlignment.MiddleCenter;
            back.Focus();

            // Only the scan runs in the background. The player can leave this
            // screen at any time, including while Windows is querying a driver.
            Task.Factory.StartNew(() => Hardware.Detect(displayName)).ContinueWith(complete =>
            {
                if (complete.Exception != null)
                {
                    if (!IsDisposed) status.Text = "Couldn't read your hardware. Keep your settings or try again later.";
                    return;
                }
                if (IsDisposed) return;
                status.Dispose();
                ShowResult(complete.Result);
            }, TaskScheduler.FromCurrentSynchronizationContext());
        }

        private static string Memory(int mb)
        {
            return mb > 0 ? (mb / 1024.0).ToString("0.#") + " GB" : "Unknown";
        }

        private void ShowResult(Hardware pc)
        {
            var result = Recommendations.For(pc);
            var gpu = pc.Gpu + (pc.Integrated ? "  /  Shared memory" : "  /  " + Memory(pc.VramMB) + " VRAM");
            var cpu = pc.Cpu.Replace("(R)", "").Replace("(TM)", "") + "  /  " + pc.LogicalCores + " threads";
            string display = pc.Width > 0 && pc.Height > 0 ? pc.Width + " × " + pc.Height : "Unknown";
            if (pc.RefreshHz > 0) display += "  /  " + pc.RefreshHz + " Hz";
            TextAt(this, "Graphics", 42, 101, 138, 31, 15, Gold);
            TextAt(this, gpu, 180, 101, 810, 31, 17, Ivory);
            TextAt(this, "Processor", 42, 134, 138, 31, 15, Gold);
            TextAt(this, cpu, 180, 134, 810, 31, 17, Ivory);
            TextAt(this, "System memory", 42, 167, 138, 31, 15, Gold);
            TextAt(this, Memory(pc.RamMB), 180, 167, 302, 31, 17, Ivory);
            TextAt(this, "Display", 530, 167, 138, 31, 15, Gold);
            TextAt(this, display, 670, 167, 325, 31, 17, Ivory);

            TextAt(this, "Current", 386, 230, 235, 32, 16, Gold);
            TextAt(this, "Recommended", 696, 230, 261, 32, 16, Gold);
            int quality = Read("quality", pc.Integrated ? 0 : 2, OptionsPage.QualityNames.Length);
            int upscaler = Read("upscaler", 0, OptionsPage.UpscalerNames.Length);
            int mode = Read("upscale_mode", 1, OptionsPage.ModeNames.Length);
            bool rayTracing = settings.Get("graphics", "ray_tracing", "false") == "true";
            Row(0, "Graphics quality", OptionsPage.QualityNames[quality], OptionsPage.QualityNames[result.Quality]);
            Row(1, "Upscaling", OptionsPage.UpscalerNames[upscaler], OptionsPage.UpscalerNames[result.Upscaler]);
            Row(2, "Upscaling quality", upscaler == 0 ? "—" : OptionsPage.ModeNames[mode],
                result.Upscaler == 0 ? "—" : OptionsPage.ModeNames[result.Mode]);
            Row(3, "Ray tracing", rayTracing ? "On" : "Off", result.RayTracing ? "On" : "Off");

            TextAt(this, result.Reason, 42, 443, 950, 45, 16, Muted);
            if (result.Upscaler == 2)
                TextAt(this, "The game uses FSR 2.2 if DLSS is unavailable.", 232, 519, 545, 48, 15, Muted);

            var apply = ButtonAt(this, "Apply settings", 812, 523, 196, 42, 16);
            Mark(apply, true);
            apply.Click += delegate
            {
                settings.Set("graphics", "quality", result.Quality.ToString(CultureInfo.InvariantCulture));
                settings.Set("graphics", "upscaler", result.Upscaler.ToString(CultureInfo.InvariantCulture));
                if (result.Upscaler != 0)
                    settings.Set("graphics", "upscale_mode", result.Mode.ToString(CultureInfo.InvariantCulture));
                settings.Set("graphics", "ray_tracing", result.RayTracing ? "true" : "false");
                back.PerformClick();
            };
        }

        private int Read(string key, int fallback, int count)
        {
            int value;
            return int.TryParse(settings.Get("graphics", key, ""), out value) && value >= 0 && value < count
                ? value : fallback;
        }

        private void Row(int index, string label, string current, string recommended)
        {
            int y = 264 + index * 42;
            TextAt(this, label, 42, y, 310, 38, 17, Ivory);
            TextAt(this, current, 386, y, 260, 38, 17, Muted);
            var choice = TextAt(this, recommended, 696, y, 277, 38, 17, Ivory);
            if (current != recommended) choice.ForeColor = Color.FromArgb(255, 161, 165);
        }
    }
}
