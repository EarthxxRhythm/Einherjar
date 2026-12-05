# Runtime: Windows PowerShell 5.1 (.NET Framework) -- that is what DevEco's invocations give us.
# Two rules follow from it, both learned the hard way on 2026-12-06:
#   1. No .NET Core-only APIs: [System.IO.Path]::Join / ::GetRelativePath do not exist in 5.1.
#      (A call to GetRelativePath ran 38 passing cases, then killed the script while it was
#      writing the summary -- "tests finished" and "evidence exists" are two different things.)
#   2. Keep comments ASCII. This file has no BOM, so PS 5.1 reads it as ANSI; UTF-8 Chinese in a
#      comment decodes into garbage and surfaces as a parse error pointing at syntax, not encoding.

Set-StrictMode -Version Latest

function Get-HdcTargetEntries {
  param([string]$RawOutput)

  $entries = New-Object 'System.Collections.Generic.List[object]'
  if ([string]::IsNullOrWhiteSpace($RawOutput)) {
    return @()
  }

  $lines = $RawOutput -split "`r?`n"
  for ($index = 0; $index -lt $lines.Length; $index++) {
    $line = $lines[$index].Trim()
    if ($line.Length -eq 0) {
      continue
    }
    if ($line -eq '[Empty]') {
      continue
    }
    if ($line.StartsWith('[List')) {
      continue
    }

    $match = [regex]::Match($line, '^(?<Id>\S+)\s+(?<Transport>\S+)\s+(?<State>\S+)')
    if (-not $match.Success) {
      continue
    }

    $entries.Add([pscustomobject]@{
        Id = $match.Groups['Id'].Value
        Transport = $match.Groups['Transport'].Value
        State = $match.Groups['State'].Value
        Raw = $line
      }) | Out-Null
  }

  return @($entries.ToArray())
}

function Get-HdcTargetSummary {
  param([string]$RawOutput)

  $entries = @(Get-HdcTargetEntries -RawOutput $RawOutput)
  $readyStates = @('Ready', 'Connected')
  $unsupportedTransports = @('UART')
  $usableTargets = @($entries | Where-Object { $unsupportedTransports -notcontains $_.Transport })
  $readyTargets = @($entries | Where-Object { $readyStates -contains $_.State })
  $readyUsableTargets = @($usableTargets | Where-Object { $readyStates -contains $_.State })
  $unknownTargets = @($entries | Where-Object { $_.State -eq 'Unknown' })
  $otherTargets = @($entries | Where-Object { $readyStates -notcontains $_.State -and $_.State -ne 'Unknown' })
  $unsupportedTargets = @($entries | Where-Object { $unsupportedTransports -contains $_.Transport })

  return [pscustomobject]@{
    Entries = $entries
    UsableTargets = $usableTargets
    ReadyTargets = $readyTargets
    ReadyUsableTargets = $readyUsableTargets
    UnknownTargets = $unknownTargets
    OtherTargets = $otherTargets
    UnsupportedTargets = $unsupportedTargets
  }
}

function Assert-HdcTargetsReady {
  param(
    [string]$RawOutput,
    [string]$DeviceId = ''
  )

  $summary = Get-HdcTargetSummary -RawOutput $RawOutput
  if ($summary.Entries.Count -eq 0) {
    throw 'No HDC targets are listed. Connect a device or start a simulator before running this command.'
  }

  if (-not [string]::IsNullOrWhiteSpace($DeviceId)) {
    $matchingTargets = @($summary.Entries | Where-Object { $_.Id -eq $DeviceId })
    if ($matchingTargets.Count -eq 0) {
      throw ("HDC target '" + $DeviceId + "' is not listed. Available targets: " + (($summary.Entries | ForEach-Object { $_.Raw }) -join '; '))
    }

    $readyMatch = @($matchingTargets | Where-Object { $_.State -eq 'Ready' -or $_.State -eq 'Connected' })
    if ($readyMatch.Count -gt 0) {
      return
    }

    throw ("HDC target '" + $DeviceId + "' is listed but not usable yet. Current state: " + (($matchingTargets | ForEach-Object { $_.State }) -join ', ') + '. Wait for the simulator/device to finish booting, then retry.')
  }

  if ($summary.ReadyUsableTargets.Count -gt 0) {
    return
  }

  if ($summary.UsableTargets.Count -eq 0 -and $summary.UnsupportedTargets.Count -gt 0) {
    throw ('Only unsupported HDC targets are listed for automation: ' + (($summary.UnsupportedTargets | ForEach-Object { $_.Raw }) -join '; ') + '. Connect a USB or TCP device/simulator before running this command.')
  }

  if ($summary.UnknownTargets.Count -gt 0) {
    throw ('HDC targets are listed but not usable yet: ' + (($summary.UnknownTargets | ForEach-Object { $_.Raw }) -join '; ') + '. Wait for the simulator/device to finish booting, then retry.')
  }

  throw ('HDC targets are listed but not usable yet: ' + (($summary.UsableTargets | ForEach-Object { $_.Raw }) -join '; '))
}

