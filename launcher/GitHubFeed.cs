using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Net;
using System.Net.Cache;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;

namespace PureChaos
{
    internal sealed class ReleaseInfo
    {
        public Version Version;
        public long Size;
        public string Digest;
        public long AssetId;
    }

    internal sealed class GitHubFeed
    {
        private const string Api = "api.github.com";
        private const string AssetName = "Pure-Chaos-Windows-x64.zip";
        private const int MetadataLimit = 8 * 1024 * 1024;
        private readonly string releases;
        private readonly string readToken;

        private sealed class FeedError : IOException
        {
            internal FeedError(string message) : base(message) { }
        }

        public GitHubFeed(string repository, string readToken)
        {
            if (repository == null || !Regex.IsMatch(repository,
                @"\A[A-Za-z0-9](?:[A-Za-z0-9_-]{0,37}[A-Za-z0-9])?/[A-Za-z0-9._-]{1,100}\z") ||
                repository.EndsWith("/.", StringComparison.Ordinal) || repository.EndsWith("/..", StringComparison.Ordinal) ||
                repository.EndsWith(".git", StringComparison.OrdinalIgnoreCase))
                throw new ArgumentException("Enter a GitHub repository as owner/repo.", "repository");
            if (!String.IsNullOrEmpty(readToken) && !Regex.IsMatch(readToken, @"\A[A-Za-z0-9_.-]{1,512}\z"))
                throw new ArgumentException("The GitHub read token has an invalid format.", "readToken");
            releases = "https://" + Api + "/repos/" + repository + "/releases";
            this.readToken = readToken;
        }

        public ReleaseInfo Latest(CancellationToken token)
        {
            object latest = Fetch(new Uri(releases + "/latest"), false, true, token, ReadMetadata);
            if (latest != null) return ParseRelease(latest);

            // GitHub also returns 404 for private repositories without access.
            // Only treat a missing latest release as empty if listing succeeds.
            object list = Fetch(new Uri(releases + "?per_page=1"), false, false, token, ReadMetadata);
            return VerifyNoRelease(list);
        }

        private static ReleaseInfo VerifyNoRelease(object list)
        {
            var items = list as object[];
            if (items == null) throw InvalidMetadata();
            foreach (object item in items)
            {
                var release = item as Dictionary<string, object>;
                if (release == null || !Unpublished(release))
                    throw new FeedError("GitHub could not identify a latest release. Check repository access.");
            }
            return null;
        }

        public void Download(ReleaseInfo release, string destination, CancellationToken cancel, Action<int> percent)
        {
            cancel.ThrowIfCancellationRequested();
            if (release == null || release.AssetId <= 0 || release.Size <= 0 || !ValidDigest(release.Digest))
                throw InvalidMetadata();
            Uri asset = new Uri(releases + "/assets/" + release.AssetId.ToString(CultureInfo.InvariantCulture));
            Fetch(asset, true, false, cancel, delegate(HttpWebResponse response, CancellationToken token)
            {
                if (response.ContentLength >= 0 && response.ContentLength != release.Size)
                    throw new FeedError("The download size differs from the published release.");
                using (Stream stream = response.GetResponseStream())
                    WriteVerified(stream, release, destination, token, percent);
                return null;
            });
        }

        private HttpWebRequest CreateRequest(Uri uri, bool download)
        {
            if (!Allowed(uri) || (uri.Host != Api && !download))
                throw new FeedError("GitHub returned an unexpected address.");
            var request = (HttpWebRequest)WebRequest.Create(uri);
            request.AllowAutoRedirect = false;
            request.Timeout = 30000;
            request.ReadWriteTimeout = 30000;
            request.CachePolicy = new RequestCachePolicy(RequestCacheLevel.NoCacheNoStore);
            request.UserAgent = "PlayPureChaos/1.0";
            request.Accept = download ? "application/octet-stream" : "application/vnd.github+json";
            if (uri.Host == Api)
            {
                request.Headers["X-GitHub-Api-Version"] = "2026-03-10";
                if (!String.IsNullOrEmpty(readToken))
                    request.Headers[HttpRequestHeader.Authorization] = "Bearer " + readToken;
            }
            return request;
        }

