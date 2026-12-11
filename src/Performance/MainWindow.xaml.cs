using System.Collections.ObjectModel;
using System.Diagnostics;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;
using Performance.Models;
using Performance.Services;

namespace Performance;

public partial class MainWindow : Window
{
    private readonly SystemMonitorService _monitor = new();
    private readonly DispatcherTimer _timer = new() { Interval = TimeSpan.FromSeconds(2) };
    private readonly ObservableCollection<ProcessItem> _visibleProcesses = new();
    private readonly Dictionary<int, (TimeSpan Cpu, DateTime SampledAt)> _cpuSamples = new();
    private List<ProcessItem> _allProcesses = new();
    private bool _refreshing;

    public MainWindow()
    {
        InitializeComponent();
        ProcessGrid.ItemsSource = _visibleProcesses;
        Loaded += async (_, _) =>
        {
            await RefreshAllAsync();
            _timer.Tick += async (_, _) => await RefreshAllAsync();
            _timer.Start();
        };
        Closed += (_, _) => _timer.Stop();
    }

    private async Task RefreshAllAsync()
    {
        if (_refreshing) return;
        _refreshing = true;
        try
        {
            var snapshotTask = Task.Run(_monitor.Read);
            var processesTask = Task.Run(ReadProcesses);
            var snapshot = await snapshotTask;
            _allProcesses = await processesTask;
            CpuValue.Text = $"{snapshot.CpuPercent:F1} %";
            CpuBar.Value = snapshot.CpuPercent;
            RamValue.Text = $"{snapshot.RamPercent:F1} %";
            RamDetail.Text = $"{snapshot.RamUsedGb:F1} / {snapshot.RamTotalGb:F1} Go";
            RamBar.Value = snapshot.RamPercent;
            DiskValue.Text = $"{snapshot.DiskPercent:F1} %";
            DiskDetail.Text = $"{snapshot.DiskUsedGb:F1} / {snapshot.DiskTotalGb:F1} Go";
            DiskBar.Value = snapshot.DiskPercent;
            ProcessSummary.Text = $"{_allProcesses.Count} processus détectés";
            ApplyProcessFilter();
            StatusText.Text = $"Dernière actualisation : {DateTime.Now:HH:mm:ss}  •  Mesures locales Windows";
        }
        catch (Exception ex)
        {
            StatusText.Text = $"Erreur de lecture : {ex.Message}";
        }
        finally
        {
            _refreshing = false;
        }
    }

    private List<ProcessItem> ReadProcesses()
    {
        var now = DateTime.UtcNow;
        var result = new List<ProcessItem>();
        foreach (var process in Process.GetProcesses())
        {
            try
            {
                var cpuTime = process.TotalProcessorTime;
                var started = process.StartTime;
                var cpuPercent = 0d;
                if (_cpuSamples.TryGetValue(process.Id, out var previous))
                {
                    var elapsed = (now - previous.SampledAt).TotalSeconds;
                    if (elapsed > 0)
                        cpuPercent = Math.Clamp((cpuTime - previous.Cpu).TotalSeconds / elapsed / Environment.ProcessorCount * 100, 0, 100);
                }
                _cpuSamples[process.Id] = (cpuTime, now);
                result.Add(new ProcessItem
                {
                    Name = process.ProcessName,
                    Id = process.Id,
                    CpuPercent = cpuPercent,
                    MemoryMb = process.WorkingSet64 / 1024d / 1024d
                });
            }
            catch
            {
                // Some protected or short-lived processes disappear while being sampled.
            }
            finally
            {
                process.Dispose();
            }
        }
        return result.OrderByDescending(p => p.MemoryMb).ToList();
    }

    private void ApplyProcessFilter()
    {
        var query = SearchBox.Text.Trim();
        var filtered = string.IsNullOrWhiteSpace(query)
            ? _allProcesses
            : _allProcesses.Where(p => p.Name.Contains(query, StringComparison.OrdinalIgnoreCase) || p.Id.ToString().Contains(query, StringComparison.OrdinalIgnoreCase)).ToList();
        _visibleProcesses.Clear();
        foreach (var process in filtered) _visibleProcesses.Add(process);
    }

    private void SearchBox_TextChanged(object sender, TextChangedEventArgs e) => ApplyProcessFilter();

    private async void RefreshButton_Click(object sender, RoutedEventArgs e) => await RefreshAllAsync();

    private async void ProcessesButton_Click(object sender, RoutedEventArgs e)
    {
        SearchBox.Focus();
        await RefreshAllAsync();
    }

    private void EndProcessButton_Click(object sender, RoutedEventArgs e)
    {
        if (ProcessGrid.SelectedItem is not ProcessItem selected)
        {
            MessageBox.Show(this, "Sélectionne d'abord un processus.", "Performance", MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }
        if (selected.Id is 0 or 4 || selected.Id == Environment.ProcessId)
        {
            MessageBox.Show(this, "Ce processus est protégé et ne peut pas être arrêté depuis Performance.", "Action refusée", MessageBoxButton.OK, MessageBoxImage.Warning);
            return;
        }
        var answer = MessageBox.Show(this,
            $"Voulez-vous vraiment terminer {selected.Name} (PID {selected.Id}) ? Les données non enregistrées de ce programme peuvent être perdues.",
            "Confirmer la fermeture", MessageBoxButton.YesNo, MessageBoxImage.Warning);
        if (answer != MessageBoxResult.Yes) return;
        try
        {
            using var process = Process.GetProcessById(selected.Id);
            process.Kill(entireProcessTree: true);
            StatusText.Text = $"Demande d'arrêt envoyée à {selected.Name}.";
        }
        catch (Exception ex)
        {
            MessageBox.Show(this, $"Impossible de terminer le processus : {ex.Message}", "Performance", MessageBoxButton.OK, MessageBoxImage.Error);
        }
        _ = RefreshAllAsync();
    }
}
