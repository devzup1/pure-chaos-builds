using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Threading;

namespace PureChaos
{
    internal static class Package
    {
        private const string Game = "Game/Pure Chaos.exe";
        private const string Launcher = "PlayPureChaos.exe";
        private const long MiB = 1024L * 1024L;
        private const long MaxExpanded = 1536 * MiB;

        private static readonly string[] Required =
        {
            Launcher, Game,
            "Game/godot_latency_upscaling.windows.template_release.x86_64.dll",
            "Game/nvidia/nvngx_dlss.dll",
            "Game/nvidia/sl.common.dll",
            "Game/nvidia/sl.dlss.dll",
            "Game/nvidia/sl.interposer.dll"
        };

        private static readonly HashSet<string> Optional = new HashSet<string>(StringComparer.Ordinal)
        {
            ".itch.toml", "Read me.txt", "Verification.txt", "Godot notices.txt", "Model credits.txt",
            "Game/nvidia/3rd-party-licenses.md", "Game/nvidia/license.txt", "Game/nvidia/nvngx_dlss.license.txt"
        };

        internal static bool Managed(string path)
        {
            return Array.IndexOf(Required, path) >= 0 || Optional.Contains(path);
        }

        public static void Unpack(string zip, string stage, Version expected, CancellationToken cancel)
        {
            if (expected == null || expected.Build < 0)
                throw new ArgumentException("The release needs a three-part version.", "expected");
            if (String.IsNullOrWhiteSpace(stage))
                throw new ArgumentException("A staging directory is required.", "stage");

            cancel.ThrowIfCancellationRequested();
            var root = new DirectoryInfo(Path.GetFullPath(stage));
            if (root.Parent == null)
                throw new InvalidDataException("A drive root cannot be used for staging.");
            CheckDirectory(root.Parent);
            if (root.Exists)
            {
                CheckDirectory(root);
                using (var entries = root.EnumerateFileSystemInfos().GetEnumerator())
                    if (entries.MoveNext())
                        throw new InvalidDataException("The staging directory must be empty.");
            }
            else if (File.Exists(root.FullName))
                throw new InvalidDataException("The staging path is already a file.");

            using (var input = new FileStream(zip, FileMode.Open, FileAccess.Read, FileShare.Read))
            {
                if (input.Length > MaxExpanded)
                    throw new InvalidDataException("The release archive is too large.");
                using (var archive = new ZipArchive(input, ZipArchiveMode.Read))
                {
                    var files = Inspect(archive, cancel);
                    foreach (string path in Required)
                        if (!files.ContainsKey(path))
                            throw new InvalidDataException("The release is missing " + path + ".");

                    cancel.ThrowIfCancellationRequested();
                    root.Create();
                    CheckDirectory(root);
                    var buffer = new byte[128 * 1024];
                    foreach (var file in files)
                    {
                        cancel.ThrowIfCancellationRequested();
                        string path = Path.Combine(root.FullName, file.Key.Replace('/', Path.DirectorySeparatorChar));
                        var parent = Directory.CreateDirectory(Path.GetDirectoryName(path));
                        CheckDirectory(parent);
                        CopyEntry(file.Value, path, buffer, cancel);
                        if (file.Key.EndsWith(".exe", StringComparison.Ordinal) ||
                            file.Key.EndsWith(".dll", StringComparison.Ordinal))
                            CheckBinary(path, file.Key.EndsWith(".dll", StringComparison.Ordinal));
                    }
                }
            }

            cancel.ThrowIfCancellationRequested();
            var info = FileVersionInfo.GetVersionInfo(Path.Combine(root.FullName, "Game", "Pure Chaos.exe"));
            if (info.ProductMajorPart != expected.Major || info.ProductMinorPart != expected.Minor ||
                info.ProductBuildPart != expected.Build || info.ProductPrivatePart != Math.Max(0, expected.Revision))
                throw new InvalidDataException("The game executable does not match release " + expected + ".");
        }

        private static void CheckDirectory(DirectoryInfo directory)
        {
            for (var current = directory; current != null; current = current.Parent)
            {
                var attributes = File.GetAttributes(current.FullName);
                if ((attributes & FileAttributes.Directory) == 0 || (attributes & FileAttributes.ReparsePoint) != 0)
                    throw new InvalidDataException("The staging path must use ordinary directories.");
            }
        }

