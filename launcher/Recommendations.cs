using System;
using System.Text.RegularExpressions;

namespace PureChaos
{
    internal sealed class Recommendations
    {
        public int Quality;
        public int Upscaler;
        public int Mode;
        public bool RayTracing;
        public string Reason;

        // Estimates for a 1080p starting point. The top tier has extra headroom
        // at higher resolutions. These are settings choices, not FPS predictions.
        private enum Tier { Entry, Midrange, High, Ultra, Flagship }
        private const int Standard = 0, Fsr = 1, Dlss = 2;

        private static Tier GeForce(string family, int model, string suffix, bool mobile)
        {
            int series = model / 100;
            int variant = model % 100;
            bool upgrade = suffix == "TI" || suffix == "SUPER";
            if (family == "GTX")
            {
                if (model == 1080 && upgrade && !mobile) return Tier.High;
                if ((series == 10 && variant >= 60) || (series == 16 && variant >= 60) ||
                    (series == 9 && variant >= 70) || (model == 1650 && upgrade))
                    return Tier.Midrange;
                return Tier.Entry;
            }
            if (series == 20)
                return variant >= 70 || (variant == 60 && upgrade) ? Tier.High : Tier.Midrange;
            if (variant <= 50) return mobile && series == 30 ? Tier.Entry : Tier.Midrange;
            if (variant == 60) return mobile && !upgrade ? Tier.Midrange : Tier.High;
            if (mobile) return variant >= 80 ? Tier.Ultra : Tier.High;
            if (variant >= 90 || (variant == 80 && series >= 40)) return Tier.Flagship;
            if (variant == 80 || (variant == 70 && series >= 40)) return Tier.Ultra;
            return Tier.High;
        }

        private static Tier Radeon(int model, string suffix, bool mobile)
        {
            if (model < 1000) return model >= 470 ? Tier.Midrange : Tier.Entry;
            int series = model / 1000;
            int variant = model % 1000;
            if (series == 5)
            {
                if (variant >= 700 && suffix == "XT" && !mobile) return Tier.High;
                return variant >= 500 ? Tier.Midrange : Tier.Entry;
            }
            if (series == 9)
            {
                if (variant >= 70) return suffix == "XT" ? Tier.Flagship : Tier.Ultra;
                return variant >= 60 ? Tier.High : Tier.Midrange;
            }
            if (variant < 600) return Tier.Entry;
            if (mobile) return variant >= 700 ? Tier.High : Tier.Midrange;
            if (variant >= 900 && series >= 7) return Tier.Flagship;
            if (variant >= 800) return Tier.Ultra;
            return Tier.High;
        }

        private static Tier Graphics(string gpu, out int scaler, out bool recognized)
        {
            recognized = true;
            scaler = Fsr;
            bool mobile = Regex.IsMatch(gpu, @"\b(LAPTOP|MOBILE|NOTEBOOK|MAX[- ]?Q|MAX[- ]?P)\b|\dM\b");
            Match card = Regex.Match(gpu, @"\b(RTX|GTX)\s*-?\s*(\d{3,4})\s*(TI|SUPER)?");
            if (card.Success)
            {
                string family = card.Groups[1].Value;
                int model = Int32.Parse(card.Groups[2].Value);
                if (family == "RTX")
                {
                    // Workstation RTX names such as RTX 4000 are a separate family.
                    if (model < 2000 || model % 100 < 50)
                    {
                        recognized = false;
                        return Tier.Entry;
                    }
                    scaler = Dlss;
                }
                return GeForce(family, model, card.Groups[3].Value, mobile);
            }
            card = Regex.Match(gpu, @"\bRX\s*-?\s*(\d{3,4})\s*(XTX|XT|M|S)?");
            if (card.Success)
            {
                string suffix = card.Groups[2].Value;
                return Radeon(Int32.Parse(card.Groups[1].Value), suffix,
                              mobile || suffix == "M" || suffix == "S");
            }
            if (Regex.IsMatch(gpu, @"\bVEGA\s*(56|64)\b")) return Tier.Midrange;
            card = Regex.Match(gpu, @"\bARC\s*([AB])(\d{3})");
            if (card.Success)
            {
                int model = Int32.Parse(card.Groups[2].Value);
                if (card.Groups[1].Value == "B" && model >= 570) return Tier.High;
                if (model >= 750) return Tier.High;
                return model >= 530 ? Tier.Midrange : Tier.Entry;
            }
            if (Regex.IsMatch(gpu, @"\b(MX\s*\d+|GTS|GT\s*\d+|RADEON HD|R[579]\s*\d+)\b"))
                return Tier.Entry;
            recognized = false;
            return Tier.Entry;
        }

        private static bool BuiltIn(string gpu)
        {
            return Regex.IsMatch(gpu, @"\b(HD GRAPHICS|UHD|IRIS|INTEL\s+GRAPHICS|" +
                @"RADEON\s+(?:GRAPHICS|(?:RX\s+)?[678]\d0M|VEGA\s*\d{1,2}\b)|" +
                @"ARC\s+(?:GRAPHICS|\d{3}V)|RADEON\s+R[257]\s+GRAPHICS)\b") &&
                !Regex.IsMatch(gpu, @"\bVEGA\s*(56|64)\b");
        }

