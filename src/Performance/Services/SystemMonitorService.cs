using System.IO;
using System.Runtime.InteropServices;

namespace Performance.Services;

public sealed class SystemMonitorService
{
    private ulong _lastIdle;
    private ulong _lastKernel;
    private ulong _lastUser;
    private bool _hasCpuSample;

    public SystemSnapshot Read()
    {
        var cpu = ReadCpu();
        var memory = ReadMemory();
        var drive = ReadDrive();
        return new SystemSnapshot(cpu, memory.UsedGb, memory.TotalGb, drive.UsedGb, drive.TotalGb);
    }

    private double ReadCpu()
    {
        if (!GetSystemTimes(out var idle, out var kernel, out var user))
            return 0;

        var idleNow = ToUInt64(idle);
        var kernelNow = ToUInt64(kernel);
        var userNow = ToUInt64(user);
        if (!_hasCpuSample)
        {
            _lastIdle = idleNow;
            _lastKernel = kernelNow;
            _lastUser = userNow;
            _hasCpuSample = true;
            return 0;
        }

        var idleDelta = idleNow - _lastIdle;
        var kernelDelta = kernelNow - _lastKernel;
        var userDelta = userNow - _lastUser;
        _lastIdle = idleNow;
        _lastKernel = kernelNow;
        _lastUser = userNow;

        var total = kernelDelta + userDelta;
        if (total == 0) return 0;
        return Math.Clamp((total - idleDelta) * 100d / total, 0, 100);
    }

    private static (double UsedGb, double TotalGb) ReadMemory()
    {
        var status = new MemoryStatusEx { Length = (uint)Marshal.SizeOf<MemoryStatusEx>() };
        if (!GlobalMemoryStatusEx(ref status)) return (0, 0);
        const double gb = 1024d * 1024 * 1024;
        var total = status.TotalPhysical / gb;
        var used = (status.TotalPhysical - status.AvailablePhysical) / gb;
        return (used, total);
    }

    private static (double UsedGb, double TotalGb) ReadDrive()
    {
        try
        {
            var drive = new DriveInfo("C");
            if (!drive.IsReady) return (0, 0);
            const double gb = 1024d * 1024 * 1024;
            return ((drive.TotalSize - drive.AvailableFreeSpace) / gb, drive.TotalSize / gb);
        }
        catch
        {
            return (0, 0);
        }
    }

    private static ulong ToUInt64(FileTime time) => ((ulong)time.High << 32) | time.Low;

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetSystemTimes(out FileTime idle, out FileTime kernel, out FileTime user);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GlobalMemoryStatusEx(ref MemoryStatusEx buffer);

    [StructLayout(LayoutKind.Sequential)]
    private struct FileTime
    {
        public uint Low;
        public uint High;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
    private struct MemoryStatusEx
    {
        public uint Length;
        public uint MemoryLoad;
        public ulong TotalPhysical;
        public ulong AvailablePhysical;
        public ulong TotalPageFile;
        public ulong AvailablePageFile;
        public ulong TotalVirtual;
        public ulong AvailableVirtual;
        public ulong AvailableExtendedVirtual;
    }
}

public sealed record SystemSnapshot(double CpuPercent, double RamUsedGb, double RamTotalGb, double DiskUsedGb, double DiskTotalGb)
{
    public double RamPercent => RamTotalGb <= 0 ? 0 : RamUsedGb / RamTotalGb * 100;
    public double DiskPercent => DiskTotalGb <= 0 ? 0 : DiskUsedGb / DiskTotalGb * 100;
}
