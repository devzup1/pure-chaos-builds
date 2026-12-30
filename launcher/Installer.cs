using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

namespace PureChaos
{
    // One launcher per installation. The temporary helper uses the same lock
    // after the original launcher exits, so Windows can replace its executable.
    internal sealed class InstallLock : IDisposable
    {
        private readonly Mutex mutex;
        private bool held;

        public InstallLock(string root)
        {
            using (var hash = SHA256.Create())
            {
                var normalized = Path.GetFullPath(root).TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
                var path = Encoding.UTF8.GetBytes(normalized.ToUpperInvariant());
                mutex = new Mutex(false, @"Local\PureChaos-" + BitConverter.ToString(hash.ComputeHash(path)));
            }
        }

        public bool Enter(int milliseconds)
        {
            try { held = mutex.WaitOne(milliseconds); }
            catch (AbandonedMutexException) { held = true; }
            return held;
        }

        public void Dispose()
        {
            if (held)
            {
                mutex.ReleaseMutex();
                held = false;
            }
            mutex.Dispose();
        }
    }

    internal sealed class Installer
    {
        internal const string WorkName = ".purechaos-update";
        internal const string LauncherName = "PlayPureChaos.exe";
        private const string GameName = "Game/Pure Chaos.exe";
        private readonly string root, work, payload, backup, plan, journal, owner;
        private readonly List<string> changes = new List<string>();

        public Installer(string installDir)
        {
            root = Path.GetFullPath(installDir);
            work = Path.Combine(root, WorkName);
            payload = Path.Combine(work, "new");
            backup = Path.Combine(work, "old");
            plan = Path.Combine(work, "ready.txt");
            journal = Path.Combine(work, "applying.txt");
            owner = Path.Combine(work, "purechaos.marker");
        }

        public static Version GameVersion(string directory)
        {
            var info = FileVersionInfo.GetVersionInfo(Path.Combine(directory, GameName));
            return new Version(info.ProductMajorPart, info.ProductMinorPart, info.ProductBuildPart);
        }

        public bool NeedsRestart { get { return changes.Contains(LauncherName); } }

        // Only the updater's own files may be removed. Never recurse into an
        // existing user directory or follow a junction during cleanup.
        private static void CheckPath(string directory, string relative)
        {
            string current = directory;
            foreach (string part in relative.Split('/'))
            {
                current = Path.Combine(current, part);
                if ((File.Exists(current) || Directory.Exists(current)) &&
                    (File.GetAttributes(current) & FileAttributes.ReparsePoint) != 0)
                    throw new IOException("A link in the update path prevents installation.");
            }
        }

        private static void RemoveStagedFiles(string folder)
        {
            if (!Directory.Exists(folder)) return;
            foreach (string file in Directory.GetFiles(folder))
            {
                string relative = Path.GetFileName(file);
                if (!Package.Managed(relative)) throw new IOException("Unexpected update file.");
                CheckPath(folder, relative);
                File.Delete(file);
            }
            if (Directory.Exists(Path.Combine(folder, "Game")))
            {
                CheckPath(folder, "Game/nvidia");
                foreach (string sub in new[] { "Game/nvidia", "Game" })
                {
                    string path = Path.Combine(folder, sub);
                    if (!Directory.Exists(path)) continue;
                    foreach (string file in Directory.GetFiles(path))
                    {
                        var relative = sub + "/" + Path.GetFileName(file);
                        if (!Package.Managed(relative)) throw new IOException("Unexpected update file.");
                        CheckPath(folder, relative);
                        File.Delete(file);
                    }
                    Directory.Delete(path);
                }
            }
            Directory.Delete(folder);
        }

        public void Recover()
        {
            if (!Directory.Exists(work)) return;
            CheckPath(root, WorkName);
            CheckPath(work, "purechaos.marker");
            if (!File.Exists(owner) || File.ReadAllText(owner) != "Pure Chaos update") return;
            if (File.Exists(journal))
            {
                var paths = ReadPlan(journal);
                for (int index = paths.Count - 1; index >= 0; index--)
                {
                    string name = paths[index].Substring(1);
                    string original = Path.Combine(backup, name);
                    string destination = Path.Combine(root, name);
                    if (File.Exists(original))
                    {
                        if (File.Exists(destination)) File.Replace(original, destination, Path.Combine(payload, name));
                        else File.Move(original, destination);
                    }
                    else if (paths[index][0] == '+' && !File.Exists(Path.Combine(payload, name)) && File.Exists(destination))
                    {
                        // A newly created file has no original. Return it to
                        // staging so repeating recovery remains safe.
                        File.Move(destination, Path.Combine(payload, name));
                    }
                }
                File.Delete(journal);
            }
            foreach (string name in new[] { "ready.txt", "release.zip", "finish.exe" })
            {
                CheckPath(work, name);
                File.Delete(Path.Combine(work, name));
            }
            CheckPath(work, "new");
            CheckPath(work, "old");
            RemoveStagedFiles(payload);
            RemoveStagedFiles(backup);
            File.Delete(owner);
            Directory.Delete(work);
        }

        private List<string> ReadPlan(string file)
        {
            var paths = new List<string>();
            var seen = new HashSet<string>(StringComparer.Ordinal);
            foreach (string line in File.ReadAllLines(file))
            {
                if (line.Length < 2 || (line[0] != '+' && line[0] != '='))
                    throw new InvalidDataException("Invalid update plan.");
                string name = line.Substring(1);
                if (!Package.Managed(name) || !seen.Add(name))
                    throw new InvalidDataException("Invalid update plan.");
                CheckPath(root, name);
                CheckPath(work, "new/" + name);
                CheckPath(work, "old/" + name);
                paths.Add(line);
            }
            if (!seen.Contains(GameName)) throw new InvalidDataException("The update has no game.");
            return paths;
        }

