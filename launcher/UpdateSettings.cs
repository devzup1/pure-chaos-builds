using System;
using System.IO;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace PureChaos
{
    internal sealed class UpdateSettings
    {
        private static readonly Encoding Utf8 = new UTF8Encoding(false, true);
        private static readonly byte[] Entropy = Encoding.ASCII.GetBytes("PureChaos/GitHubUpdates/1");

        public string Repository { get; private set; }
        public string ReadToken { get; private set; }

        private UpdateSettings(string repository, string token)
        {
            Repository = repository;
            ReadToken = token;
        }

        public static UpdateSettings Create(string repo, string token)
        {
            repo = (repo ?? "").Trim();
            if (repo.Length == 0)
                return new UpdateSettings("", "");

            // Only accept two literal GitHub path components, never a URL or a relative path.
            if (!Regex.IsMatch(repo, @"\A[A-Za-z0-9](?:[A-Za-z0-9_-]{0,37}[A-Za-z0-9])?/[A-Za-z0-9_.-]{1,100}\z") ||
                repo.EndsWith("/.", StringComparison.Ordinal) || repo.EndsWith("/..", StringComparison.Ordinal))
                throw new ArgumentException("Enter the GitHub repository as owner/repository.");

            token = (token ?? "").Trim();
            if (token.Length != 0 && !Regex.IsMatch(token, @"\A[A-Za-z0-9_.-]{1,512}\z"))
                throw new ArgumentException("Enter a valid GitHub read token or leave it blank.");
            return new UpdateSettings(repo, token);
        }

        private static string UserFile()
        {
            string root = Environment.GetEnvironmentVariable("APPDATA") ?? Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData,
                Environment.SpecialFolderOption.DoNotVerify);
            if (string.IsNullOrEmpty(root))
                throw new IOException("The Windows application data folder is unavailable.");
            return Path.Combine(root, "PureChaos", "updates.dat");
        }

        public static UpdateSettings Load(string installDir)
        {
            return LoadFrom(installDir, UserFile());
        }

        // A user override always takes precedence over the optional packaged repository.
        internal static UpdateSettings LoadFrom(string installDir, string userFile)
        {
            byte[] saved = ReadFile(userFile);
            if (saved != null)
            {
                try
                {
                    byte[] plain = ProtectedData.Unprotect(saved, Entropy, DataProtectionScope.CurrentUser);
                    try
                    {
                        string[] parts = Utf8.GetString(plain).Split('\n');
                        if (parts.Length == 2 && parts[0].Length != 0)
                        {
                            var settings = Create(parts[0], parts[1]);
                            if (settings.Repository.Length != 0)
                                return settings;
                        }
                    }
                    finally { Array.Clear(plain, 0, plain.Length); }
                }
                catch (CryptographicException) { }
                catch (ArgumentException) { }
                throw new InvalidDataException("The saved update settings are unreadable. Save a new repository or clear the settings.");
            }

            byte[] packaged = ReadFile(Path.Combine(installDir, "update-repository.txt"));
            if (packaged == null)
                return null;
            try
            {
                string repo = Utf8.GetString(packaged).TrimStart('\uFEFF').Trim();
                return repo.Length == 0 ? null : Create(repo, null);
            }
            catch (ArgumentException)
            {
                throw new InvalidDataException("The update-repository.txt file must contain only owner/repository.");
            }
        }

        private static byte[] ReadFile(string path)
        {
            try
            {
                using (var file = File.OpenRead(path))
                using (var reader = new BinaryReader(file))
                {
                    if (file.Length > 8192)
                        throw new InvalidDataException("The update settings file is too large.");
                    return reader.ReadBytes((int)file.Length);
                }
            }
            catch (FileNotFoundException) { return null; }
            catch (DirectoryNotFoundException) { return null; }
        }

        public void Save(string installDir)
        {
            // Only the per-user override is writable, including when the install is read-only.
            SaveTo(UserFile());
        }

        internal void SaveTo(string userFile)
        {
            if (Repository.Length == 0)
            {
                try { File.Delete(userFile); }
                catch (DirectoryNotFoundException) { }
                return;
            }

            // Protect the repository and its token together so a replacement cannot mix accounts.
            byte[] plain = Utf8.GetBytes(Repository + "\n" + ReadToken);
            byte[] encrypted;
            try { encrypted = ProtectedData.Protect(plain, Entropy, DataProtectionScope.CurrentUser); }
            finally { Array.Clear(plain, 0, plain.Length); }

            string directory = Path.GetDirectoryName(userFile);
            Directory.CreateDirectory(directory);
            string temporary = Path.Combine(directory, Guid.NewGuid().ToString("N") + ".tmp");
            try
            {
                using (var file = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                {
                    file.Write(encrypted, 0, encrypted.Length);
                    file.Flush(true);
                }
                if (File.Exists(userFile)) File.Replace(temporary, userFile, null);
                else File.Move(temporary, userFile);
            }
            finally
            {
                if (File.Exists(temporary)) File.Delete(temporary);
            }
        }
    }
}
