using System;
using System.Globalization;
using System.Windows.Forms;

namespace PureChaos
{
    // Godot stores physical key codes in [controls] and SDL-style button
    // numbers in [controller]. Windows virtual-key values differ for both.
    internal sealed class Bindings
    {
        private const int Special = 1 << 22;
        private const int None = -1;
        private const int Start = 6;
        private const int LeftTrigger = 104;
        private const int RightTrigger = 105;

        private sealed class Action
        {
            internal readonly string Id;
            internal readonly string Label;
            internal readonly int Key;
            internal readonly int Button;

            internal Action(string id, string label, int key, int button = None)
            {
                Id = id;
                Label = label;
                Key = key;
                Button = button;
            }
        }

        private static readonly Action[] Actions =
        {
            new Action("forward", "Move forward", 'W'),
            new Action("back", "Move back", 'S'),
            new Action("left", "Strafe left", 'A'),
            new Action("right", "Strafe right", 'D'),
            new Action("flight", "Toggle flight", 'F', 3),
            new Action("ascend", "Jump / ascend", ' ', 0),
            new Action("descend", "Descend", Special + 22, 1),
            new Action("boost", "Run / boost", Special + 21, 7),
            new Action("cast", "Chaos bolts", -1, RightTrigger),
            new Action("shield", "Shield", -2, 10),
            new Action("lift", "Telekinesis", 'Q', LeftTrigger),
            new Action("push", "Repel / levitate", 'E', 2),
            new Action("wheel", "School wheel", Special + 2, 9),
            new Action("previous", "Previous spell", '[', 13),
            new Action("next", "Next spell", ']', 14),
            new Action("heavy", "Heavy / charged blast", 'R', 11),
            new Action("blink", "Blink / phase", 'X', 12),
            new Action("camera", "Cinema camera", 'C', 8),
            new Action("clock", "Advance time", 'T'),
            new Action("hud", "Toggle HUD", 'H', 4),
            new Action("walk", "Toggle walk", 'V', 7),
            new Action("freelook", "Hold free look", Special + 24, 8),
            new Action("special", "Cast equipped spell", 'G', 14),
            new Action("quick_1", "Quick cast / Mind", '1'),
            new Action("quick_2", "Quick cast / Matter", '2'),
            new Action("quick_3", "Quick cast / Gravity", '3'),
            new Action("quick_4", "Quick cast / Tempest", '4'),
            new Action("quick_5", "Quick cast / Reality", '5'),
            new Action("quick_6", "Quick cast / Awakening", '6'),
            new Action("pause", "Pause", Special + 1, Start)
        };

        public static readonly int[] PadOptions =
        {
            None, 0, 1, 2, 3, 4, Start, 7, 8, 9, 10, LeftTrigger, RightTrigger,
            11, 12, 13, 14, 15, 16, 17, 18, 19, 20
        };

        private readonly Preferences settings;
        private readonly int[] keys = new int[Actions.Length];
        private readonly int[] buttons = new int[Actions.Length];

        public Bindings(Preferences settings)
        {
            this.settings = settings;
            for (int row = 0; row < Count; row++)
            {
                Action action = Actions[row];
                int fallback = action.Id == "heavy" ? Read("controls", "order", action.Key) : action.Key;
                keys[row] = Read("controls", action.Id, fallback);
                buttons[row] = Read("controller", "button_" + action.Id, action.Button);
            }
            // Older saves can already use G or V for a different action.
            ResolveLegacyKey("special", "GZBNHJKLPUIO", 34, 35);
            ResolveLegacyKey("walk", "GZBNKJLMUOPI", 35);
        }

        private int Read(string section, string name, int fallback)
        {
            int value;
            return Int32.TryParse(settings.Get(section, name, ""), NumberStyles.Integer,
                                  CultureInfo.InvariantCulture, out value) ? value : fallback;
        }

        private void ResolveLegacyKey(string id, string choices, params int[] functionKeys)
        {
            int row = Array.FindIndex(Actions, action => action.Id == id);
            if (Array.IndexOf(keys, keys[row]) == Array.LastIndexOf(keys, keys[row])) return;
            foreach (char c in choices)
            {
                if (Array.IndexOf(keys, (int)c) >= 0) continue;
                keys[row] = c;
                return;
            }
            foreach (int code in functionKeys)
            {
                if (Array.IndexOf(keys, Special + code) >= 0) continue;
                keys[row] = Special + code;
                return;
            }
        }

        public int Count { get { return Actions.Length; } }
        public string Name(int row) { return Actions[row].Label; }
        public bool HasPad(int row) { return row >= 4 && row < Count; }

