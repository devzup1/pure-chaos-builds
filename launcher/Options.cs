using System;
using System.Drawing;
using System.Globalization;
using System.Windows.Forms;

namespace PureChaos
{
    // Labels and values correspond to the five tabs in interface.gd. Only
    // settings the player changes are written to the shared preferences file.
    internal sealed class OptionsPage : LauncherPage
    {
        private readonly Preferences settings;
        private readonly Button[] tabs = new Button[5];
        private readonly Panel content;
        private readonly Label hint;
        private readonly string[] titles = { "Display", "World", "Gameplay", "Controller", "Sound" };
        internal static readonly string[] QualityNames = { "Performance", "Balanced", "High", "Ultra" };
        internal static readonly string[] UpscalerNames = { "Standard", "AMD FSR 2.2", "NVIDIA DLSS" };
        internal static readonly string[] ModeNames = { "Native", "Quality", "Balanced", "Performance", "Ultra performance" };
        private readonly Button checkPC;
        private Button[] modes;
        private Label standardMode;

        internal OptionsPage(float scale, Preferences prefs, Action back, Action checkHardware)
            : base(scale, "Settings", back)
        {
            settings = prefs;
            for (int i = 0; i < tabs.Length; i++)
            {
                int tab = i;
                tabs[i] = ButtonAt(this, titles[i], 32, 111 + i * 49, 178, 41, 17);
                tabs[i].Click += delegate { SelectTab(tab); };
            }
            checkPC = ButtonAt(this, "Check my PC", 32, 394, 178, 41, 17);
            checkPC.Click += delegate { checkHardware(); };
            hint = TextAt(this, "", 258, 521, 745, 46, 14, Muted);
            content = new Panel { Bounds = Rect(244, 88, 768, 415), BackColor = Background };
            Controls.Add(content);
            SelectTab(0);
        }

        private void SelectTab(int tab)
        {
            for (int i = 0; i < tabs.Length; i++) Mark(tabs[i], i == tab);
            while (content.Controls.Count > 0) content.Controls[0].Dispose();
            checkPC.Visible = tab == 0;
            hint.Text = "";
            content.SuspendLayout();
            switch (tab)
            {
                case 0: Display(); break;
                case 1: World(); break;
                case 2: Gameplay(); break;
                case 3: Controller(); break;
                case 4: Sound(); break;
            }
            content.ResumeLayout();
        }

        private void Display()
        {
            Toggle(0, "Fullscreen", "graphics", "fullscreen", true);
            Toggle(1, "Vertical sync", "graphics", "vsync", true);
            Choose(2, "Frame rate limit", "graphics", "fps_limit", "0",
                new[] { "Off", "30", "60", "90", "120", "144", "165", "240" },
                new[] { "0", "30", "60", "90", "120", "144", "165", "240" });
            Toggle(3, "Show frame rate", "graphics", "fps_visible", false);
            Choose(4, "Graphics quality", "graphics", "quality", "2",
                QualityNames);
            Choose(5, "Upscaling", "graphics", "upscaler", "0",
                UpscalerNames);
            modes = Choose(6, "Upscaling quality", "graphics", "upscale_mode", "1",
                ModeNames);
            standardMode = TextAt(content, "Select AMD FSR 2.2 or NVIDIA DLSS to choose a quality mode.",
                210, 6 * 46 + 6, 530, 34, 14, Muted);
            Toggle(7, "Motion blur", "graphics", "motion_blur", true);
            Toggle(8, "Ray tracing", "graphics", "ray_tracing", false);
            RefreshUpscaling();
        }

        private void RefreshUpscaling()
        {
            bool enabled = settings.Get("graphics", "upscaler", "0") != "0";
            foreach (Button button in modes)
            {
                button.Enabled = enabled;
                button.Visible = enabled;
            }
            standardMode.Visible = !enabled;
            hint.Text = "DLSS requires a GeForce RTX card. Ray tracing requires a compatible GPU and driver.";
        }

