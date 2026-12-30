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

        internal ChangelogPage(float scale, string version, string notes, Action close, EventHandler play)
            : base(scale, "Changelog", close)
        {
            var status = TextAt(this, "Updated to " + version, 716, 17, 292, 54, 19, Gold);
            status.TextAlign = ContentAlignment.MiddleRight;
            TextAt(this, "What's new in Pure Chaos", 48, 95, 940, 46, 25, Ivory);
            var body = new Panel { Bounds = Rect(48, 155, 944, 334), AutoScroll = true, AccessibleName = "Release notes" };
            Controls.Add(body);
            int y = 0;
            foreach (string line in notes.Split(new[] { Environment.NewLine }, StringSplitOptions.RemoveEmptyEntries))
            {
                var note = TextAt(body, line, 26, 0, 890, 24, 18, Ivory);
                note.TextAlign = ContentAlignment.TopLeft;
                note.Top = y;
                note.Height = TextRenderer.MeasureText(line, note.Font, new Size(note.Width, int.MaxValue),
                    TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix | TextFormatFlags.TextBoxControl).Height;
                var mark = TextAt(body, "•", 0, 0, 24, 24, 18, Gold);
                mark.TextAlign = ContentAlignment.TopLeft;
                mark.Top = y;
                y += note.Height + Pixels(15);
            }
            var start = ButtonAt(this, "Play", 842, 523, 166, 42, 17);
            Mark(start, true);
            start.Click += play;
        }
    }
}
