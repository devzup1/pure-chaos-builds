using System;
using System.Drawing;
using System.Windows.Forms;

namespace PureChaos
{
    internal sealed class UpdatePage : LauncherPage
    {
        private readonly TextBox repository;
        private readonly TextBox token;
        private readonly Label hint;
        private readonly UpdateSettings saved;

        internal UpdatePage(float scale, string directory, string version, Action close, Action check)
            : base(scale, "Updates", close)
        {
            TextAt(this, "Installed version", 48, 107, 220, 38, 18, Gold);
            TextAt(this, version, 300, 107, 645, 38, 18, Ivory);
            TextAt(this, "GitHub repository", 48, 170, 230, 40, 18, Ivory);
            repository = Field("repository", 170, false);
            TextAt(this, "Use the owner and repository name, for example owner/pure-chaos-builds.", 300, 213, 690, 36, 15, Muted);
            TextAt(this, "Read-only token", 48, 274, 230, 40, 18, Ivory);
            token = Field("token", 274, true);
            var note = TextAt(this, "Optional for public repositories. For a private repository, use a token with read access to its contents.", 300, 317, 660, 55, 15, Muted);
            hint = TextAt(this, "Saving enables automatic updates when you open PlayPureChaos.", 48, 400, 938, 78, 17, Gold);
            try
            {
                saved = UpdateSettings.Load(directory);
                if (saved != null)
                {
                    repository.Text = saved.Repository;
                    if (!String.IsNullOrEmpty(saved.ReadToken))
                        note.Text = "A token is saved for this repository. Leave the field blank to keep it, or enter a replacement.";
                }
            }
            catch (Exception)
            {
                hint.Text = "Could not read update settings. Enter a repository to replace them.";
            }

            var save = ButtonAt(this, "Save & check", 800, 523, 208, 42, 16);
            Mark(save, true);
            save.Click += delegate
            {
                try
                {
                    string credential = token.Text.Trim();
                    if (credential.Length == 0 && saved != null &&
                        String.Equals(saved.Repository, repository.Text.Trim(), StringComparison.OrdinalIgnoreCase))
                        credential = saved.ReadToken;
                    var settings = UpdateSettings.Create(repository.Text, credential);
                    if (settings.Repository.Length == 0)
                    {
                        hint.Text = "Enter a repository, or choose Clear settings to remove your saved configuration.";
                        return;
                    }
                    // Validate the GitHub path before replacing a working configuration.
                    new GitHubFeed(settings.Repository, settings.ReadToken);
                    settings.Save(directory);
                }
                catch (ArgumentException error)
                {
                    hint.Text = error.Message;
                    return;
                }
                catch (Exception)
                {
                    hint.Text = "Could not save update settings. Check access to your Windows profile.";
                    return;
                }
                close();
                check();
            };
            var clear = ButtonAt(this, "Clear settings", 584, 523, 200, 42, 16);
            clear.Click += delegate
            {
                try { UpdateSettings.Create("", "").Save(directory); }
                catch (Exception)
                {
                    hint.Text = "Could not clear update settings.";
                    return;
                }
                close();
            };
            repository.TabIndex = 0;
            token.TabIndex = 1;
            save.TabIndex = 2;
            clear.TabIndex = 3;
            back.TabIndex = 4;
        }

        private TextBox Field(string name, int y, bool secret)
        {
            var box = new TextBox {
                Name = name, AccessibleName = secret ? "Read-only GitHub token" : "GitHub repository",
                UseSystemPasswordChar = secret, MaxLength = secret ? 512 : 140,
                BackColor = Color.FromArgb(35, 23, 37), ForeColor = Ivory,
                BorderStyle = BorderStyle.FixedSingle, AutoSize = false,
                Font = new Font("Segoe UI", 18 * scale, FontStyle.Regular, GraphicsUnit.Pixel),
                Bounds = Rect(300, y, 665, 40)
            };
            Controls.Add(box);
            return box;
        }
    }
}