        private static Dictionary<string, ZipArchiveEntry> Inspect(ZipArchive archive, CancellationToken cancel)
        {
            if (archive.Entries.Count > 128)
                throw new InvalidDataException("Too many entries in the release archive.");
            var files = new Dictionary<string, ZipArchiveEntry>(StringComparer.Ordinal);
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            var required = new HashSet<string>(Required, StringComparer.Ordinal);
            long remaining = MaxExpanded;
            foreach (var entry in archive.Entries)
            {
                cancel.ThrowIfCancellationRequested();
                string name = entry.FullName;
                bool directory = name.EndsWith("/", StringComparison.Ordinal);
                string path = directory ? name.Substring(0, name.Length - 1) : name;
                if (path.Length > 200 || !seen.Add(path))
                    throw new InvalidDataException("Duplicate or oversized release path.");
                foreach (string part in path.Split('/'))
                    if (part.Length == 0 || part.EndsWith(".", StringComparison.Ordinal) ||
                        part.EndsWith(" ", StringComparison.Ordinal) || part.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0)
                        throw new InvalidDataException("Unsafe release path.");

                // ZIP uses Unix file type bits above the Windows attribute flags.
                int attributes = entry.ExternalAttributes;
                int type = (attributes >> 16) & 0xf000;
                if ((attributes & (int)FileAttributes.ReparsePoint) != 0 ||
                    (type != 0 && type != (directory ? 0x4000 : 0x8000)) ||
                    (!directory && (attributes & (int)FileAttributes.Directory) != 0))
                    throw new InvalidDataException("The release contains a link or a special file.");

                long limit = path == Game ? 1024 * MiB : path == Launcher ? 64 * MiB :
                    path.EndsWith(".dll", StringComparison.OrdinalIgnoreCase) ? 256 * MiB : 8 * MiB;
                if (entry.Length < 0 || entry.Length > limit || entry.Length > remaining ||
                    (directory && entry.Length != 0))
                    throw new InvalidDataException("The expanded release is too large.");
                remaining -= entry.Length;
                if (directory || (!required.Contains(path) && !Optional.Contains(path)))
                    continue;

                if (required.Contains(path) && entry.Length == 0)
                    throw new InvalidDataException("An essential release file is empty.");
                files.Add(path, entry);
            }
            return files;
        }

        private static void CopyEntry(ZipArchiveEntry entry, string path, byte[] buffer, CancellationToken cancel)
        {
            using (var source = entry.Open())
            using (var destination = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None))
            {
                long remaining = entry.Length;
                while (true)
                {
                    cancel.ThrowIfCancellationRequested();
                    int count = source.Read(buffer, 0, buffer.Length);
                    if (count == 0) break;
                    if (count > remaining)
                        throw new InvalidDataException("A release file exceeded its declared size.");
                    destination.Write(buffer, 0, count);
                    remaining -= count;
                }
                if (remaining != 0)
                    throw new InvalidDataException("A release file was truncated.");
            }
        }

        // Inspect the PE header as data. Never load the new executable or libraries.
        private static void CheckBinary(string path, bool dll)
        {
            using (var reader = new BinaryReader(File.OpenRead(path)))
            {
                var stream = reader.BaseStream;
                if (stream.Length < 64 || reader.ReadUInt16() != 0x5a4d)
                    throw new InvalidDataException("Bad Windows binary in the release.");
                stream.Position = 60;
                uint offset = reader.ReadUInt32();
                if (offset > stream.Length - 24)
                    throw new InvalidDataException("Bad PE header in the release.");
                stream.Position = offset;
                if (reader.ReadUInt32() != 0x4550 || reader.ReadUInt16() != 0x8664)
                    throw new InvalidDataException("The release needs Windows x64 binaries.");
                stream.Position = offset + 22;
                int flags = reader.ReadUInt16();
                if ((flags & 2) == 0 || ((flags & 0x2000) != 0) != dll)
                    throw new InvalidDataException("Unrecognized Windows binary type.");
            }
        }
    }
}