        private static bool Allowed(Uri uri)
        {
            return uri.IsAbsoluteUri && uri.Scheme == Uri.UriSchemeHttps && uri.Port == 443 &&
                   uri.UserInfo.Length == 0 && uri.Fragment.Length == 0 &&
                   (uri.Host == Api || uri.Host == "release-assets.githubusercontent.com" ||
                    uri.Host == "objects.githubusercontent.com");
        }

        private static Uri Redirect(Uri previous, string location)
        {
            Uri next;
            if (String.IsNullOrEmpty(location) || !Uri.TryCreate(previous, location, out next) ||
                !Allowed(next) || next.Host == Api)
                throw new FeedError("GitHub returned an unexpected download address.");
            return next;
        }

        private object Fetch(Uri uri, bool download, bool allowMissing, CancellationToken token,
                             Func<HttpWebResponse, CancellationToken, object> read)
        {
            // Older .NET Framework targets may default to TLS 1.0.
            if (ServicePointManager.SecurityProtocol != 0)
                ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072; // TLS 1.2
            for (int hop = 0; hop <= 3; hop++)
            {
                token.ThrowIfCancellationRequested();
                try
                {
                    HttpWebRequest request = CreateRequest(uri, download);
                    using (token.Register(request.Abort))
                    using (var response = (HttpWebResponse)request.GetResponse())
                    {
                        token.ThrowIfCancellationRequested();
                        int status = (int)response.StatusCode;
                        if (status == 200) return read(response, token);
                        if (!download || (status != 302 && status != 301 && status != 303 && status != 307 && status != 308))
                            throw new FeedError("GitHub returned an unexpected response.");
                        // Build a fresh request. Only the original API endpoint gets the token.
                        uri = Redirect(uri, response.Headers[HttpResponseHeader.Location]);
                    }
                }
                catch (WebException error)
                {
                    token.ThrowIfCancellationRequested();
                    using (var response = error.Response as HttpWebResponse)
                    {
                        if (response != null)
                        {
                            int status = (int)response.StatusCode;
                            if (status == 404 && allowMissing) return null;
                            if (status == 429 || (status == 403 && response.Headers["X-RateLimit-Remaining"] == "0"))
                                throw new FeedError("GitHub's request limit was reached. Try again later.");
                            if (status == 401 || status == 403 || status == 404)
                                throw new FeedError("GitHub could not access this release. Check the repository and read permissions.");
                            throw new FeedError("GitHub returned HTTP " + status + ". Try again later.");
                        }
                    }
                    if (error.Status == WebExceptionStatus.Timeout)
                        throw new FeedError("The GitHub request timed out. Try again.");
                    throw new FeedError("Could not connect to GitHub. Check your connection and try again.");
                }
                catch (FeedError)
                {
                    token.ThrowIfCancellationRequested();
                    throw;
                }
                catch (IOException)
                {
                    token.ThrowIfCancellationRequested();
                    throw new FeedError("The update transfer was interrupted. Try again.");
                }
                catch (ObjectDisposedException)
                {
                    token.ThrowIfCancellationRequested();
                    throw new FeedError("The GitHub connection closed unexpectedly.");
                }
            }
            throw new FeedError("GitHub returned too many redirects.");
        }

        private static object ReadMetadata(HttpWebResponse response, CancellationToken token)
        {
            if (response.ContentLength > MetadataLimit) throw InvalidMetadata();
            using (Stream input = response.GetResponseStream())
            using (var data = new MemoryStream())
            {
                byte[] buffer = new byte[16384];
                int count;
                while ((count = input.Read(buffer, 0, buffer.Length)) != 0)
                {
                    token.ThrowIfCancellationRequested();
                    if (data.Length + count > MetadataLimit) throw InvalidMetadata();
                    data.Write(buffer, 0, count);
                }
                token.ThrowIfCancellationRequested();
                return ParseJson(data.ToArray());
            }
        }

        private static FeedError InvalidMetadata()
        {
            return new FeedError("The GitHub release information is missing or invalid.");
        }

        private static object ParseJson(byte[] data)
        {
            try
            {
                var json = new JavaScriptSerializer { MaxJsonLength = MetadataLimit, RecursionLimit = 32 };
                object result = json.DeserializeObject(new UTF8Encoding(false, true).GetString(data));
                if (result != null) return result;
            }
            catch (ArgumentException) { }
            catch (InvalidOperationException) { }
            catch (FormatException) { }
            catch (OverflowException) { }
            throw InvalidMetadata();
        }

