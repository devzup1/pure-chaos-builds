using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

namespace PureChaos
{
    internal abstract class LauncherPage : Panel
    {
        internal static readonly Color Ivory = Color.FromArgb(255, 242, 221);
        internal static readonly Color Gold = Color.FromArgb(231, 180, 134);
        protected static readonly Color Background = Color.FromArgb(16, 11, 22);
        protected static readonly Color Muted = Color.FromArgb(195, 173, 190);
        protected readonly float scale;
        protected readonly Label heading;
        protected readonly Button back;

        protected LauncherPage(float scale, string title, Action returnToLauncher)
        {
            this.scale = scale;
            DoubleBuffered = true;
            BackColor = Background;
            heading = TextAt(this, title, 32, 17, 210, 54, 34, Ivory);
            heading.Font = MakeFont("Georgia", 34);
            back = ButtonAt(this, "Back to launcher", 32, 523, 178, 42, 15);
            back.Click += delegate { returnToLauncher(); };
        }

        protected int Pixels(float v) { return (int)Math.Round(v * scale); }
        protected Rectangle Rect(int x, int y, int w, int h)
        {
            return new Rectangle(Pixels(x), Pixels(y), Pixels(w), Pixels(h));
        }

        private Font MakeFont(string face, float size)
        {
            return new Font(face, size * scale, FontStyle.Regular, GraphicsUnit.Pixel);
        }

        protected Label TextAt(Control parent, string text, int x, int y, int w, int h, float size, Color color)
        {
            var label = new Label {
                Text = text, Font = MakeFont("Segoe UI", size), Bounds = Rect(x, y, w, h),
                ForeColor = color, TextAlign = ContentAlignment.MiddleLeft,
                BackColor = Color.Transparent, UseMnemonic = false
            };
            parent.Controls.Add(label);
            return label;
        }

        protected Button ButtonAt(Control parent, string text, int x, int y, int w, int h, float size)
        {
            var button = new Button {
                Text = text, Font = MakeFont("Segoe UI", size), Bounds = Rect(x, y, w, h),
                Cursor = Cursors.Hand, FlatStyle = FlatStyle.Flat, UseVisualStyleBackColor = false,
                ForeColor = Ivory, UseMnemonic = false, AutoEllipsis = true
            };
            button.FlatAppearance.MouseOverBackColor = Color.FromArgb(81, 35, 53);
            button.FlatAppearance.MouseDownBackColor = Color.FromArgb(122, 24, 46);
            button.FlatAppearance.BorderSize = 1;
            Mark(button, false);
            parent.Controls.Add(button);
            return button;
        }

        protected void Mark(Button button, bool selected)
        {
            button.BackColor = selected ? Color.FromArgb(152, 23, 53) : Color.FromArgb(35, 23, 37);
            button.FlatAppearance.BorderColor = selected ? Color.FromArgb(217, 83, 98) : Color.FromArgb(82, 54, 70);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            var g = e.Graphics;
            g.ScaleTransform(scale, scale);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Launcher.DrawCrest(g, 520, 37, .7f);
            using (var rule = new Pen(Color.FromArgb(100, Gold)))
            {
                g.DrawLine(rule, 32, 78, 1008, 78);
                g.DrawLine(rule, 32, 509, 1008, 509);
                g.DrawRectangle(rule, .5f, .5f, 1039, 584);
            }
        }

        protected override bool ProcessCmdKey(ref Message msg, Keys key)
        {
            if (key == Keys.Escape)
            {
                back.PerformClick();
                return true;
            }
            return base.ProcessCmdKey(ref msg, key);
        }
    }

    internal sealed class ControlsPage : LauncherPage, IMessageFilter
    {
        private readonly Bindings bindings;
        private readonly Button[] keys;
        private readonly Button[] pads;
        private readonly ContextMenuStrip padMenu = new ContextMenuStrip();
        private readonly bool sony;
        private readonly Label hint;
        private int capture = -1;
        private int padRow;
        private const string Help = "Select a key or mouse binding and press the new input. Choose controller buttons from the menus.";