        private void World()
        {
            Choose(0, "Weather", "graphics", "weather", "0",
                new[] { "Random", "Clear", "Cloudy", "Rain", "Thunderstorm" });
            Range(1, "Time of day", "world", "hour", 15.5m, 0m, 23.5m, .5m, "clock");
            Toggle(2, "Day and night cycle", "graphics", "day_cycle", true);
            Range(3, "Color saturation", "graphics", "saturation", 1.09m, .65m, 1.55m, .05m);
            Range(4, "Exposure", "graphics", "brightness", 1m, .55m, 1.5m, .05m);
        }

        private void Gameplay()
        {
            Range(0, "Field of view", "graphics", "view_angle", 62m, 50m, 90m, 1m, "angle");
            Range(1, "Look sensitivity", "graphics", "sensitivity", 1m, .2m, 2.5m, .1m);
            Toggle(2, "Invert vertical look", "graphics", "invert", false);
            Range(3, "Camera shake", "graphics", "shake", .72m, 0m, 1m, .1m);
            Toggle(4, "Cinematic casts", "graphics", "cinematics", true);
        }

        private void Controller()
        {
            Choose(0, "Button icons", "controller", "icons", "0",
                new[] { "Automatic", "PlayStation", "Xbox" });
            Range(1, "Stick look speed", "controller", "look", GetNumber("graphics", "sensitivity", 1m), .2m, 2.5m, .05m);
            Choose(2, "Stick look curve", "controller", "curve", "0",
                new[] { "Linear", "Smooth", "Precise" });
            Toggle(3, "Invert stick look", "controller", "invert", settings.Get("graphics", "invert", "false") == "true");
            Range(4, "Stick dead zone", "controller", "dead", .19m, .05m, .5m, .01m);
            Range(5, "Trigger point", "controller", "pull", .35m, .2m, .9m, .05m);
            Range(6, "Vibration", "controller", "rumble", .7m, 0m, 1m, .1m);
            Toggle(7, "Swap sticks", "controller", "swap", false);
        }

        private void Sound()
        {
            decimal effects = GetNumber("audio", "effects", .8m);
            decimal city = GetNumber("audio", "ambient", .62m);
            Range(0, "Effects volume", "audio", "effects", effects, 0m, 1m, .05m);
            Range(1, "City ambience", "audio", "ambient", city, 0m, 1m, .05m);
            Range(2, "Music volume", "audio", "music", effects < .005m && city < .005m ? 0m : .52m, 0m, 1m, .05m);
        }

        private void Toggle(int row, string label, string section, string key, bool initial)
        {
            Choose(row, label, section, key, initial ? "true" : "false",
                new[] { "Off", "On" }, new[] { "false", "true" });
        }

        private Button[] Choose(int row, string label, string section, string key, string fallback,
                                string[] labels, string[] values = null)
        {
            int y = row * 46 + 6;
            TextAt(content, label, 14, y, 190, 34, 16, Ivory);
            var buttons = new Button[labels.Length];
            string current = settings.Get(section, key, fallback);
            int[] widths = labels.Length == 5 ? new[] { 77, 78, 89, 114, 154 } : null;
            int x = 210;
            for (int i = 0; i < labels.Length; i++)
            {
                int index = i;
                string value = values == null ? i.ToString(CultureInfo.InvariantCulture) : values[i];
                int w = labels.Length == 8 ? 64 : widths != null ? widths[i]
                    : labels.Length == 4 ? 128 : labels.Length == 3 ? 169 : 125;
                var button = ButtonAt(content, labels[i], x, y, w - 3, 34, 14);
                button.Name = key + "_" + value;
                button.AccessibleName = label + " " + labels[i];
                Mark(button, value == current);
                buttons[i] = button;
                button.Click += delegate
                {
                    settings.Set(section, key, value);
                    for (int n = 0; n < buttons.Length; n++) Mark(buttons[n], n == index);
                    if (key == "upscaler") RefreshUpscaling();
                };
                x += w;
            }
            return buttons;
        }

        private decimal GetNumber(string section, string key, decimal fallback)
        {
            decimal value;
            return decimal.TryParse(settings.Get(section, key, ""), NumberStyles.Float,
                CultureInfo.InvariantCulture, out value) ? value : fallback;
        }