# Real availability probe.
#
# `hdc list targets` saying Connected is NOT the same as the device being usable: an emulator
# that is still booting shows up as Connected while every real command fails with
# "listed but not usable yet ... Offline". Same class of mistake as "exit 0 means passed":
# the cheap status line describes intent, not readiness.
#
# So after the status line looks right we run one actual shell command and require its marker.
# Last probe record, surfaced into ohos-test summaries as `device_probe:`.
# 'not-run' is a distinct state: it means readiness was never even checked (aborted earlier),
# which must not be read as "probe passed".
$script:LastDeviceProbe = @{ Command = ''; Result = 'not-run' }

function Test-DeviceResponsive {
  param([string]$DeviceId = '')

  $hdcArgs = @()
  if (-not [string]::IsNullOrWhiteSpace($DeviceId)) {
    $hdcArgs += @('-t', $DeviceId)
  }
  $hdcArgs += @('shell', 'echo', '__hdc_probe_ok__')
  $commandText = 'hdc ' + ($hdcArgs -join ' ')

  $ok = $false
  try {
    $out = & hdc @hdcArgs 2>&1
    if ($LASTEXITCODE -eq 0) {
      $text = (@($out) | ForEach-Object { $_.ToString() }) -join ' '
      $ok = $text.Contains('__hdc_probe_ok__')
    }
  } catch {
    $ok = $false
  }

  # Recorded for summaries: the command and its verdict, not just a boolean.
  $script:LastDeviceProbe = @{
    Command = $commandText
    Result = if ($ok) { 'ok' } else { 'failed' }
  }
  return $ok
}

function Wait-HdcTargetsReady {
  param(
    [string]$DeviceId = '',
    [string]$InitialRawOutput = '',
    [int]$MaxWaitSeconds = 90,
    [int]$PollSeconds = 5
  )

  $lastRawOutput = $InitialRawOutput
  if ([string]::IsNullOrWhiteSpace($lastRawOutput)) {
    $rawOutput = & hdc list targets -v
    if ($LASTEXITCODE -ne 0) {
      throw 'Failed to query HDC targets.'
    }
    $lastRawOutput = (@($rawOutput) | ForEach-Object { $_.ToString() }) -join [Environment]::NewLine
  }

  $attempts = [Math]::Max([int][Math]::Ceiling($MaxWaitSeconds / [Math]::Max($PollSeconds, 1)), 1)
  for ($attempt = 0; $attempt -lt $attempts; $attempt++) {
    $statusReady = $false
    $statusError = $null
    try {
      Assert-HdcTargetsReady -RawOutput $lastRawOutput -DeviceId $DeviceId
      $statusReady = $true
    } catch {
      $statusError = $_
    }

    if ($statusReady -and (Test-DeviceResponsive -DeviceId $DeviceId)) {
      return $lastRawOutput
    }

    if ($attempt -eq ($attempts - 1)) {
      if (-not $statusReady) {
        throw $statusError
      }
      # Status line says ready but a real command did not answer: do NOT report success.
      throw ('HDC target ' + $DeviceId + ' (or the only target) is listed but does not respond to a shell command within ' + $MaxWaitSeconds.ToString() + 's. `hdc list targets` showing Connected is not availability; wait for the device to finish booting and retry.')
    }

    Start-Sleep -Seconds $PollSeconds
    $rawOutput = & hdc list targets -v
    if ($LASTEXITCODE -ne 0) {
      throw 'Failed to query HDC targets.'
    }
    $lastRawOutput = (@($rawOutput) | ForEach-Object { $_.ToString() }) -join [Environment]::NewLine
  }

  return $lastRawOutput
}