        public string KeyName(int row)
        {
            int key = keys[row];
            if (key >= 33 && key <= 126) return ((char)key).ToString();
            if (key >= Special + 28 && key <= Special + 62) return "F" + (key - Special - 27);
            if (key >= Special + 134 && key <= Special + 143) return "Kp " + (key - Special - 134);
            switch (key)
            {
                case -1: return "LMB";
                case -2: return "RMB";
                case -3: return "MMB";
                case -8: return "M4";
                case -9: return "M5";
                case 32: return "Space";
                case Special + 1: return "Escape";
                case Special + 2: return "Tab";
                case Special + 3: return "Backtab";
                case Special + 4: return "Bksp";
                case Special + 5: return "Enter";
                case Special + 6: return "Num ↵";
                case Special + 7: return "Ins";
                case Special + 8: return "Del";
                case Special + 9: return "Pause";
                case Special + 10: return "Print";
                case Special + 11: return "SysReq";
                case Special + 12: return "Clear";
                case Special + 13: return "Home";
                case Special + 14: return "End";
                case Special + 15: return "Left";
                case Special + 16: return "Up";
                case Special + 17: return "Right";
                case Special + 18: return "Down";
                case Special + 19: return "PgUp";
                case Special + 20: return "PgDn";
                case Special + 21: return "Shift";
                case Special + 22: return "Ctrl";
                case Special + 23: return "Windows";
                case Special + 24: return "Alt";
                case Special + 25: return "Caps";
                case Special + 26: return "Num";
                case Special + 27: return "ScrLk";
                case Special + 66: return "Menu";
                case Special + 69: return "Help";
                case Special + 72: return "Back";
                case Special + 73: return "Forward";
                case Special + 74: return "Stop";
                case Special + 75: return "Refresh";
                case Special + 76: return "VolumeDown";
                case Special + 77: return "VolumeMute";
                case Special + 78: return "VolumeUp";
                case Special + 84: return "MediaPlay";
                case Special + 85: return "MediaStop";
                case Special + 86: return "MediaPrevious";
                case Special + 87: return "MediaNext";
                case Special + 89: return "HomePage";
                case Special + 90: return "Favorites";
                case Special + 91: return "Search";
                case Special + 92: return "StandBy";
                case Special + 94: return "LaunchMail";
                case Special + 95: return "LaunchMedia";
                case Special + 96: return "Launch0";
                case Special + 97: return "Launch1";
                case Special + 129: return "Kp Multiply";
                case Special + 130: return "Kp Divide";
                case Special + 131: return "Kp Subtract";
                case Special + 132: return "Kp Period";
                case Special + 133: return "Kp Add";
                default: return "Key " + key;
            }
        }

        public static int FromKey(Keys value)
        {
            return FromKey(value, false);
        }

        public static int FromKey(Keys value, bool extended)
        {
            Keys key = value & Keys.KeyCode;
            if ((key >= Keys.A && key <= Keys.Z) || (key >= Keys.D0 && key <= Keys.D9))
                return (int)key;
            if (key >= Keys.F1 && key <= Keys.F24) return Special + 28 + (key - Keys.F1);
            if (key >= Keys.NumPad0 && key <= Keys.NumPad9) return Special + 134 + (key - Keys.NumPad0);
            switch (key)
            {
                case Keys.Space: return ' ';
                case Keys.OemOpenBrackets: return '[';
                case Keys.OemCloseBrackets: return ']';
                case Keys.OemQuotes: return 39;
                case Keys.Oemtilde: return 96;
                case Keys.OemPipe:
                case Keys.OemBackslash: return 92;
                case Keys.OemSemicolon: return ';';
                case Keys.OemMinus: return '-';
                case Keys.Oemplus: return '=';
                case Keys.OemQuestion: return '/';
                case Keys.Oemcomma: return ',';
                case Keys.OemPeriod: return '.';
                case Keys.Escape: return Special + 1;
                case Keys.Tab: return Special + 2;
                case Keys.Back: return Special + 4;
                case Keys.Enter: return Special + (extended ? 6 : 5);
                case Keys.Insert: return Special + 7;
                case Keys.Delete: return Special + 8;
                case Keys.Pause: return Special + 9;
                case Keys.PrintScreen: return Special + 10;
                case Keys.Clear: return Special + 12;
                case Keys.Home: return Special + 13;
                case Keys.End: return Special + 14;
                case Keys.Left: return Special + 15;
                case Keys.Up: return Special + 16;
                case Keys.Right: return Special + 17;
                case Keys.Down: return Special + 18;
                case Keys.PageUp: return Special + 19;
                case Keys.PageDown: return Special + 20;
                case Keys.ShiftKey:
                case Keys.LShiftKey:
                case Keys.RShiftKey: return Special + 21;
                case Keys.ControlKey:
                case Keys.LControlKey:
                case Keys.RControlKey: return Special + 22;
                case Keys.LWin:
                case Keys.RWin: return Special + 23;
                case Keys.Menu:
                case Keys.LMenu:
                case Keys.RMenu: return Special + 24;
                case Keys.CapsLock: return Special + 25;
                case Keys.NumLock: return Special + 26;
                case Keys.Scroll: return Special + 27;
                case Keys.Apps: return Special + 66;
                case Keys.Help: return Special + 69;
                case Keys.BrowserBack: return Special + 72;
                case Keys.BrowserForward: return Special + 73;
                case Keys.BrowserStop: return Special + 74;
                case Keys.BrowserRefresh: return Special + 75;
                case Keys.VolumeDown: return Special + 76;
                case Keys.VolumeMute: return Special + 77;
                case Keys.VolumeUp: return Special + 78;
                case Keys.MediaPlayPause: return Special + 84;
                case Keys.MediaStop: return Special + 85;
                case Keys.MediaPreviousTrack: return Special + 86;
                case Keys.MediaNextTrack: return Special + 87;
                case Keys.BrowserHome: return Special + 89;
                case Keys.BrowserFavorites: return Special + 90;
                case Keys.BrowserSearch: return Special + 91;
                case Keys.Sleep: return Special + 92;
                case Keys.LaunchMail: return Special + 94;
                case Keys.SelectMedia: return Special + 95;
                case Keys.LaunchApplication1: return Special + 96;
                case Keys.LaunchApplication2: return Special + 97;
                case Keys.Multiply: return Special + 129;
                case Keys.Divide: return Special + 130;
                case Keys.Subtract: return Special + 131;
                case Keys.Decimal: return Special + 132;
                case Keys.Add: return Special + 133;
                default: return 0;
            }
        }

