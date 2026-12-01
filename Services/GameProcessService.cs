using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Threading;

namespace FH6Mod.Services;

public sealed class GameProcessService : IDisposable
{
    public const string ProcessName = "ForzaHorizon6";

    private static readonly HashSet<string> KnownTrainers = new(StringComparer.OrdinalIgnoreCase)
    {
        "Forza-Mods-AIO", "ForzaModsAIO",
        "AutoshowUnlocker", "FH6AutoshowUnlocker",
        "flingtrainer", "WeMod", "infinitytrainer",
    };

    private readonly Timer _poll;
    private readonly LogService _log;
    private Process? _process;

    public event Action? StatusChanged;

    public bool IsAttached => _process is { HasExited: false };
    public int? Pid => IsAttached ? _process!.Id : null;
    public IntPtr BaseAddress
    {
        get
        {
            try { return IsAttached && _process!.MainModule is { } m ? m.BaseAddress : IntPtr.Zero; }
            catch { return IntPtr.Zero; }
        }
    }
    public long ModuleSize
    {
        get
        {
            try { return IsAttached && _process!.MainModule is { } m ? m.ModuleMemorySize : 0; }
            catch { return 0; }
        }
    }

    public GameProcessService(LogService log)
    {
        _log = log;
        LogEnvironment();
        _poll = new Timer(_ => Poll(), null, TimeSpan.Zero, TimeSpan.FromSeconds(2));
    }

    private int _pollCount;
    private string _lastProcSnapshot = "";

    private void LogEnvironment()
    {
        try
        {
            _log.Info($"[diag] OS: {System.Runtime.InteropServices.RuntimeInformation.OSDescription}, 64bit={Environment.Is64BitProcess}, ");
            _log.Info($"[diag] Exe dir: {AppContext.BaseDirectory}  user={Environment.UserName}  pid={Environment.ProcessId}");
            var wine = GetWineVersion();
            _log.Info(wine is null ? "[diag] Wine: not detected (native Windows)" : $"[diag] Wine/Proton detected: wine {wine}");
            foreach (var v in new[] { "WINEPREFIX", "STEAM_COMPAT_DATA_PATH", "SteamAppId", "WINEDEBUG", "PROTON_VERSION" })
            {
                var val = Environment.GetEnvironmentVariable(v);
                if (!string.IsNullOrEmpty(val)) _log.Info($"[diag] env {v}={val}");
            }
        }
        catch (Exception ex) { _log.Error($"[diag] environment logging failed: {ex.Message}"); }
    }

    private static string? GetWineVersion()
    {
        try
        {
            if (!System.Runtime.InteropServices.NativeLibrary.TryLoad("ntdll.dll", out var h)) return null;
            if (!System.Runtime.InteropServices.NativeLibrary.TryGetExport(h, "wine_get_version", out var f)) return null;
            unsafe
            {
                var ptr = ((delegate* unmanaged<IntPtr>)f)();
                return System.Runtime.InteropServices.Marshal.PtrToStringAnsi(ptr);
            }
        }
        catch { return null; }
    }

    /// <summary>
    /// While the game is not found, log what this process can actually see so we can tell
    /// "wrong Wine prefix" (game not in list at all) from "different process name".
    /// </summary>
    private void LogProcessDiagnostics()
    {
        try
        {
            var procs = Process.GetProcesses();
            var names = procs.Select(p => { try { return p.ProcessName; } catch { return "?"; } })
                             .OrderBy(n => n, StringComparer.OrdinalIgnoreCase).ToList();
            var forza = names.Where(n => n.Contains("forza", StringComparison.OrdinalIgnoreCase)
                                      || n.Contains("fh6", StringComparison.OrdinalIgnoreCase)
                                      || n.Contains("horizon", StringComparison.OrdinalIgnoreCase)).ToList();
            var snap = string.Join(",", names);
            foreach (var p in procs) p.Dispose();
            if (snap == _lastProcSnapshot) return;
            _lastProcSnapshot = snap;
            _log.Info($"[diag] Game not found. Visible processes ({names.Count}): {snap}");
            _log.Info(forza.Count > 0
                ? $"[diag] Forza-like processes: {string.Join(", ", forza)}"
                : "[diag] No Forza-like process visible. On Steam Deck: the trainer is probably in a different Wine prefix than the game — start it with steamos/run-trainer.sh while the game is running.");
        }
        catch (Exception ex) { _log.Error($"[diag] process listing failed: {ex.GetType().Name}: {ex.Message}"); }
    }

    private void Poll()
    {
        try
        {
            var was = IsAttached;
            if (_process is { HasExited: false })
                return;

            _process = SelectGameProcess();
            if (_process is null && (_pollCount++ % 5) == 0) LogProcessDiagnostics();
            var nowAttached = IsAttached;
            if (was != nowAttached)
            {
                if (nowAttached)
                {
                    _log.Info($"GAME DETECTED: PID {_process!.Id}, base=0x{BaseAddress.ToInt64():X}, module={ModuleSize} bytes");
                    var conflicts = DetectConflictingTrainers();
                    if (conflicts.Count > 0)
                        _log.Error($"Conflicting trainers detected: {string.Join(", ", conflicts)}");
                }
                else
                {
                    _log.Info("GAME LOST: FH6 process no longer running");
                }
                StatusChanged?.Invoke();
            }
        }
        catch (Exception ex) { _log.Error($"GameProcess poll error: {ex.Message}"); }
    }

    /// <summary>
    /// The game process name differs by install channel ("ForzaHorizon6" vs
    /// "forzahorizon6"). Try both.
    /// </summary>
    private static Process? SelectGameProcess()
    {
        foreach (var name in new[] { "ForzaHorizon6", "forzahorizon6" })
        {
            var found = Process.GetProcessesByName(name).FirstOrDefault();
            if (found is not null) return found;
        }
        // Fallback (Wine/Proton may report truncated or differently-cased names)
        foreach (var p in Process.GetProcesses())
        {
            try
            {
                if (p.ProcessName.StartsWith("ForzaHorizon6", StringComparison.OrdinalIgnoreCase)
                    || p.ProcessName.StartsWith("forzahorizon", StringComparison.OrdinalIgnoreCase))
                    return p;
            }
            catch { }
            p.Dispose();
        }
        return null;
    }

    public List<string> DetectConflictingTrainers()
    {
        var conflicts = new List<string>();
        var ownPid = Environment.ProcessId;
        try
        {
            foreach (var proc in Process.GetProcesses())
            {
                try
                {
                    if (proc.Id == ownPid) continue;
                    var name = proc.ProcessName;
                    if (KnownTrainers.Any(t => name.Contains(t, StringComparison.OrdinalIgnoreCase)))
                        conflicts.Add($"{name} (PID {proc.Id})");
                }
                catch { }
                finally { proc.Dispose(); }
            }
        }
        catch { }
        return conflicts;
    }

    public void Dispose() => _poll.Dispose();
}
