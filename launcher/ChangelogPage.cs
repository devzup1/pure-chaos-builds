using System;
using System.Drawing;
using System.IO;
using System.Text;
using System.Windows.Forms;

namespace PureChaos
{
    internal sealed class ChangelogPage : LauncherPage
    {
        // Read the installed version's section from the same guide shipped with every update.
        internal static string ReadNotes(string directory, string version)
        {
            const string prefix = "WHAT CHANGED IN ";
            string heading = prefix + version.TrimStart('v');
            var notes = new StringBuilder();
            bool found = false;
            try
            {
                foreach (string raw in File.ReadLines(Path.Combine(directory, "Read me.txt")))
                {
                    string line = raw.Trim();
                    if (line == "EQUIPPING SPELLS") break;
                    if (line.StartsWith(prefix, StringComparison.Ordinal))
                    {
                        if (found) break;
                        found = line == heading;
                    }
                    else if (found && line.Length > 0)
                    {
                        if (notes.Length > 0) notes.AppendLine().AppendLine();
                        notes.Append(line);
                    }
                }
            }
            catch (IOException) { return ""; }
            catch (UnauthorizedAccessException) { return ""; }
            return notes.ToString();
        }

        private readonly Panel body;
        internal ChangelogPage(float scale, string version, string notes, Action close, EventHandler play, bool updated = true)
            : base(scale, "Changelog", close)
        {
            var status = TextAt(this, (updated ? "Updated to " : "Installed ") + version, 716, 17, 292, 54, 19, Gold);
            status.TextAlign = ContentAlignment.MiddleRight;
            var title = TextAt(this, "Pure Chaos " + version, 48, 95, 675, 46, 25, Ivory);
            var versions = new ComboBox {
                Bounds = Rect(790, 103, 202, 36), DropDownStyle = ComboBoxStyle.DropDownList,
                Font = new Font("Segoe UI", 18 * scale, GraphicsUnit.Pixel), AccessibleName = "Release version"
            };
            const string prefix = "WHAT CHANGED IN ";
            versions.Items.Add(version);
            try
            {
                foreach (string line in File.ReadLines(Path.Combine(Program.Root, "Read me.txt")))
                {
                    if (!line.StartsWith(prefix, StringComparison.Ordinal)) continue;
                    string item = "v" + line.Substring(prefix.Length).Trim();
                    if (!versions.Items.Contains(item)) versions.Items.Add(item);
                }
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
            versions.SelectedIndex = 0;
            Controls.Add(versions);
            body = new Panel { Bounds = Rect(48, 155, 944, 334), AutoScroll = true, AccessibleName = "Release notes" };
            Controls.Add(body);
            ShowNotes(notes);
            versions.SelectedIndexChanged += delegate {
                string selected = (string)versions.SelectedItem;
                title.Text = "Pure Chaos " + selected;
                string text = selected == version ? notes : ReadNotes(Program.Root, selected);
                ShowNotes(text.Length > 0 ? text : "Release notes are unavailable.");
            };
            var start = ButtonAt(this, "Play", 842, 523, 166, 42, 17);
            Mark(start, true);
            start.Click += play;
        }

        private void ShowNotes(string notes)
        {
            body.AutoScrollPosition = Point.Empty;
            body.SuspendLayout();
            while (body.Controls.Count > 0) body.Controls[0].Dispose();
            int y = 0;
            foreach (string line in notes.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries))
            {
                if (line.StartsWith("## ", StringComparison.Ordinal))
                {
                    if (y > 0) y += Pixels(8);
                    var heading = TextAt(body, line.Substring(3), 0, 0, 916, 30, 21, Gold);
                    heading.Top = y;
                    y += heading.Height + Pixels(5);
                    continue;
                }
                string text = line.StartsWith("- ", StringComparison.Ordinal) ? line.Substring(2) : line;
                var note = TextAt(body, text, 26, 0, 890, 24, 18, Ivory);
                note.TextAlign = ContentAlignment.TopLeft;
                note.Top = y;
                note.Height = TextRenderer.MeasureText(text, note.Font, new Size(note.Width, int.MaxValue),
                    TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix | TextFormatFlags.TextBoxControl).Height + Pixels(2);
                var mark = TextAt(body, "•", 0, 0, 24, 24, 18, Gold);
                mark.TextAlign = ContentAlignment.TopLeft;
                mark.Top = y;
                y += note.Height + Pixels(11);
            }
            body.ResumeLayout(true);
        }
    }
}
