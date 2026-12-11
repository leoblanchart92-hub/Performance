namespace Performance.Models;

public sealed class ProcessItem
{
    public string Name { get; init; } = "";
    public int Id { get; init; }
    public double CpuPercent { get; init; }
    public double MemoryMb { get; init; }
}
