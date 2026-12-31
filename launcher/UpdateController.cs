using System;
using System.Drawing;
using System.IO;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace PureChaos
{
    internal sealed partial class Launcher
    {
        private Button updates;
        private Button cancel;
        private Label updateStatus;
        private Control downloadTrack;
        private Control downloadFill;
        private CancellationTokenSource pending;
        private bool firstCheck = true;
        private bool managedByItch;
        internal string UpdateResult { get; set; }

        private void AddUpdateControls()
        {
            managedByItch = Environment.GetEnvironmentVariable("ITCHIO_APP") == "1";
            updates = AddButton("Updates", 604, 446, 97, 44, false);
            cancel = AddButton("Cancel", 604, 446, 97, 44, false);
            cancel.Visible = false;
            cancel.Click += delegate
            {
                if (pending == null) return;
                pending.Cancel();
                downloadTrack.Visible = false;
                updateStatus.Text = "Cancelling…";
            };
            downloadTrack = new Control {
                Bounds = new Rectangle(Pixels(604), Pixels(496), Pixels(320), Pixels(5)),
                BackColor = Color.FromArgb(89, 60, 64), Visible = false,
                AccessibleRole = AccessibleRole.ProgressBar, AccessibleName = "Download progress"
            };
            downloadFill = new Control { BackColor = Gold, Width = 0, Dock = DockStyle.Left };
            downloadTrack.Controls.Add(downloadFill);
            Controls.Add(downloadTrack);
            updateStatus = new Label {
                Bounds = new Rectangle(Pixels(525), Pixels(502), Pixels(478), Pixels(23)),
                BackColor = Color.Transparent, ForeColor = Gold,
                Font = new Font("Segoe UI", 14 * scale, FontStyle.Regular, GraphicsUnit.Pixel),
                TextAlign = ContentAlignment.MiddleCenter, AutoEllipsis = true,
                UseMnemonic = false
            };
            Controls.Add(updateStatus);
            updates.Click += delegate
            {
                if (pending != null) return;
                if (managedByItch)
                {
                    updateStatus.Text = "This installation updates through the itch app.";
                    return;
                }
                ShowPage(new UpdatePage(scale, Program.Root, version, ReturnHome, StartCheck));
            };
        }

        private void CheckOnStartup()
        {
            if (!firstCheck || page != null) return;
            firstCheck = false;
            if (managedByItch) return;
            if (UpdateResult == "--updated")
                ShowUpdated();
            else if (UpdateResult == "--update-failed")
                updateStatus.Text = "Update could not finish. You can play the installed version.";
            else StartCheck();
        }

        private void ShowUpdated()
        {
            updateStatus.Text = "Updated to " + version;
            OpenChangelog(true);
        }

        private void OpenChangelog(bool updated)
        {
            if (pending != null) return;
            string notes = ChangelogPage.ReadNotes(Program.Root, version);
            if (notes.Length > 0)
                ShowPage(new ChangelogPage(scale, version, notes, ReturnHome, Play, updated));
            else if (!updated)
                updateStatus.Text = "Release notes are missing from Read me.txt.";
        }

        private void Busy(bool active)
        {
            if (active) play.Enabled = false;
            foreach (Control control in Controls)
                if (control is Button && control != play && control != updates && control != cancel && control != exit)
                    control.Enabled = !active;
            updates.Visible = !active;
            cancel.Visible = active;
            downloadTrack.Visible = false;
            AcceptButton = active ? null : play;
            if (!active)
            {
                play.Enabled = true;
                ActiveControl = play;
            }
        }

        private void StartCheck()
        {
            if (pending != null || managedByItch) return;
            UpdateSettings settings;
            try { settings = UpdateSettings.Load(Program.Root); }
            catch (Exception)
            {
                updateStatus.Text = "Open Updates to repair your update settings.";
                return;
            }
            if (settings == null)
            {
                updateStatus.Text = "";
                return;
            }

            var source = new CancellationTokenSource();
            pending = source;
            Busy(true);
            updateStatus.Text = "Checking for updates…";
            var ui = TaskScheduler.FromCurrentSynchronizationContext();
            var sync = SynchronizationContext.Current;
            Action<string, int> progress = (message, percent) => sync.Post(delegate
            {
                if (!IsDisposed && pending == source && !source.IsCancellationRequested)
                {
                    downloadFill.Width = downloadTrack.ClientSize.Width * percent / 100;
                    downloadTrack.Visible = true;
                    updateStatus.Text = message;
                }
            }, null);
            Task.Factory.StartNew(delegate
            {
                var feed = new GitHubFeed(settings.Repository, settings.ReadToken);
                var release = feed.Latest(source.Token);
                if (release == null || release.Version <= Installer.GameVersion(Program.Root))
                    return null;
                var installer = new Installer(Program.Root);
                installer.Prepare(feed, release, source.Token, progress);
                return installer;
            }, source.Token, TaskCreationOptions.None, TaskScheduler.Default)
            .ContinueWith(task => CompleteCheck(task, source), ui);
        }

        private void CompleteCheck(Task<Installer> task, CancellationTokenSource source)
        {
            var error = task.Exception;
            if (IsDisposed || source != pending) return;
            bool cancelled = source.IsCancellationRequested || task.IsCanceled;
            bool installed = false;
            pending = null;
            source.Dispose();
            try
            {
                if (cancelled)
                {
                    if (task.Status == TaskStatus.RanToCompletion && task.Result != null)
                        task.Result.Recover();
                    updateStatus.Text = "Update cancelled.";
                }
                else if (error != null)
                {
                    var cause = error.GetBaseException();
                    if (cause is InvalidDataException || cause is ArgumentException)
                        updateStatus.Text = cause.Message;
                    else if (cause is IOException && cause.GetType() != typeof(IOException))
                        updateStatus.Text = cause.Message;
                    else
                        updateStatus.Text = "Update unavailable. You can play offline.";
                }
                else if (task.Result == null)
                    updateStatus.Text = "You're up to date.";
                else if (task.Result.NeedsRestart)
                {
                    task.Result.StartHelper();
                    Close();
                    return;
                }
                else
                {
                    task.Result.Commit();
                    version = Program.GameVersion();
                    Invalidate();
                    task.Result.Recover();
                    installed = true;
                }
            }
            catch (Exception)
            {
                updateStatus.Text = "Close any running game and retry from Updates.";
            }
            Busy(false);
            if (installed) ShowUpdated();
        }
    }
}