        private static object Value(Dictionary<string, object> item, string name)
        {
            object value;
            return item.TryGetValue(name, out value) ? value : null;
        }

        private static long PositiveInteger(Dictionary<string, object> item, string name)
        {
            object value = Value(item, name);
            if (value is int && (int)value > 0) return (int)value;
            if (value is long && (long)value > 0) return (long)value;
            throw InvalidMetadata();
        }

        private static bool Unpublished(Dictionary<string, object> release)
        {
            return true.Equals(Value(release, "draft")) || true.Equals(Value(release, "prerelease"));
        }

        private static bool ValidDigest(string digest)
        {
            return digest != null && Regex.IsMatch(digest, @"\Asha256:[0-9a-fA-F]{64}\z");
        }

        private static ReleaseInfo ParseRelease(object data)
        {
            var release = data as Dictionary<string, object>;
            if (release == null || Unpublished(release)) throw InvalidMetadata();
            string tag = Value(release, "tag_name") as string;
            Version version;
            if (tag == null || !Regex.IsMatch(tag, @"\Av?[0-9]+\.[0-9]+\.[0-9]+\z") ||
                !Version.TryParse(tag.TrimStart('v'), out version))
                throw new FeedError("The latest release needs a version tag such as v2.12.0.");
            var assets = Value(release, "assets") as object[];
            if (assets == null) throw InvalidMetadata();
            ReleaseInfo result = null;
            foreach (object item in assets)
            {
                var asset = item as Dictionary<string, object>;
                if (asset == null) throw InvalidMetadata();
                if ((Value(asset, "name") as string) != AssetName) continue;
                if (result != null || (asset.ContainsKey("state") && (Value(asset, "state") as string) != "uploaded"))
                    throw InvalidMetadata();
                string digest = Value(asset, "digest") as string;
                if (!ValidDigest(digest))
                    throw new FeedError("The Windows release needs a SHA-256 checksum.");
                result = new ReleaseInfo {
                    Version = version, Size = PositiveInteger(asset, "size"),
                    AssetId = PositiveInteger(asset, "id"), Digest = digest.ToLowerInvariant()
                };
            }
            if (result == null) throw new FeedError("The latest release is missing " + AssetName + ".");
            return result;
        }

        private static void WriteVerified(Stream input, ReleaseInfo release, string destination,
                                          CancellationToken token, Action<int> percent)
        {
            token.ThrowIfCancellationRequested();
            bool created = false;
            bool complete = false;
            try
            {
                using (var hash = SHA256.Create())
                using (var file = new FileStream(destination, FileMode.CreateNew, FileAccess.Write,
                                                FileShare.None, 65536, FileOptions.SequentialScan))
                {
                    created = true;
                    byte[] buffer = new byte[128 * 1024];
                    long total = 0;
                    int shown = 0;
                    if (percent != null) percent(0);
                    while (true)
                    {
                        token.ThrowIfCancellationRequested();
                        int count = input.Read(buffer, 0, buffer.Length);
                        if (count == 0) break;
                        if (count > release.Size - total) throw new FeedError("The update is larger than expected.");
                        file.Write(buffer, 0, count);
                        hash.TransformBlock(buffer, 0, count, buffer, 0);
                        total += count;
                        int current = Math.Min(99, (int)(total * 100.0 / release.Size));
                        if (current != shown && percent != null) percent(current);
                        shown = current;
                    }
                    token.ThrowIfCancellationRequested();
                    if (total != release.Size) throw new FeedError("The update download is incomplete.");
                    hash.TransformFinalBlock(buffer, 0, 0);
                    string digest = "sha256:" + BitConverter.ToString(hash.Hash).Replace("-", "");
                    if (!String.Equals(digest, release.Digest, StringComparison.OrdinalIgnoreCase))
                        throw new FeedError("The update failed its SHA-256 check.");
                    file.Flush(true);
                }
                token.ThrowIfCancellationRequested();
                if (percent != null) percent(100);
                complete = true;
            }
            catch (UnauthorizedAccessException)
            {
                throw new FeedError("The launcher needs write access to the update folder.");
            }
            finally
            {
                if (created && !complete)
                {
                    try { File.Delete(destination); }
                    catch (IOException) { throw new FeedError("Could not remove the incomplete download."); }
                    catch (UnauthorizedAccessException) { throw new FeedError("Could not remove the incomplete download."); }
                }
            }
        }
    }
}