        private static bool SameFile(string original, string next)
        {
            if (!File.Exists(original) || new FileInfo(original).Length != new FileInfo(next).Length)
                return false;
            using (var hash = SHA256.Create())
            using (var a = File.OpenRead(original))
            using (var b = File.OpenRead(next))
                return Convert.ToBase64String(hash.ComputeHash(a)) == Convert.ToBase64String(hash.ComputeHash(b));
        }

        public void Prepare(GitHubFeed feed, ReleaseInfo release, CancellationToken cancel, Action<string, int> progress)
        {
            Prepare(feed.Download, release, cancel, progress);
        }

        internal void Prepare(Action<ReleaseInfo, string, CancellationToken, Action<int>> download,
                              ReleaseInfo release, CancellationToken cancel, Action<string> progress)
        {
            Prepare(download, release, cancel, (message, percent) => progress(message));
        }

        private void Prepare(Action<ReleaseInfo, string, CancellationToken, Action<int>> download,
                             ReleaseInfo release, CancellationToken cancel, Action<string, int> progress)
        {
            Recover();
            if (Directory.Exists(work)) throw new IOException("The staging directory already exists.");
            Directory.CreateDirectory(work);
            File.WriteAllText(owner, "Pure Chaos update");
            try
            {
                var zip = Path.Combine(work, "release.zip");
                download(release, zip, cancel, percent =>
                    progress("Downloading v" + release.Version + "  ·  " + percent + "%", percent));
                progress("Verifying v" + release.Version + "…", 100);
                Package.Unpack(zip, payload, release.Version, cancel);
                File.Delete(zip);
                Plan(release.Version, cancel);
            }
            catch
            {
                Recover();
                throw;
            }
        }

        internal void Plan(Version version, CancellationToken cancel)
        {
            if (version <= GameVersion(root) || version != GameVersion(payload))
                throw new InvalidDataException("The package version does not match the update.");
            changes.Clear();
            foreach (string path in Directory.GetFiles(payload, "*", SearchOption.AllDirectories))
            {
                cancel.ThrowIfCancellationRequested();
                string name = path.Substring(payload.Length + 1).Replace('\\', '/');
                if (!Package.Managed(name)) throw new InvalidDataException("Unexpected file in the update.");
                CheckPath(root, name);
                if (!SameFile(Path.Combine(root, name), path)) changes.Add(name);
            }
            // Leave the running installation intact until all files are verified.
            changes.Remove(GameName);
            changes.Add(GameName);
            File.WriteAllLines(plan, changes.ConvertAll(name => (File.Exists(Path.Combine(root, name)) ? "=" : "+") + name));
        }

        public void StartHelper()
        {
            string helper = Path.Combine(work, "finish.exe");
            File.Copy(Path.Combine(root, LauncherName), helper);
            StartProcess(helper, "--finish-update");
        }

        private static void StartProcess(string path, string argument)
        {
            using (var child = Process.Start(new ProcessStartInfo(path, argument) {
                UseShellExecute = false, WorkingDirectory = Path.GetDirectoryName(path)
            }))
            {
                if (child == null) throw new IOException("Windows could not start the updater.");
            }
        }

        public void Commit()
        {
            var paths = ReadPlan(plan);
            if (GameVersion(payload) <= GameVersion(root))
                throw new InvalidDataException("The installed game is already up to date.");
            // Reject a running game before moving any files. File.Replace also
            // protects a binary that becomes busy during the installation.
            using (new FileStream(Path.Combine(root, GameName), FileMode.Open, FileAccess.ReadWrite, FileShare.None)) { }
            File.Move(plan, journal);
            try
            {
                foreach (string line in paths)
                {
                    string name = line.Substring(1);
                    var next = Path.Combine(payload, name);
                    var previous = Path.Combine(backup, name);
                    var target = Path.Combine(root, name);
                    if (File.Exists(target) != (line[0] == '='))
                        throw new IOException("Installation changed during the update.");
                    if (File.Exists(target))
                    {
                        Directory.CreateDirectory(Path.GetDirectoryName(previous));
                        File.Replace(next, target, previous);
                    }
                    else
                    {
                        Directory.CreateDirectory(Path.GetDirectoryName(target));
                        File.Move(next, target);
                    }
                }
                File.Delete(journal);
            }
            catch
            {
                Recover();
                throw;
            }
        }

        public static int FinishUpdate()
        {
            var worker = new FileInfo(Process.GetCurrentProcess().MainModule.FileName);
            if (worker.Name != "finish.exe" || worker.Directory.Name != WorkName ||
                worker.Directory.Parent == null) return 2;
            string dir = worker.Directory.Parent.FullName;
            var session = new Installer(dir);
            bool success = false;
            using (var gate = new InstallLock(dir))
            {
                if (!gate.Enter(15000)) return 1;
                try
                {
                    if (File.Exists(session.owner) && File.ReadAllText(session.owner) == "Pure Chaos update" &&
                        File.Exists(session.plan) && !File.Exists(session.journal))
                    {
                        session.Commit();
                        success = true;
                    }
                }
                catch (Exception)
                {
                    // The next launcher recovers any unfinished file replacement.
                }
                StartProcess(Path.Combine(dir, LauncherName), success ? "--updated" : "--update-failed");
            }
            return success ? 0 : 1;
        }
    }
}