        internal ControlsPage(float scale, Preferences settings, Action returnToLauncher)
            : base(scale, "Controls", returnToLauncher)
        {
            bindings = new Bindings(settings);
            sony = settings.Get("controller", "icons", "0") == "1";
            keys = new Button[bindings.Count];
            pads = new Button[bindings.Count];
            hint = TextAt(this, Help, 240, 523, 758, 42, 15, Muted);
            var reset = ButtonAt(this, "Reset defaults", 842, 23, 166, 37, 15);
            reset.Click += delegate {
                bindings.Reset();
                RefreshBindings();
                hint.Text = "Default key, mouse and controller bindings restored.";
            };
            for (int column = 0; column < 2; column++)
            {
                int x = 32 + column * 500;
                TextAt(this, "Action", x, 81, 205, 25, 14, Gold);
                TextAt(this, "Key / mouse", x + 208, 81, 121, 25, 14, Gold);
                TextAt(this, "Controller", x + 338, 81, 136, 25, 14, Gold);
            }
            for (int i = 0; i < bindings.Count; i++)
            {
                int row = i;
                int x = 32 + (i / 15) * 500;
                int y = 108 + (i % 15) * 26;
                TextAt(this, bindings.Name(i), x, y, 206, 24, 14, Ivory);
                keys[i] = ButtonAt(this, "", x + 208, y, 118, 24, 13);
                keys[i].Name = "key_" + i;
                keys[i].Click += delegate { StartCapture(row); };
                if (!bindings.HasPad(i))
                {
                    string stick = settings.Get("controller", "swap", "false") == "true" ? "Right stick" : "Left stick";
                    TextAt(this, stick, x + 338, y, 138, 24, 13, Muted);
                    continue;
                }
                pads[i] = ButtonAt(this, "", x + 336, y, 140, 24, 13);
                pads[i].Name = "pad_" + i;
                pads[i].Click += delegate { SelectPad(row); };
            }
            RefreshBindings();
        }

        private void RefreshBindings()
        {
            for (int i = 0; i < bindings.Count; i++)
            {
                keys[i].Text = bindings.KeyName(i);
                keys[i].AccessibleName = bindings.Name(i) + " keyboard or mouse " + keys[i].Text;
                if (pads[i] != null)
                {
                    pads[i].Text = bindings.PadName(i) + "  ▾";
                    pads[i].AccessibleName = bindings.Name(i) + " controller " + bindings.PadName(i);
                }
            }
        }

        private void SelectPad(int row)
        {
            padRow = row;
            while (padMenu.Items.Count > 0) padMenu.Items[0].Dispose();
            foreach (int option in Bindings.PadOptions)
            {
                int value = option;
                if (value == 6 && row != bindings.Count - 1) continue;
                var item = new ToolStripMenuItem(Bindings.PadLabel(value, sony));
                item.Checked = bindings.PadName(row) == item.Text;
                item.Click += delegate {
                    if (bindings.AssignPad(padRow, value)) RefreshBindings();
                };
                padMenu.Items.Add(item);
            }
            padMenu.Show(pads[row], new Point(0, pads[row].Height));
        }

        private void StartCapture(int row)
        {
            capture = row;
            Mark(keys[row], true);
            keys[row].Text = "Press input";
            hint.Text = bindings.Name(row) + "  /  Press a key or mouse button. Esc cancels.";
            Application.AddMessageFilter(this);
        }

        internal void CancelCapture()
        {
            if (capture < 0) return;
            Application.RemoveMessageFilter(this);
            Mark(keys[capture], false);
            capture = -1;
            RefreshBindings();
            hint.Text = Help;
        }

        // Capture before WinForms interprets Tab, Enter, arrows or a mouse
        // click as navigation. Normal navigation resumes after one binding.
        public bool PreFilterMessage(ref Message msg)
        {
            if (capture < 0) return false;
            int value;
            switch (msg.Msg)
            {
                case 0x100:
                case 0x104:
                    Keys key = (Keys)msg.WParam.ToInt32();
                    if (key == Keys.Escape) { CancelCapture(); return true; }
                    if ((msg.LParam.ToInt64() & 0x40000000L) != 0) return true;
                    value = Bindings.FromKey(key, (msg.LParam.ToInt64() & 0x1000000L) != 0);
                    break;
                case 0x201: value = -1; break;
                case 0x204: value = -2; break;
                case 0x207: value = -3; break;
                case 0x20B: value = (msg.WParam.ToInt64() >> 16) == 1 ? -8 : -9; break;
                default: return false;
            }
            if (value != 0 && bindings.AssignKey(capture, value)) CancelCapture();
            else hint.Text = "Choose another key or mouse button. Esc cancels.";
            return true;
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                CancelCapture();
                padMenu.Dispose();
            }
            base.Dispose(disposing);
        }
    }
}
