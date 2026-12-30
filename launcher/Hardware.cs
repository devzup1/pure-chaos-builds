using System;
using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace PureChaos
{
    internal sealed class Hardware
    {
        internal string Gpu = "Unknown GPU";
        internal string Cpu = "Unknown CPU";
        internal int LogicalCores;
        internal int RamMB;
        internal int VramMB;
        internal int Width;
        internal int Height;
        internal int RefreshHz;
        internal bool Integrated;

        internal static Hardware Detect(string displayName)
        {
            var result = new Hardware { LogicalCores = Environment.ProcessorCount };
            try
            {
                const string processor = @"HKEY_LOCAL_MACHINE\HARDWARE\DESCRIPTION\System\CentralProcessor\0";
                string name = Registry.GetValue(processor, "ProcessorNameString", null) as string;
                if (!string.IsNullOrWhiteSpace(name))
                    result.Cpu = name.Trim();
            }
            catch (UnauthorizedAccessException) { }
            catch (System.Security.SecurityException) { }
            catch (System.IO.IOException) { }

            ulong kilobytes;
            if (GetPhysicallyInstalledSystemMemory(out kilobytes))
                result.RamMB = (int)(kilobytes >> 10);
            else
            {
                var memory = new MemoryStatus { Length = Marshal.SizeOf(typeof(MemoryStatus)) };
                if (GlobalMemoryStatusEx(ref memory))
                    result.RamMB = (int)(memory.TotalPhysical >> 20);
            }

            var mode = new DisplayMode { Size = (ushort)Marshal.SizeOf(typeof(DisplayMode)) };
            if (EnumDisplaySettings(displayName, -1, ref mode) ||
                (displayName != null && EnumDisplaySettings(null, -1, ref mode)))
            {
                result.Width = mode.Width;
                result.Height = mode.Height;
                result.RefreshHz = mode.Frequency > 1 ? mode.Frequency : 0;
            }
            else
            {
                result.Width = GetSystemMetrics(0);
                result.Height = GetSystemMetrics(1);
            }

            result.ReadGraphics();
            return result;
        }

        [StructLayout(LayoutKind.Explicit, Size = 64)]
        private struct MemoryStatus
        {
            [FieldOffset(0)] public int Length;
            [FieldOffset(8)] public ulong TotalPhysical;
        }

        // DEVMODEW includes a union. Only the current desktop mode fields are needed.
        [StructLayout(LayoutKind.Explicit, Size = 220)]
        private struct DisplayMode
        {
            [FieldOffset(68)] public ushort Size;
            [FieldOffset(172)] public int Width;
            [FieldOffset(176)] public int Height;
            [FieldOffset(184)] public int Frequency;
        }

        [DllImport("kernel32.dll")]
        private static extern bool GetPhysicallyInstalledSystemMemory(out ulong kilobytes);

        [DllImport("kernel32.dll")]
        private static extern bool GlobalMemoryStatusEx(ref MemoryStatus status);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern bool EnumDisplaySettings(string displayName, int mode, ref DisplayMode settings);

        [DllImport("user32.dll")]
        private static extern int GetSystemMetrics(int index);

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct AdapterDescription
        {
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
            public string Name;
            public uint Vendor, DeviceId, SubsystemId, Revision;
            public UIntPtr DedicatedVideoMemory, DedicatedSystemMemory, SharedSystemMemory;
            public long Luid;
            public uint Flags;
        }

        [DllImport("dxgi.dll")]
        private static extern int CreateDXGIFactory1(ref Guid id, out IntPtr factory);

        [UnmanagedFunctionPointer(CallingConvention.StdCall)]
        private delegate int EnumAdapters1(IntPtr factory, uint index, out IntPtr adapter);

        [UnmanagedFunctionPointer(CallingConvention.StdCall)]
        private delegate int EnumAdapterByGpuPreference(IntPtr factory, uint index, int preference,
            ref Guid id, out IntPtr adapter);

        [UnmanagedFunctionPointer(CallingConvention.StdCall)]
        private delegate int GetDesc1(IntPtr adapter, out AdapterDescription description);

        private static T Method<T>(IntPtr instance, int slot) where T : class
        {
            IntPtr table = Marshal.ReadIntPtr(instance);
            IntPtr address = Marshal.ReadIntPtr(table, slot * IntPtr.Size);
            return (T)(object)Marshal.GetDelegateForFunctionPointer(address, typeof(T));
        }

        private void ReadGraphics()
        {
            var factoryId = new Guid("770aae78-f26f-4dba-a829-253c83d1b387"); // IDXGIFactory1
            IntPtr factory;
            if (CreateDXGIFactory1(ref factoryId, out factory) < 0)
                return;
            try
            {
                var factory6Id = new Guid("c1b6694f-ff09-44a9-b03c-779bafae86e5");
                IntPtr factory6;
                if (Marshal.QueryInterface(factory, ref factory6Id, out factory6) >= 0)
                {
                    try
                    {
                        if (SelectAdapter(factory6, true))
                            return;
                    }
                    finally { Marshal.Release(factory6); }
                }
                SelectAdapter(factory, false);
            }
            finally { Marshal.Release(factory); }
        }

        private bool SelectAdapter(IntPtr factory, bool usePreference)
        {
            var adapterId = new Guid("29038f61-3839-4626-91fd-086879011a05"); // IDXGIAdapter1
            var preferred = usePreference ? Method<EnumAdapterByGpuPreference>(factory, 29) : null;
            var enumerate = usePreference ? null : Method<EnumAdapters1>(factory, 12);
            const int highPerformance = 2;
            bool found = false;
            for (uint index = 0; ; ++index)
            {
                IntPtr adapter;
                int status = usePreference
                    ? preferred(factory, index, highPerformance, ref adapterId, out adapter)
                    : enumerate(factory, index, out adapter);
                if (status < 0)
                    break;
                try
                {
                    AdapterDescription desc;
                    // IDXGIAdapter1::GetDesc1. Exclude remote and software adapters.
                    if (Method<GetDesc1>(adapter, 10)(adapter, out desc) < 0 ||
                        (desc.Flags & 3) != 0 || string.IsNullOrWhiteSpace(desc.Name))
                        continue;
                    int dedicatedMB = (int)(desc.DedicatedVideoMemory.ToUInt64() >> 20);
                    if (found && dedicatedMB <= VramMB)
                        continue;
                    Gpu = desc.Name.Trim();
                    VramMB = dedicatedMB;
                    Integrated = UsesSharedMemory(adapter, dedicatedMB < 1024);
                    found = true;
                    if (usePreference)
                        break;
                }
                finally { Marshal.Release(adapter); }
            }
            return found;
        }

        [DllImport("d3d12.dll")]
        private static extern int D3D12CreateDevice(IntPtr adapter, int featureLevel, ref Guid id, out IntPtr device);

        [StructLayout(LayoutKind.Sequential)]
        private struct Architecture
        {
            public int NodeIndex, TileBasedRenderer, Uma, CacheCoherentUma;
        }

        [UnmanagedFunctionPointer(CallingConvention.StdCall)]
        private delegate int CheckFeatureSupport(IntPtr device, int feature, ref Architecture data, int size);

        private static bool UsesSharedMemory(IntPtr adapter, bool fallback)
        {
            var deviceId = new Guid("189819f1-1db6-4b57-be54-1821339b85f7"); // ID3D12Device
            IntPtr device;
            try
            {
                const int featureLevel11 = 0xb000;
                if (D3D12CreateDevice(adapter, featureLevel11, ref deviceId, out device) < 0)
                    return fallback;
            }
            catch (DllNotFoundException) { return fallback; }
            catch (EntryPointNotFoundException) { return fallback; }
            try
            {
                const int featureArchitecture = 1;
                var architecture = new Architecture();
                var check = Method<CheckFeatureSupport>(device, 13);
                int status = check(device, featureArchitecture, ref architecture, Marshal.SizeOf(typeof(Architecture)));
                return status >= 0 ? architecture.Uma != 0 : fallback;
            }
            finally { Marshal.Release(device); }
        }
    }
}
