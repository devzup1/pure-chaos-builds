using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;

namespace PureChaos
{
    // Godot ConfigFile writes the launcher's settings as scalar Variant literals.
    // Preserve the rest of the document, including settings from newer releases.
    internal sealed class Preferences
    {
        private static readonly Encoding Utf8 = new UTF8Encoding(false, true);
        private static readonly Regex Header = new Regex(@"^\s*\[([^\]]+)\]\s*(?:;.*)?$");
        private static readonly Regex Assignment = new Regex(
            @"^\s*([A-Za-z0-9_-]+)\s*=\s*(?<value>(?:""(?:\\.|[^""\\])*""|[^"";])*)");

        private sealed class Section
        {
            public int End;
            public readonly Dictionary<string, int> Lines = new Dictionary<string, int>();
        }

        private sealed class Document
        {
            private readonly List<string> lines;
            private readonly string newline;
            private readonly Dictionary<string, Section> sections = new Dictionary<string, Section>();

            public Document(string text)
            {
                newline = text.Contains("\r\n") ? "\r\n" : "\n";
                lines = text.Length == 0 ? new List<string>() :
                    new List<string>(text.Split(new[] { "\r\n", "\n", "\r" }, StringSplitOptions.None));
                Section current = null;
                for (int i = 0; i < lines.Count; i++)
                {
                    Match heading = Header.Match(lines[i].TrimStart('\uFEFF'));
                    if (heading.Success)
                    {
                        string name = heading.Groups[1].Value.Trim();
                        if (!sections.TryGetValue(name, out current))
                            sections.Add(name, current = new Section());
                        current.End = i + 1;
                        continue;
                    }
                    if (current == null) continue;
                    Match match = Assignment.Match(lines[i]);
                    if (!match.Success) continue;
                    current.Lines[match.Groups[1].Value] = i;
                    current.End = i + 1;
                }
            }

            public string Get(string section, string key)
            {
                Section group;
                int index;
                if (!sections.TryGetValue(section, out group) || !group.Lines.TryGetValue(key, out index))
                    return null;
                return Assignment.Match(lines[index]).Groups["value"].Value.Trim();
            }

            public string Apply(Dictionary<string, Dictionary<string, string>> changes)
            {
                var added = new SortedDictionary<int, List<string>>();
                foreach (var section in changes)
                {
                    Section group;
                    if (!sections.TryGetValue(section.Key, out group))
                    {
                        if (lines.Count > 0 && lines[lines.Count - 1] != "") lines.Add("");
                        lines.Add("[" + section.Key + "]");
                        foreach (var pair in section.Value) lines.Add(pair.Key + "=" + pair.Value);
                        lines.Add("");
                        continue;
                    }
                    foreach (var pair in section.Value)
                    {
                        int index;
                        if (group.Lines.TryGetValue(pair.Key, out index))
                        {
                            string line = lines[index];
                            Group value = Assignment.Match(line).Groups["value"];
                            int end = value.Index + value.Value.TrimEnd().Length;
                            lines[index] = line.Substring(0, value.Index) + pair.Value + line.Substring(end);
                        }
                        else
                        {
                            List<string> rows;
                            if (!added.TryGetValue(group.End, out rows))
                                added.Add(group.End, rows = new List<string>());
                            rows.Add(pair.Key + "=" + pair.Value);
                        }
                    }
                }
                // Apply the insertions from bottom to top so existing indices remain valid.
                var positions = new List<int>(added.Keys);
                positions.Reverse();
                foreach (int position in positions) lines.InsertRange(position, added[position]);
                return String.Join(newline, lines);
            }
        }

        private readonly string path;
        private Document current;
        private readonly Dictionary<string, Dictionary<string, string>> changes =
            new Dictionary<string, Dictionary<string, string>>();

        public Preferences(string path)
        {
            this.path = Path.GetFullPath(path);
            current = new Document(Read());
        }

        public bool Dirty { get { return changes.Count != 0; } }

        public string Get(string section, string key, string fallback)
        {
            Dictionary<string, string> group;
            string value;
            if (changes.TryGetValue(section, out group) && group.TryGetValue(key, out value)) return value;
            return current.Get(section, key) ?? fallback;
        }

        public void Set(string section, string key, string value)
        {
            if (String.IsNullOrWhiteSpace(value) || value.IndexOfAny(new[] { '\r', '\n' }) >= 0)
                throw new ArgumentException("Expected one setting value.", "value");
            if (value == Get(section, key, null)) return;
            Dictionary<string, string> group;
            if (!changes.TryGetValue(section, out group))
                changes.Add(section, group = new Dictionary<string, string>());
            if (value == current.Get(section, key))
            {
                group.Remove(key);
                if (group.Count == 0) changes.Remove(section);
            }
            else group[key] = value;
        }

        private string Read()
        {
            try { return Utf8.GetString(File.ReadAllBytes(path)); }
            catch (FileNotFoundException) { return ""; }
            catch (DirectoryNotFoundException) { return ""; }
        }

        public void Save()
        {
            if (!Dirty) return;
            // Re-read just before writing so unrelated changes made during editing survive.
            string text = new Document(Read()).Apply(changes);
            string folder = Path.GetDirectoryName(path);
            Directory.CreateDirectory(folder);
            string temporary = Path.Combine(folder, Guid.NewGuid().ToString("N") + ".tmp");
            try
            {
                using (var file = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                {
                    byte[] bytes = Utf8.GetBytes(text);
                    file.Write(bytes, 0, bytes.Length);
                    file.Flush(true);
                }
                if (File.Exists(path)) File.Replace(temporary, path, null);
                else File.Move(temporary, path);
                current = new Document(text);
                changes.Clear();
            }
            finally
            {
                if (File.Exists(temporary)) File.Delete(temporary);
            }
        }
    }
}