        private static int CpuLimit(string cpu, int threads)
        {
            if (threads > 0 && threads < 4) return 0;
            int limit = threads >= 8 ? 3 : threads >= 6 || threads == 0 ? 2 : 1;
            if (Regex.IsMatch(cpu, @"\b(ATOM|CELERON|PENTIUM|CORE\s*2|SEMPRON|PHENOM|TURION)\b"))
                return 0;
            if (Regex.IsMatch(cpu, @"\b(FX[- ]?\d|ATHLON|A[468]\s*-\s*\d|A10\s*-\s*\d|XEON\s+E[35])"))
                return Math.Min(limit, 1);
            Match core = Regex.Match(cpu, @"\bI[3579](?:[- ]|\s+CPU\s+)(\d{3,5})");
            if (core.Success && Int32.Parse(core.Groups[1].Value) < 8000)
                return Math.Min(limit, 1);
            Match ryzen = Regex.Match(cpu, @"\bRYZEN\s+(?:[3579]\s+)?(?:PRO\s+)?(\d{4})([A-Z]*)");
            if (ryzen.Success)
            {
                int model = Int32.Parse(ryzen.Groups[1].Value);
                string suffix = ryzen.Groups[2].Value;
                if (model < 3000 || (model < 4000 && (suffix == "U" || suffix == "G")))
                    return Math.Min(limit, 1);
            }
            return limit;
        }

        public static Recommendations For(Hardware pc)
        {
            string gpu = Regex.Replace((pc.Gpu ?? "").ToUpperInvariant(), @"\((?:R|TM)\)|[®™]", "");
            string cpu = (pc.Cpu ?? "").ToUpperInvariant();
            var result = new Recommendations { Upscaler = Standard, RayTracing = false };
            if (pc.Integrated || BuiltIn(gpu))
            {
                result.Reason = "Integrated graphics share system memory, so Performance reduces the rendering load.";
                return result;
            }

            int scaler;
            bool recognized;
            Tier tier = Graphics(gpu, out scaler, out recognized);
            if (!recognized && pc.VramMB >= 6000) tier = Tier.Midrange;
            result.Quality = Math.Min(3, (int)tier);
            result.Reason = recognized
                ? "This preset matches your graphics card and screen resolution."
                : "The graphics model is unfamiliar, so this preset uses a conservative starting point.";

            // A wide display can cost as much as a taller one. Count all pixels.
            long pixels = pc.Width > 0 && pc.Height > 0 ? (long)pc.Width * pc.Height : 0;
            bool wide = pixels > 4000000;
            bool fourK = pixels > 6500000;
            bool fastDisplay = pc.RefreshHz >= 144;
            if (fourK && tier < Tier.Flagship)
                result.Quality = Math.Min(result.Quality, tier >= Tier.Ultra ? 2 : 1);
            else if (wide && tier <= Tier.High)
                result.Quality = Math.Min(result.Quality, 1);
            if (result.Quality < Math.Min(3, (int)tier))
                result.Reason = "Your display has more pixels to draw, so this preset reduces the rendering load.";

            int cpuLimit = CpuLimit(cpu, pc.LogicalCores);
            if (result.Quality > cpuLimit)
            {
                result.Quality = cpuLimit;
                result.Reason = "This preset reduces crowd and destruction detail to ease the load on your processor.";
            }
            int ramLimit = pc.RamMB < 7000 ? 0 : pc.RamMB < 12000 ? 1 : pc.RamMB < 15000 ? 2 : 3;
            if (pc.RamMB <= 0) ramLimit = 1;
            if (result.Quality > ramLimit)
            {
                result.Quality = ramLimit;
                result.Reason = pc.RamMB > 0
                    ? "This preset limits scene detail to fit your system memory."
                    : "System memory is unknown, so this preset keeps scene detail moderate.";
            }
            int vramLimit = pc.VramMB < 3500 ? 0 : pc.VramMB < 5500 ? 1 : pc.VramMB < 7500 ? 2 : 3;
            if (wide && pc.VramMB < 5500) vramLimit = 0;
            if (pc.VramMB <= 0) vramLimit = 1;
            if (fourK && pc.VramMB < 11000) vramLimit = Math.Min(vramLimit, 2);
            if (result.Quality > vramLimit)
            {
                result.Quality = vramLimit;
                result.Reason = pc.VramMB > 0
                    ? "This preset limits scene detail to fit your graphics memory."
                    : "Graphics memory is unknown, so this preset keeps scene detail moderate.";
            }

            // Standard already uses a lighter spatial upscaler on the two lower
            // presets. Keep temporal upscaling off weak or unidentified cards.
            if (scaler != Dlss && (!recognized || tier == Tier.Entry || pc.VramMB < 5500))
                return result;
            result.Upscaler = scaler;
            result.Mode = 1;
            if (pixels > 2600000 && tier < Tier.Ultra && (wide || tier < Tier.High || fastDisplay))
                result.Mode = 2;
            if (fourK && tier < Tier.Flagship)
                result.Mode = tier < Tier.Ultra ? 3 : 2;
            return result;
        }
    }
}