# Runtime: Windows PowerShell 5.1 (.NET Framework) -- that is what DevEco's invocations give us.
# Two rules follow from it, both learned the hard way on 2026-12-06:
#   1. No .NET Core-only APIs: [System.IO.Path]::Join / ::GetRelativePath do not exist in 5.1.
#      (A call to GetRelativePath ran 38 passing cases, then killed the script while it was
#      writing the summary -- "tests finished" and "evidence exists" are two different things.)
#   2. Keep comments ASCII. This file has no BOM, so PS 5.1 reads it as ANSI; UTF-8 Chinese in a
#      comment decodes into garbage and surfaces as a parse error pointing at syntax, not encoding.

param(
  [string]$DeviceId = "",
  [string]$BundleName = "com.earthrhythm.fittracker",
  [string]$ModuleName = "entry_test",
  [string]$TestRunner = "OpenHarmonyTestRunner",
  [Alias('ClassFilter')]
  [string[]]$ClassNames = @(),
  [ValidateSet('backup', 'content-sync', 'full')]
  [string]$Preset = 'content-sync',
  [string]$DefaultHapPath = "entry/build/default/outputs/default/entry-default-unsigned.hap",
  [string]$TestHapPath = "entry/build/default/outputs/ohosTest/entry-ohosTest-unsigned.hap",
  [string]$RunRoot = "",
  [string]$RunTag = "",
  [string]$SummaryFileName = "ohos-test-summary.md",
  [string]$LogFileName = "ohos-test-output.log",
  [int]$WaitTimeSec = 180,
  [int]$CaseTimeoutMs = 60000,
  [int]$BuildTimeoutSec = 600,
  [switch]$SkipBuild,
  [switch]$ForceBuild,
  [switch]$SkipInstall,
  [switch]$CheckOnly,
  [switch]$SkipStopDaemon
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

# Build mode for the summary. Decided up-front from the switches (it does not depend on the
# device), so even a run that aborts on a device error still reports which mode it WOULD use:
#   forced  = default; the HAPs are rebuilt before running
#   skipped = caller passed -SkipBuild explicitly
$script:buildMode = if ($SkipBuild) { 'skipped' } else { 'forced' }

$ScriptRoot = $PSScriptRoot
$RepoRoot = [System.IO.Path]::GetFullPath((Join-Path $ScriptRoot ".."))
$DevEcoEnvScriptPath = Join-Path $ScriptRoot "deveco-env.ps1"
$HdcTargetsScriptPath = Join-Path $ScriptRoot "hdc-targets.ps1"

# Anchor every path parameter to the HarmonyOS project root (`apps/harmony`); the caller's cwd
# must never take part in resolving them.
# Why: the defaults are relative (`entry/build/...`) and the rest of the script feeds them to
# Test-Path / hvigor / `hdc install` unmodified. Invoked from the repo root that means:
#   - Ensure-HapExists cannot see the file it just built -> bogus "Default HAP not found";
#   - Get-HapFacts cannot see it either -> the summary's hap mtime/bytes degrade to 'missing'.
# Same root cause as check-gates doing `process.chdir(appRoot)`: a tool must not depend on cwd.
# Keep this block ASCII-only: the file has no BOM, so Windows PowerShell 5.1 reads it as ANSI
# and any UTF-8 comment here would be mis-decoded into a parse error.
$DefaultHapPath = if ([System.IO.Path]::IsPathRooted($DefaultHapPath)) {
  [System.IO.Path]::GetFullPath($DefaultHapPath)
} else {
  [System.IO.Path]::GetFullPath((Join-Path $RepoRoot $DefaultHapPath))
}
$TestHapPath = if ([System.IO.Path]::IsPathRooted($TestHapPath)) {
  [System.IO.Path]::GetFullPath($TestHapPath)
} else {
  [System.IO.Path]::GetFullPath((Join-Path $RepoRoot $TestHapPath))
}
$DefaultRunBase = Join-Path $RepoRoot "test_run\ohosTest"

if ([string]::IsNullOrWhiteSpace($RunTag)) {
  $RunTag = (Get-Date -Format "yyyyMMdd-HHmmss") + "-p" + $PID.ToString()
}
if ([string]::IsNullOrWhiteSpace($RunRoot)) {
  $RunRoot = Join-Path $DefaultRunBase $RunTag
}

$RunRoot = [System.IO.Path]::GetFullPath($RunRoot)
$RunSummaryPath = Join-Path $RunRoot $SummaryFileName
$RunLogPath = Join-Path $RunRoot $LogFileName
$HvigorwPath = "C:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.bat"

$PresetClassMap = @{
  'backup' = @('UserDataBackupService', 'SystemBackupBridgeService')
  'content-sync' = @('ContentDatabaseService', 'SyncService', 'StartupContentSyncFlow')
  'full' = @()
}

if (-not (Test-Path $HdcTargetsScriptPath)) {
  throw ('Required script not found: ' + $HdcTargetsScriptPath)
}
. $HdcTargetsScriptPath

function New-RunArtifacts {
  New-Item -ItemType Directory -Force -Path $RunRoot | Out-Null
  Set-Content -Path $RunLogPath -Value @() -Encoding utf8
}

function Write-RunLog {
  param([string]$Text)

  Add-Content -Path $RunLogPath -Value $Text -Encoding utf8
}

function Convert-ToCmdLiteral {
  param([string]$Value)

  if ($Value.IndexOf('"') -ge 0) {
    return '"' + $Value.Replace('"', '\"') + '"'
  }
  if ($Value.IndexOf(' ') -ge 0) {
    return '"' + $Value + '"'
  }
  return $Value
}

function Resolve-CommandPath {
  param([string]$FilePath)

  if ([string]::IsNullOrWhiteSpace($FilePath)) {
    throw 'Command path is empty.'
  }

  if (Test-Path $FilePath) {
    return (Resolve-Path $FilePath).Path
  }

  $commandInfo = Get-Command $FilePath -ErrorAction SilentlyContinue
  if ($null -ne $commandInfo -and -not [string]::IsNullOrWhiteSpace($commandInfo.Source)) {
    return $commandInfo.Source
  }

  return $FilePath
}

function Invoke-LoggedCommand {
  param(
    [string]$Title,
    [string]$FilePath,
    [string[]]$Arguments,
    [int]$TimeoutSec = 0,
    [switch]$AllowFailure
  )

  Write-Host ""
  Write-Host ('[FitTracker OhosTest] ' + $Title)
  Write-RunLog ('')
  Write-RunLog ('## ' + $Title)
  Write-RunLog ('$ ' + $FilePath + ' ' + ($Arguments -join ' '))

  $stdoutPath = [System.IO.Path]::GetTempFileName()
  $stderrPath = [System.IO.Path]::GetTempFileName()
  $exitCode = 0
  $text = ''
  try {
    $resolvedFilePath = Resolve-CommandPath -FilePath $FilePath
    $resolvedArguments = $Arguments
    $pathValue = ''
    if (Test-Path Env:Path) {
      $pathValue = $env:Path
    } elseif (Test-Path Env:PATH) {
      $pathValue = $env:PATH
    }
    $extension = [System.IO.Path]::GetExtension($FilePath).ToLowerInvariant()
    if ($extension -eq '.bat' -or $extension -eq '.cmd') {
      $commandParts = New-Object 'System.Collections.Generic.List[string]'
      $commandParts.Add((Convert-ToCmdLiteral -Value $FilePath)) | Out-Null
      for ($index = 0; $index -lt $Arguments.Length; $index++) {
        $commandParts.Add((Convert-ToCmdLiteral -Value $Arguments[$index])) | Out-Null
      }

      $commandSegments = New-Object 'System.Collections.Generic.List[string]'
      if (-not [string]::IsNullOrWhiteSpace($pathValue)) {
        $commandSegments.Add(('set "PATH=' + $pathValue + '"')) | Out-Null
      }
      if (-not [string]::IsNullOrWhiteSpace($env:NODE_HOME)) {
        $commandSegments.Add(('set "NODE_HOME=' + $env:NODE_HOME + '"')) | Out-Null
      }
      $commandSegments.Add(($commandParts -join ' ')) | Out-Null

      $resolvedFilePath = $env:ComSpec
      $resolvedArguments = @('/d', '/c', ($commandSegments -join ' && '))
    }

    $hadCanonicalPath = Test-Path Env:Path
    $originalCanonicalPath = ''
    if ($hadCanonicalPath) {
      $originalCanonicalPath = $env:Path
    }

    $hadUppercasePath = Test-Path Env:PATH
    $originalUppercasePath = ''
    if ($hadUppercasePath) {
      $originalUppercasePath = $env:PATH
    }

    if ($pathValue.Length > 0) {
      $env:Path = $pathValue
    }
    if ($hadUppercasePath) {
      Remove-Item Env:PATH
    }

    try {
      $process = Start-Process -FilePath $resolvedFilePath `
        -ArgumentList $resolvedArguments `
        -WorkingDirectory $RepoRoot `
        -NoNewWindow `
        -PassThru `
        -RedirectStandardOutput $stdoutPath `
        -RedirectStandardError $stderrPath
    } finally {
      if ($hadUppercasePath) {
        $env:PATH = $originalUppercasePath
      }
      if ($hadCanonicalPath) {
        $env:Path = $originalCanonicalPath
      } elseif (Test-Path Env:Path) {
        Remove-Item Env:Path
      }
    }

    if ($TimeoutSec -gt 0) {
      $finished = $process.WaitForExit($TimeoutSec * 1000)
      if (-not $finished) {
        try {
          Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
        } catch {
        }
        throw ($Title + ' timed out after ' + $TimeoutSec.ToString() + ' seconds')
      }
    } else {
      $process.WaitForExit()
    }

    $stdoutText = ''
    $stderrText = ''
    if (Test-Path $stdoutPath) {
      $stdoutRaw = Get-Content -Path $stdoutPath -Raw -Encoding UTF8
      if ($null -ne $stdoutRaw) {
        $stdoutText = $stdoutRaw.TrimEnd()
      }
    }
    if (Test-Path $stderrPath) {
      $stderrRaw = Get-Content -Path $stderrPath -Raw -Encoding UTF8
      if ($null -ne $stderrRaw) {
        $stderrText = $stderrRaw.TrimEnd()
      }
    }
    $textParts = @($stdoutText, $stderrText) | Where-Object { $_.Length -gt 0 }
    $text = ($textParts -join [Environment]::NewLine).TrimEnd()
    $process.Refresh()
    if ($process.HasExited) {
      $exitCode = $process.ExitCode
    }
  } finally {
    if (Test-Path $stdoutPath) {
      Remove-Item -LiteralPath $stdoutPath -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path $stderrPath) {
      Remove-Item -LiteralPath $stderrPath -Force -ErrorAction SilentlyContinue
    }
  }

  if ($text.Length -gt 0) {
    Write-Host $text
    Write-RunLog $text
  }

  if ($null -eq $exitCode) {
    $exitCode = 0
  }

  if (-not $AllowFailure -and $exitCode -ne 0) {
    throw ($Title + ' failed (exit ' + $exitCode.ToString() + ')')
  }

  return @{
    ExitCode = $exitCode
    Output = $text
  }
}

function Get-HdcPrefixArgs {
  $prefix = @()
  if ($DeviceId.Length -gt 0) {
    $prefix += '-t'
    $prefix += $DeviceId
  }
  return $prefix
}

function Invoke-HdcCommand {
  param(
    [string]$Title,
    [string[]]$Arguments,
    [switch]$AllowFailure
  )

  $fullArgs = @()
  $fullArgs += Get-HdcPrefixArgs
  $fullArgs += $Arguments
  return Invoke-LoggedCommand -Title $Title -FilePath 'hdc' -Arguments $fullArgs -AllowFailure:$AllowFailure
}

function Resolve-ClassNames {
  $filtered = @($ClassNames | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
  if ($filtered.Count -gt 0) {
    return $filtered
  }
  if ($PresetClassMap.ContainsKey($Preset)) {
    return @($PresetClassMap[$Preset])
  }
  return @()
}

function Ensure-DevEcoEnvironment {
  if (-not (Test-Path $DevEcoEnvScriptPath)) {
    throw ('Required script not found: ' + $DevEcoEnvScriptPath)
  }
  . $DevEcoEnvScriptPath
}

function Resolve-HapFullPath {
  param([string]$Path)
  if ([System.IO.Path]::IsPathRooted($Path)) { return $Path }
  return (Join-Path $RepoRoot $Path)
}

# Real file facts, NOT "when did this command start".
# If the HAP is left over from a previous build (or hvigor reported up-to-date), the mtime is
# the real file time; filling it with Date.now() would make an old artifact look fresh -- the
# exact false-green this change is meant to remove.
function Get-HapFacts {
  param([string]$Path)
  $full = Resolve-HapFullPath -Path $Path
  if (-not (Test-Path $full)) {
    return @{ Mtime = 'missing'; Bytes = 'missing' }
  }
  $item = Get-Item -LiteralPath $full
  return @{
    Mtime = $item.LastWriteTime.ToString('yyyy-MM-ddTHH:mm:sszzz')
    Bytes = [string]$item.Length
  }
}

function Ensure-HapExists {
  param(
    [string]$Path,
    [string]$Label
  )

  if (-not (Test-Path $Path)) {
    throw ($Label + ' not found: ' + $Path)
  }
}

function Invoke-HvigorStopDaemon {
  if ($SkipStopDaemon) {
    return
  }

  if (-not (Test-Path $HvigorwPath)) {
    throw ('hvigorw.bat not found: ' + $HvigorwPath)
  }

  Invoke-LoggedCommand -Title 'stop hvigor daemon' -FilePath $HvigorwPath -Arguments @('--stop-daemon') -AllowFailure
}

function Invoke-HvigorBuild {
  param(
    [string]$ModuleTarget,
    [string]$Label,
    [string]$ExpectedHapPath
  )

  if (-not (Test-Path $HvigorwPath)) {
    throw ('hvigorw.bat not found: ' + $HvigorwPath)
  }

  $buildArgs = @(
    'assembleHap',
    '--mode',
    'module',
    '-p',
    ('module=' + $ModuleTarget),
    '-p',
    'product=default',
    '--no-parallel'
  )

  Invoke-HvigorStopDaemon
  $firstAttempt = Invoke-LoggedCommand -Title ('build ' + $Label) -FilePath $HvigorwPath -Arguments $buildArgs -TimeoutSec $BuildTimeoutSec -AllowFailure
  if ($firstAttempt.ExitCode -eq 0) {
    return
  }

  Write-Host ('[FitTracker OhosTest] retrying build after hvigor daemon reset: ' + $Label)
  Invoke-HvigorStopDaemon
  $secondAttempt = Invoke-LoggedCommand -Title ('retry build ' + $Label) -FilePath $HvigorwPath -Arguments $buildArgs -TimeoutSec $BuildTimeoutSec -AllowFailure
  if ($secondAttempt.ExitCode -ne 0) {
    if (Test-Path $ExpectedHapPath) {
      Write-Host ('[FitTracker OhosTest] build fallback: reuse existing HAP for ' + $Label)
      Write-RunLog ('[build fallback] reuse existing HAP: ' + $ExpectedHapPath)
      return
    }
    throw ('Build failed for ' + $Label)
  }
}

function Test-ShouldBuild {
  # Default is FORCE BUILD. A default must never be the silently-degradable option:
  # if reusing a previously built HAP were the default, every fresh evidence batch would
  # silently depend on whatever HAP happened to be on disk.
  # -SkipBuild still exists, but it has to be passed explicitly; -ForceBuild is kept as an
  # explicit alias for the (now default) force behaviour.
  if ($SkipBuild) {
    return $false
  }
  # Everything else -> build. -ForceBuild is now redundant but kept as an explicit alias so
  # existing call sites keep their meaning.
  return $true
}

function New-TestReport {
  $report = [ordered]@{
    TestsRun = 0
    FailureCount = 0
    ErrorCount = 0
    PassCount = 0
    IgnoreCount = 0
    AdvertisedTestCount = 0
    FinishedResultCode = ''
    FinishedResultMessage = ''
    FailureCases = New-Object 'System.Collections.Generic.List[object]'
  }
  return $report
}

function Parse-TestOutput {
  param([string]$RawOutput)

  $report = New-TestReport
  $currentClass = ''
  $currentTest = ''
  $currentStream = ''
  $currentIndex = 0

  if ([string]::IsNullOrWhiteSpace($RawOutput)) {
    return $report
  }

  $lines = $RawOutput -split "`r?`n"
  for ($index = 0; $index -lt $lines.Length; $index++) {
    $line = $lines[$index].Trim()
    if ($line -match '^OHOS_REPORT_STATUS: class=(.*)$') {
      $currentClass = $Matches[1].Trim()
      continue
    }
    if ($line -match '^OHOS_REPORT_STATUS: test=(.*)$') {
      $currentTest = $Matches[1].Trim()
      continue
    }
    if ($line -match '^OHOS_REPORT_STATUS: current=(\d+)$') {
      $currentIndex = [int]$Matches[1]
      continue
    }
    if ($line -match '^OHOS_REPORT_STATUS: numtests=(\d+)$') {
      $advertisedCount = [int]$Matches[1]
      if ($advertisedCount -gt $report.AdvertisedTestCount) {
        $report.AdvertisedTestCount = $advertisedCount
      }
      continue
    }
    if ($line -match '^OHOS_REPORT_STATUS: stream=(.*)$') {
      $currentStream = $Matches[1]
      continue
    }
    if ($line -match '^OHOS_REPORT_STATUS_CODE: (-?\d+)$') {
      $statusCode = [int]$Matches[1]
      if ($statusCode -eq 0) {
        $report.TestsRun++
        $report.PassCount++
        $currentStream = ''
        continue
      }
      if ($statusCode -eq 2) {
        $report.TestsRun++
        $report.IgnoreCount++
        $currentStream = ''
        continue
      }
      if ($statusCode -lt 0) {
        $report.TestsRun++
        if ($statusCode -eq -1) {
          $report.ErrorCount++
        } else {
          $report.FailureCount++
        }
        $report.FailureCases.Add([pscustomobject]@{
          ClassName = $currentClass
          TestName = $currentTest
          CurrentIndex = $currentIndex
          StatusCode = $statusCode
          Message = $currentStream
        }) | Out-Null
      }
      $currentStream = ''
      continue
    }
    if ($line -match '^OHOS_REPORT_RESULT: stream=Tests run: (\d+), Failure: (\d+), Error: (\d+), Pass: (\d+), Ignore: (\d+)$') {
      $report.TestsRun = [int]$Matches[1]
      $report.FailureCount = [int]$Matches[2]
      $report.ErrorCount = [int]$Matches[3]
      $report.PassCount = [int]$Matches[4]
      $report.IgnoreCount = [int]$Matches[5]
      continue
    }
    if ($line -match '^TestFinished-ResultCode: (-?\d+)$') {
      $report.FinishedResultCode = $Matches[1]
      continue
    }
    if ($line -match '^TestFinished-ResultMsg: (.*)$') {
      $report.FinishedResultMessage = $Matches[1]
      continue
    }
  }

  return $report
}

function Test-DeviceScreenLockedOutput {
  param([string]$RawOutput)

  if ([string]::IsNullOrWhiteSpace($RawOutput)) {
    return $false
  }

  return $RawOutput.IndexOf('Error Code:10106102', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
    $RawOutput.IndexOf('device screen is locked', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
    $RawOutput.IndexOf('unlock screen failed', [System.StringComparison]::OrdinalIgnoreCase) -ge 0
}

function Test-IncompleteHypiumOutput {
  param([object]$Report)

  if ($Report.TestsRun -le 0) {
    return $false
  }
  if ($Report.FinishedResultCode.Length -gt 0) {
    return $false
  }
  if ($Report.AdvertisedTestCount -le 0) {
    return $false
  }

  return $Report.TestsRun -lt $Report.AdvertisedTestCount
}

function Get-HapRootRelative {
  # Deepest directory that contains both HAPs, rendered relative to the project root with '/'.
  # Only used for the summary's `hap root:` line (a grep-friendly bridge for the old habit).
  $dirs = @(
    [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($DefaultHapPath)),
    [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($TestHapPath))
  ) | Select-Object -Unique
  $common = $dirs[0]
  if ($dirs.Count -gt 1) {
    while (-not $dirs[1].StartsWith($common, [System.StringComparison]::OrdinalIgnoreCase)) {
      $parent = [System.IO.Path]::GetDirectoryName($common)
      if ([string]::IsNullOrEmpty($parent) -or $parent -eq $common) { break }
      $common = $parent
    }
  }
  # PS 5.1 (.NET Framework) has no [System.IO.Path]::GetRelativePath — build it via Uri instead.
  $fromUri = New-Object System.Uri (($RepoRoot.TrimEnd('\') + '\'))
  $toUri = New-Object System.Uri (($common.TrimEnd('\') + '\'))
  $relative = [System.Uri]::UnescapeDataString($fromUri.MakeRelativeUri($toUri).ToString())
  return $relative.Replace('\', '/').TrimEnd('/')
}

function Write-TestSummary {
  param(
    [string]$Status,
    [string]$FailureReason,
    [object]$Report
  )

  $summaryLines = @()
  $summaryLines += '# FitTracker ohosTest summary'
  $summaryLines += ''
  $summaryLines += '- date: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
  $summaryLines += '- status: ' + $Status
  $summaryLines += '- device id: ' + $DeviceId
  $summaryLines += '- bundle: ' + $BundleName
  $summaryLines += '- module: ' + $ModuleName
  $summaryLines += '- test runner: ' + $TestRunner
  $summaryLines += '- preset: ' + $Preset
  $summaryLines += '- class filter: ' + ((Resolve-ClassNames) -join ', ')
  # hap root: the two paths below are absolute on purpose (anchored to apps/harmony, so the caller's
  # cwd cannot fake or hide them). This extra line keeps the old habit working: anyone grepping
  # for the project-relative prefix still gets a stable string. Bridge, not a rollback.
  $summaryLines += '- hap root: ' + (Get-HapRootRelative)
  $summaryLines += '- default hap: ' + $DefaultHapPath
  $summaryLines += '- test hap: ' + $TestHapPath
  # build / hap facts: the two fields that turn "artifacts are fresh" from folklore into a check.
  # A batch with `build: skipped` must NOT be used for attribution (see script header + docs).
  $modelBuildMode = if ($null -eq $script:buildMode) { 'unknown' } else { $script:buildMode }
  $summaryLines += '- build: ' + $modelBuildMode
  $defaultFacts = Get-HapFacts -Path $DefaultHapPath
  $testFacts = Get-HapFacts -Path $TestHapPath
  $summaryLines += '- default hap mtime: ' + $defaultFacts.Mtime
  $summaryLines += '- default hap bytes: ' + $defaultFacts.Bytes
  $summaryLines += '- test hap mtime: ' + $testFacts.Mtime
  $summaryLines += '- test hap bytes: ' + $testFacts.Bytes
  # device_probe: the ONE line that separates "environment was broken" from "code was broken".
  # `hdc list targets` saying Connected is not availability (an emulator that is still booting
  # reports Connected and fails every real command); so we record the actual probe command and
  # its verdict. 'not-run' means readiness was never checked -- not a pass.
  $probe = $script:LastDeviceProbe
  if ($null -eq $probe -or $probe.Result -eq 'not-run') {
    # Aborted before readiness was ever checked: say so plainly instead of printing an empty command.
    $summaryLines += '- device_probe: not-run'
  } else {
    $summaryLines += '- device_probe: ' + $probe.Command + ' -> ' + $probe.Result
  }
  $summaryLines += '- run root: ' + $RunRoot
  $summaryLines += '- raw log: ' + $RunLogPath
  $summaryLines += '- tests run: ' + $Report.TestsRun.ToString()
  $summaryLines += '- pass: ' + $Report.PassCount.ToString()
  $summaryLines += '- failure: ' + $Report.FailureCount.ToString()
  $summaryLines += '- error: ' + $Report.ErrorCount.ToString()
  $summaryLines += '- ignore: ' + $Report.IgnoreCount.ToString()
  $summaryLines += '- result code: ' + $Report.FinishedResultCode
  $summaryLines += '- result message: ' + $Report.FinishedResultMessage
  $summaryLines += ''
  $summaryLines += '## failure notes'
  if ($FailureReason.Length -gt 0) {
    $summaryLines += '- failure reason: ' + $FailureReason
  } else {
    $summaryLines += '- none'
  }
  $summaryLines += ''
  $summaryLines += '## failed cases'
  if ($Report.FailureCases.Count -eq 0) {
    $summaryLines += '- none'
  } else {
    for ($index = 0; $index -lt $Report.FailureCases.Count; $index++) {
      $failureCase = $Report.FailureCases[$index]
      $summaryLines += '- ' + $failureCase.ClassName + ' :: ' + $failureCase.TestName + ' :: code=' + $failureCase.StatusCode.ToString()
      if ($failureCase.Message.Length -gt 0) {
        $summaryLines += '  - ' + $failureCase.Message
      }
    }
  }

  Set-Content -Path $RunSummaryPath -Value $summaryLines -Encoding utf8
}

function Get-RequestedClassFilter {
  $filtered = @(Resolve-ClassNames)
  if ($filtered.Count -eq 0) {
    return ''
  }
  return ($filtered -join ',')
}

New-RunArtifacts

$runStatus = 'failed'
$failureReason = ''
$report = New-TestReport

try {
  Ensure-DevEcoEnvironment
  if ($CheckOnly) {
    if (-not $SkipBuild) {
      if (-not (Test-Path $HvigorwPath)) {
        throw ('hvigorw.bat not found: ' + $HvigorwPath)
      }
    }
    if (-not $ForceBuild) {
      Ensure-HapExists -Path $DefaultHapPath -Label 'Default HAP'
      Ensure-HapExists -Path $TestHapPath -Label 'ohosTest HAP'
    }

    Write-Host ""
    Write-Host '[FitTracker OhosTest] Check-only passed. Run without -CheckOnly to execute Hypium tests.'
    $runStatus = 'check-only'
    return
  }

  $targetsResult = Invoke-LoggedCommand -Title 'check hdc targets' -FilePath 'hdc' -Arguments @('list', 'targets', '-v')
  Wait-HdcTargetsReady -DeviceId $DeviceId -InitialRawOutput $targetsResult.Output -MaxWaitSeconds 90 -PollSeconds 5 | Out-Null

  $script:buildMode = if (Test-ShouldBuild) { 'forced' } else { 'skipped' }
  if (Test-ShouldBuild) {
    Invoke-HvigorBuild -ModuleTarget 'entry@default' -Label 'entry@default' -ExpectedHapPath $DefaultHapPath
    Invoke-HvigorBuild -ModuleTarget 'entry@ohosTest' -Label 'entry@ohosTest' -ExpectedHapPath $TestHapPath
  } else {
    Write-Host '[FitTracker OhosTest] reuse existing HAP artifacts; pass -ForceBuild to rebuild.'
    Write-RunLog '[build] skipped; reusing existing HAP artifacts.'
  }

  Ensure-HapExists -Path $DefaultHapPath -Label 'Default HAP'
  Ensure-HapExists -Path $TestHapPath -Label 'ohosTest HAP'

  if (-not $SkipInstall) {
    Invoke-HdcCommand -Title 'install default hap' -Arguments @('install', '-r', $DefaultHapPath) | Out-Null
    Invoke-HdcCommand -Title 'install ohosTest hap' -Arguments @('install', '-r', $TestHapPath) | Out-Null
  }

  $testArgs = @(
    'shell',
    'aa',
    'test',
    '-b',
    $BundleName,
    '-m',
    $ModuleName,
    '-s',
    'unittest',
    $TestRunner
  )

  if ($CaseTimeoutMs -gt 0) {
    $testArgs += '-s'
    $testArgs += 'timeout'
    $testArgs += $CaseTimeoutMs.ToString()
  }

  $classFilter = Get-RequestedClassFilter
  if ($classFilter.Length -gt 0) {
    $testArgs += '-s'
    $testArgs += 'class'
    $testArgs += $classFilter
  }
  $testArgs += '-w'
  $testArgs += $WaitTimeSec.ToString()

  $testResult = Invoke-HdcCommand -Title 'run ohosTest Hypium suite' -Arguments $testArgs
  $report = Parse-TestOutput -RawOutput $testResult.Output

  if ($report.TestsRun -eq 0 -and $report.FailureCases.Count -eq 0) {
    if ($testResult.Output -match 'Not match target founded') {
      throw 'HDC target was not found while installing or running ohosTest.'
    }
    if (Test-DeviceScreenLockedOutput -RawOutput $testResult.Output) {
      $runStatus = 'blocked-device-lock'
      $failureReason = 'Device-side blocker: the HarmonyOS device screen is locked in developer mode, so aa test cannot launch the test ability.'
      throw $failureReason
    }
    throw 'No Hypium test result was parsed from aa test output.'
  }

  if (Test-IncompleteHypiumOutput -Report $report) {
    $runStatus = 'blocked-device-interrupted'
    $failureReason = 'Device-side blocker: Hypium output ended early after ' + $report.TestsRun.ToString() + '/' +
      $report.AdvertisedTestCount.ToString() + ' completed tests without a final result code.'
    throw $failureReason
  }

  if ($report.FailureCount -gt 0 -or $report.ErrorCount -gt 0) {
    $failureReason = 'Hypium reported failed or errored cases.'
    $runStatus = 'failed'
  } elseif ($report.FinishedResultCode -ne '' -and $report.FinishedResultCode -ne '0') {
    $failureReason = 'TestFinished-ResultCode=' + $report.FinishedResultCode
    $runStatus = 'failed'
  } else {
    $runStatus = 'passed'
  }
}
catch {
  if ($failureReason.Length -eq 0) {
    $failureReason = $_.Exception.Message
  }
  throw
}
finally {
  Write-TestSummary -Status $runStatus -FailureReason $failureReason -Report $report
  Write-Host ''
  Write-Host ('[FitTracker OhosTest] Summary written to ' + $RunSummaryPath)
}

# Exit code must agree with the summary status.
# History: this script returned 0 even when the summary said "status: failed", so CI (which only
# looks at the exit code) treated a red run as green (false-green class 2).
# Now: failed / blocked-* exit non-zero; passed / check-only exit 0.
# The judge is still the summary status; the exit code only amplifies it.
if ($runStatus -eq "failed" -or $runStatus -eq "blocked-device-lock" -or $runStatus -eq "blocked-device-interrupted") {
  Write-Host ("[FitTracker OhosTest] EXIT 1 (status=" + $runStatus + ")")
  exit 1
}

Write-Host ("[FitTracker OhosTest] EXIT 0 (status=" + $runStatus + ")")
exit 0