        public static string PadLabel(int code, bool sony)
        {
            switch (code)
            {
                case None: return "None";
                case 0: return sony ? "✕" : "A";
                case 1: return sony ? "○" : "B";
                case 2: return sony ? "□" : "X";
                case 3: return sony ? "△" : "Y";
                case 4: return sony ? "Create" : "View";
                case Start: return sony ? "Options" : "Menu";
                case 7: return sony ? "L3" : "LS";
                case 8: return sony ? "R3" : "RS";
                case 9: return sony ? "L1" : "LB";
                case 10: return sony ? "R1" : "RB";
                case 11: return "D-pad up";
                case 12: return "D-pad down";
                case 13: return "D-pad left";
                case 14: return "D-pad right";
                case 15: return sony ? "Mute" : "Share";
                case 16: case 17: case 18: case 19: return "Paddle " + (code - 15);
                case 20: return sony ? "Touchpad" : "Button 20";
                case LeftTrigger: return sony ? "L2" : "LT";
                case RightTrigger: return sony ? "R2" : "RT";
                default: return "Button " + code;
            }
        }

        public string PadName(int row)
        {
            if (!HasPad(row))
                return settings.Get("controller", "swap", "false") == "true" ? "Right stick" : "Left stick";
            return PadLabel(buttons[row], Read("controller", "icons", 0) == 1);
        }

        private void SaveKeys()
        {
            // Persist both legacy fallbacks even when the original owner of G or V moves.
            for (int i = 0; i < Count; i++)
                settings.Set("controls", Actions[i].Id, keys[i].ToString(CultureInfo.InvariantCulture));
        }

        private void SaveButton(int row, int button)
        {
            buttons[row] = button;
            settings.Set("controller", "button_" + Actions[row].Id, button.ToString(CultureInfo.InvariantCulture));
        }

        public bool AssignKey(int row, int value)
        {
            if (row < 0 || row >= Count || value == 0 ||
                (value < 0 && value != -1 && value != -2 && value != -3 && value != -8 && value != -9) ||
                (value == Special + 1 && Actions[row].Id != "pause")) return false;
            int conflict = Array.IndexOf(keys, value);
            if (conflict == row) return true;
            if (conflict >= 0) keys[conflict] = keys[row];
            keys[row] = value;
            SaveKeys();
            return true;
        }

        private static bool Browses(int row)
        {
            return Actions[row].Id == "previous" || Actions[row].Id == "next";
        }

        private static bool Paired(int a, int b)
        {
            string x = Actions[a].Id, y = Actions[b].Id;
            return (x == "boost" && y == "walk") || (x == "walk" && y == "boost") ||
                   (x == "camera" && y == "freelook") || (x == "freelook" && y == "camera");
        }

        public bool AssignPad(int row, int value)
        {
            if (!HasPad(row) || Array.IndexOf(PadOptions, value) < 0 ||
                (value == Start && Actions[row].Id != "pause")) return false;
            int old = buttons[row];
            if (old == value) return true;
            SaveButton(row, value);
            if (Browses(row)) return true;

            // A hold carries its tap with it. A tap can be moved separately.
            if (Actions[row].Id == "boost" || Actions[row].Id == "camera")
                for (int i = 4; i < Count; i++)
                    if (Paired(row, i) && buttons[i] == old) SaveButton(i, value);

            if (value == None) return true;
            int free = old == Start ? None : old;
            for (int i = 4; i < Count; i++)
                if (i != row && buttons[i] == old && !Browses(i)) free = None;
            for (int i = 4; i < Count; i++)
                if (i != row && buttons[i] == value && !Browses(i) && !Paired(row, i))
                    SaveButton(i, free);
            return true;
        }

        public void Reset()
        {
            for (int row = 0; row < Count; row++)
            {
                keys[row] = Actions[row].Key;
                if (HasPad(row)) SaveButton(row, Actions[row].Button);
            }
            SaveKeys();
        }
    }
}
