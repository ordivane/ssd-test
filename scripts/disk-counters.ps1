# Samples cumulative disk bytes every second while a benchmark runs.
# Usage:  powershell -f disk-counters.ps1 start   (begins sampling to disk-samples.csv)
#         powershell -f disk-counters.ps1 stop    (stops sampling, writes totals)

param([string]$Action = "start")

$out  = Join-Path $PSScriptRoot "..\data\disk-samples.csv"
$pidf = Join-Path $PSScriptRoot "..\data\.sampler.pid"

switch ($Action) {
  "start" {
    Remove-Item $out -ErrorAction SilentlyContinue
    "timestamp,read_bytes,write_bytes" | Out-File -FilePath $out -Encoding utf8
    $job = Start-Job -ScriptBlock {
      param($f)
      while ($true) {
        $d = Get-CimInstance Win32_PerfRawData_PerfDisk_PhysicalDisk |
             Where-Object { $_.Name -like '0*' }
        foreach ($x in $d) {
          "$([DateTimeOffset]::UtcNow.ToUnixTimeSeconds()),$($x.DiskReadBytesPerSec),$($x.DiskWriteBytesPerSec)" |
            Out-File -FilePath $f -Append -Encoding utf8
        }
        Start-Sleep -Seconds 1
      }
    } -ArgumentList $out
    $job.Id | Out-File -FilePath $pidf -Encoding utf8
    Write-Host "sampling -> $out"
  }
  "stop" {
    if (Test-Path $pidf) {
      $id = Get-Content $pidf
      Stop-Job -Id $id -ErrorAction SilentlyContinue
      Remove-Job -Id $id -Force -ErrorAction SilentlyContinue
      Remove-Item $pidf
    }
    $rows = Import-Csv $out
    if ($rows.Count -ge 2) {
      $first = $rows[0]; $last = $rows[-1]
      $rd = ([double]$last.read_bytes  - [double]$first.read_bytes)  / 1MB
      $wr = ([double]$last.write_bytes - [double]$first.write_bytes) / 1MB
      $secs = [double]$last.timestamp - [double]$first.timestamp
      Write-Host ("read  {0:N1} MB" -f $rd)
      Write-Host ("write {0:N1} MB" -f $wr)
      Write-Host ("over  {0:N0} s" -f $secs)
    }
  }
  default { Write-Host "usage: disk-counters.ps1 start|stop" }
}
