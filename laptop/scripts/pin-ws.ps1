# Pins the working set of the next victory.exe: Windows keeps at least -MinGB of it in RAM (hard
# minimum), so the per-frame copies stop faulting trimmed pages back in.
param([double]$MinGB = 9, [double]$MaxGB = 14, [int]$WaitSeconds = 120, [string]$Log)
Add-Type -Namespace Ws -Name Native -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError = true)]
public static extern bool SetProcessWorkingSetSizeEx(IntPtr process, UIntPtr min, UIntPtr max, uint flags);
'@
$p = $null
for ($i = 0; $i -lt $WaitSeconds -and -not $p; $i++) { $p = Get-Process victory -ErrorAction SilentlyContinue | Select-Object -First 1; if (-not $p) { Start-Sleep 1 } }
if (-not $p) { 'no victory process'; exit 1 }
Start-Sleep -Seconds 5
$min = [UIntPtr]([uint64]($MinGB * 1GB)); $max = [UIntPtr]([uint64]($MaxGB * 1GB))
# QUOTA_LIMITS_HARDWS_MIN_ENABLE (1) | QUOTA_LIMITS_HARDWS_MAX_DISABLE (8)
$ok = [Ws.Native]::SetProcessWorkingSetSizeEx($p.Handle, $min, $max, 9)
$err = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
$msg = "pin pid=$($p.Id) min=${MinGB}GB max=${MaxGB}GB ok=$ok err=$err"
if ($Log) { $msg | Out-File -Append -Encoding utf8 $Log }
$msg