        private void Range(int row, string label, string section, string key, decimal initial,
                           decimal minimum, decimal maximum, decimal step, string format = "")
        {
            int y = row * 46 + 6;
            TextAt(content, label, 14, y, 190, 34, 16, Ivory);
            decimal value = Math.Min(maximum, Math.Max(minimum, GetNumber(section, key, initial)));
            var readout = TextAt(content, FormatValue(value, format), 620, y, 100, 34, 16, Gold);
            readout.TextAlign = ContentAlignment.MiddleRight;
            var slider = new Slider(minimum, maximum, step, value);
            slider.Bounds = Rect(210, y, 398, 34);
            slider.BackColor = Background;
            slider.Name = key;
            slider.AccessibleName = label;
            slider.Changed += delegate
            {
                readout.Text = FormatValue(slider.Value, format);
                settings.Set(section, key, slider.Value.ToString("0.0#", CultureInfo.InvariantCulture));
            };
            content.Controls.Add(slider);
        }

        private static string FormatValue(decimal value, string format)
        {
            if (format == "clock")
            {
                int minutes = (int)(value * 60);
                return String.Format("{0:00}:{1:00}", minutes / 60, minutes % 60);
            }
            if (format == "angle") return value.ToString("0") + "°";
            return (value * 100).ToString("0") + "%";
        }
    }

    internal sealed class Slider : Control
    {
        private readonly decimal minimum, maximum, step;
        public decimal Value { get; private set; }
        public event EventHandler Changed;
        public Slider(decimal min, decimal max, decimal increment, decimal value)
        {
            minimum = min;
            maximum = max;
            step = increment;
            Value = value;
            TabStop = true;
            AccessibleRole = AccessibleRole.Slider;
            Cursor = Cursors.Hand;
            SetStyle(ControlStyles.Selectable | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer, true);
        }
        private int Radius { get { return Math.Max(5, Height / 5); } }
        private void SetValue(decimal value)
        {
            value = Math.Max(minimum, Math.Min(maximum, value));
            if (Value == value) return;
            Value = value;
            Invalidate();
            if (Changed != null) Changed(this, EventArgs.Empty);
        }
        private void PointAt(int x)
        {
            decimal proportion = (decimal)(x - Radius) / Math.Max(1, Width - Radius * 2);
            SetValue(minimum + Math.Round(proportion * (maximum - minimum) / step, MidpointRounding.AwayFromZero) * step);
        }
        protected override void OnMouseDown(MouseEventArgs e)
        {
            if (e.Button == MouseButtons.Left)
            {
                Focus();
                Capture = true;
                PointAt(e.X);
            }
        }
        protected override void OnMouseMove(MouseEventArgs e)
        {
            if (Capture && e.Button == MouseButtons.Left) PointAt(e.X);
        }
        protected override void OnMouseUp(MouseEventArgs e) { Capture = false; }
        protected override bool IsInputKey(Keys key)
        {
            return key == Keys.Left || key == Keys.Right || key == Keys.Home || key == Keys.End || base.IsInputKey(key);
        }
        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Left) SetValue(Value - step);
            if (e.KeyCode == Keys.Right) SetValue(Value + step);
            if (e.KeyCode == Keys.Home) SetValue(minimum);
            if (e.KeyCode == Keys.End) SetValue(maximum);
        }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); }
        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
            int r = Radius;
            int mid = Height / 2;
            int x = r + (int)Math.Round((Width - r * 2) * (Value - minimum) / (maximum - minimum));
            using (var rail = new SolidBrush(Color.FromArgb(72, 49, 65)))
            using (var red = new SolidBrush(Color.FromArgb(205, 43, 76)))
            using (var face = new SolidBrush(Focused ? LauncherPage.Gold : LauncherPage.Ivory))
            {
                g.FillRectangle(rail, r, mid - 2, Width - r * 2, 4);
                g.FillRectangle(red, r, mid - 2, x - r, 4);
                g.FillEllipse(face, x - r, mid - r, r * 2, r * 2);
            }
        }
    }
}
