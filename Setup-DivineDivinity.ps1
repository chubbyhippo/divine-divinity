param(
    [string]$GameDirectory = $PSScriptRoot
)

$ErrorActionPreference = 'Stop'

function Test-IsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Assert-GameInstallation {
    param([string]$Path)

    foreach ($fileName in @('div.exe', 'configtool.exe', 'config.div')) {
        $filePath = Join-Path $Path $fileName
        if (-not (Test-Path -LiteralPath $filePath -PathType Leaf)) {
            throw "Required game file '$fileName' was not found in '$Path'. Put this script beside the game's files and run it again."
        }
    }

    $configPath = Join-Path $Path 'config.div'
    $configText = [System.IO.File]::ReadAllText($configPath)
    if ($configText.Contains([char]0)) {
        throw "'$configPath' does not look like the expected text configuration file; no setup changes were made."
    }
}

function New-SetupBackupDirectory {
    param([string]$Path)

    $backupPath = Join-Path $Path ('.setup-backup\' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
    New-Item -ItemType Directory -Path $backupPath -Force | Out-Null
    return $backupPath
}

function Backup-ExistingFile {
    param(
        [string]$Path,
        [string]$BackupDirectory
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return
    }

    $backupPath = Join-Path $BackupDirectory ([System.IO.Path]::GetFileName($Path))
    if (-not (Test-Path -LiteralPath $backupPath)) {
        Copy-Item -LiteralPath $Path -Destination $backupPath
    }
}

function Write-TextWithBackup {
    param(
        [string]$Path,
        [string]$Content,
        [string]$BackupDirectory
    )

    if ((Test-Path -LiteralPath $Path -PathType Leaf) -and
        [System.IO.File]::ReadAllText($Path) -ceq $Content) {
        return
    }

    Backup-ExistingFile -Path $Path -BackupDirectory $BackupDirectory
    $encoding = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Content, $encoding)
}

function Copy-FileWithBackup {
    param(
        [string]$Source,
        [string]$Destination,
        [string]$BackupDirectory
    )

    if (Test-Path -LiteralPath $Destination -PathType Leaf) {
        $sourceHash = (Get-FileHash -LiteralPath $Source -Algorithm SHA256).Hash
        $destinationHash = (Get-FileHash -LiteralPath $Destination -Algorithm SHA256).Hash
        if ($sourceHash -eq $destinationHash) {
            return
        }
        Backup-ExistingFile -Path $Destination -BackupDirectory $BackupDirectory
    }

    Copy-Item -LiteralPath $Source -Destination $Destination -Force
}

function Set-ConfigDivSettings {
    param(
        [string]$Path,
        [string]$BackupDirectory
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "The game configuration file '$Path' does not exist."
    }

    $text = [System.IO.File]::ReadAllText($Path)
    if ($text.Contains([char]0)) {
        throw "'$Path' is not a readable text configuration file."
    }

    $newline = if ($text.Contains("`r`n")) { "`r`n" } elseif ($text.Contains("`r")) { "`r" } else { "`n" }
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($line in [regex]::Split($text, "\r\n|\n|\r")) {
        $lines.Add($line)
    }
    if ($lines.Count -gt 0 -and $lines[$lines.Count - 1] -eq '') {
        $lines.RemoveAt($lines.Count - 1)
    }

    $settings = @(
        @{ Pattern = '^\s*width(?:\s+.*)?$'; Line = 'width 1280' },
        @{ Pattern = '^\s*height(?:\s+.*)?$'; Line = 'height 720' },
        @{ Pattern = '^\s*smooth(?:\s+.*)?$'; Line = 'smooth 1' },
        @{ Pattern = '^\s*Alpha\s+bit(?:\s+.*)?$'; Line = 'Alpha bit 0' }
    )

    foreach ($setting in $settings) {
        $indices = @()
        for ($index = 0; $index -lt $lines.Count; $index++) {
            if ($lines[$index] -match $setting.Pattern) {
                $indices += $index
            }
        }
        if ($indices.Count -gt 1) {
            throw "'$Path' contains more than one setting matching '$($setting.Line)'; refusing to guess which value to change."
        }
        if ($indices.Count -eq 1) {
            $lines[$indices[0]] = $setting.Line
        }
        else {
            $lines.Add($setting.Line)
        }
    }

    $updatedText = [string]::Join($newline, $lines) + $newline
    Write-TextWithBackup -Path $Path -Content $updatedText -BackupDirectory $BackupDirectory
}

function Assert-ConfigDivSettings {
    param([string]$Path)

    $text = [System.IO.File]::ReadAllText($Path)
    $expectedSettings = @(
        '^\s*width\s+1280\s*$',
        '^\s*height\s+720\s*$',
        '^\s*smooth\s+1\s*$',
        '^\s*Alpha\s+bit\s+0\s*$'
    )
    foreach ($pattern in $expectedSettings) {
        if ([regex]::Matches($text, $pattern, [System.Text.RegularExpressions.RegexOptions]::Multiline -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase).Count -ne 1) {
            throw "configtool.exe did not save the expected game setting in '$Path' (pattern: $pattern)."
        }
    }
}

function Set-DgVoodooVSync {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "The dgVoodoo configuration file '$Path' does not exist."
    }

    $text = [System.IO.File]::ReadAllText($Path)
    if ($text.Contains([char]0)) {
        throw "'$Path' is not a readable text configuration file."
    }

    $lines = [regex]::Split($text, "\r\n|\n|\r")
    $directXSections = @()
    for ($index = 0; $index -lt $lines.Count; $index++) {
        if ($lines[$index] -match '^\s*\[\s*DirectX\s*\]\s*(?:[;#].*)?$') {
            $directXSections += $index
        }
    }
    if ($directXSections.Count -ne 1) {
        throw "'$Path' must contain exactly one [DirectX] section; refusing to guess which setting to change."
    }

    $directXStart = $directXSections[0]
    $directXEnd = $lines.Count
    for ($index = $directXStart + 1; $index -lt $lines.Count; $index++) {
        if ($lines[$index] -match '^\s*\[[^\]]+\]') {
            $directXEnd = $index
            break
        }
    }

    $settingIndices = @()
    for ($index = $directXStart + 1; $index -lt $directXEnd; $index++) {
        if ($lines[$index] -match '^\s*ForceVerticalSync\b') {
            $settingIndices += $index
        }
    }
    if ($settingIndices.Count -ne 1) {
        throw "'$Path' must contain exactly one ForceVerticalSync setting in [DirectX]; refusing to guess which value to change."
    }

    $settingIndex = $settingIndices[0]
    $settingMatch = [regex]::Match($lines[$settingIndex], '^(\s*ForceVerticalSync\s*=\s*)(true|false)(\s*(?:[;#].*)?)$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if (-not $settingMatch.Success) {
        throw "The ForceVerticalSync setting in [DirectX] is not a supported Boolean value in '$Path'."
    }
    if ($settingMatch.Groups[2].Value -ieq 'true') {
        return
    }

    $settingOffset = 0
    for ($index = 0; $index -lt $settingIndex; $index++) {
        $settingOffset += $lines[$index].Length
        if ($settingOffset -lt $text.Length) {
            if ($text.Substring($settingOffset).StartsWith("`r`n")) {
                $settingOffset += 2
            }
            elseif ($text.Substring($settingOffset).StartsWith("`r") -or $text.Substring($settingOffset).StartsWith("`n")) {
                $settingOffset++
            }
        }
    }
    $valueOffset = $settingOffset + $settingMatch.Groups[1].Length
    $updatedText = $text.Substring(0, $valueOffset) + 'true' + $text.Substring($valueOffset + $settingMatch.Groups[2].Length)
    $encoding = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $updatedText, $encoding)
}

function Expand-DgVoodooArchive {
    param(
        [string]$ArchivePath,
        [string]$Destination
    )

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = $null
    try {
        $archive = [System.IO.Compression.ZipFile]::OpenRead($ArchivePath)
        $entries = @($archive.Entries | Where-Object { -not [string]::IsNullOrEmpty($_.Name) } | ForEach-Object {
            [pscustomobject]@{
                Entry = $_
                Path = $_.FullName.Replace('\', '/').TrimStart('./')
            }
        })
        $controlPanel = $entries | Where-Object { $_.Path -ieq 'dgVoodooCpl.exe' } | Select-Object -First 1
        $configuration = $entries | Where-Object { $_.Path -ieq 'dgVoodoo.conf' } | Select-Object -First 1
        $x86Entries = @($entries | Where-Object { $_.Path -match '^MS/x86/[^/]+$' })
        $requiredDllNames = @('ddraw.dll', 'd3dimm.dll')
        $availableDllNames = @($x86Entries | ForEach-Object { $_.Entry.Name.ToLowerInvariant() })

        if ($null -eq $controlPanel -or $null -eq $configuration -or $x86Entries.Count -eq 0 -or
            @($requiredDllNames | Where-Object { $availableDllNames -notcontains $_ }).Count -gt 0) {
            throw 'The dgVoodoo archive is missing dgVoodooCpl.exe, dgVoodoo.conf, or required 32-bit DirectX files.'
        }

        New-Item -ItemType Directory -Path $Destination -Force | Out-Null
        $payload = @($controlPanel, $configuration) + $x86Entries
        $payloadNames = @{}
        foreach ($payloadEntry in $payload) {
            $entry = $payloadEntry.Entry
            $fileName = [System.IO.Path]::GetFileName($entry.FullName)
            if ($payloadNames.ContainsKey($fileName.ToLowerInvariant())) {
                throw "The dgVoodoo archive contains multiple payload files named '$fileName'."
            }
            $payloadNames[$fileName.ToLowerInvariant()] = $true
            $target = Join-Path $Destination $fileName
            $inputStream = $entry.Open()
            $outputStream = [System.IO.File]::Create($target)
            try {
                $inputStream.CopyTo($outputStream)
            }
            finally {
                $outputStream.Dispose()
                $inputStream.Dispose()
            }
        }
        Set-DgVoodooVSync -Path (Join-Path $Destination 'dgVoodoo.conf')
    }
    catch {
        throw "Could not validate or extract the dgVoodoo archive: $($_.Exception.Message)"
    }
    finally {
        if ($null -ne $archive) {
            $archive.Dispose()
        }
    }
}

function Set-CompatibilitySettings {
    param(
        [string]$ExecutablePath,
        [string]$BackupDirectory
    )

    $machinePath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
    $userPath = 'HKCU:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
    $previousValues = @()

    foreach ($registryPath in @($machinePath, $userPath)) {
        if (Test-Path -LiteralPath $registryPath) {
            $key = Get-Item -LiteralPath $registryPath
            if ($key.GetValueNames() -contains $ExecutablePath) {
                $previousValues += [pscustomobject]@{
                    Path = $registryPath
                    Name = $ExecutablePath
                    Value = $key.GetValue($ExecutablePath)
                }
            }
        }
    }

    if ($previousValues.Count -gt 0) {
        $jsonPath = Join-Path $BackupDirectory 'compatibility-registry.json'
        $previousValues | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $jsonPath -Encoding UTF8
    }

    New-Item -Path $machinePath -Force | Out-Null
    New-ItemProperty -LiteralPath $machinePath -Name $ExecutablePath -Value '~ DISABLEDXMAXIMIZEDWINDOWEDMODE RUNASADMIN' -PropertyType String -Force | Out-Null

    if (Test-Path -LiteralPath $userPath) {
        $userKey = Get-Item -LiteralPath $userPath
        if ($userKey.GetValueNames() -contains $ExecutablePath) {
            Remove-ItemProperty -LiteralPath $userPath -Name $ExecutablePath -Force
        }
    }
}

function New-LauncherContent {
    param([int]$ProcessorCount = [Environment]::ProcessorCount)

    if ($ProcessorCount -gt 1) {
        return "@echo off`r`ncd /d `"%~dp0`"`r`nstart `"`" /affinity 2 div.exe`r`n"
    }

    return "@echo off`r`ncd /d `"%~dp0`"`r`nstart `"`" div.exe`r`n"
}

function Get-ConfigToolElements {
    param($Window)

    return @($Window.FindAll(
        [System.Windows.Automation.TreeScope]::Descendants,
        [System.Windows.Automation.Condition]::TrueCondition
    ))
}

function Get-ConfigToolName {
    param($Element)

    $names = @($Element.Current.Name)
    if ($null -ne $Element.Current.LabeledBy) {
        $names += $Element.Current.LabeledBy.Current.Name
    }
    return [string]::Join(' ', $names)
}

function Find-ConfigToolControl {
    param(
        [object[]]$Elements,
        [System.Windows.Automation.ControlType]$ControlType,
        [string]$NamePattern,
        [string]$Description
    )

    $matches = @($Elements | Where-Object {
        $_.Current.ControlType -eq $ControlType -and (Get-ConfigToolName -Element $_) -match $NamePattern
    })
    if ($matches.Count -ne 1) {
        throw "Could not identify exactly one $Description in configtool.exe. This game configuration tool may not be compatible with automation; no completion will be reported."
    }
    return $matches[0]
}

function Set-ConfigToolToggle {
    param(
        $Element,
        [bool]$Enabled
    )

    $pattern = $Element.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern)
    $isEnabled = $pattern.Current.ToggleState -eq [System.Windows.Automation.ToggleState]::On
    if ($isEnabled -ne $Enabled) {
        $pattern.Toggle()
    }
    if (($pattern.Current.ToggleState -eq [System.Windows.Automation.ToggleState]::On) -ne $Enabled) {
        throw "Could not set configtool.exe option '$($Element.Current.Name)'."
    }
}

function Invoke-ConfigToolSetup {
    param([string]$Path)

    Add-Type -AssemblyName UIAutomationClient
    Add-Type -AssemblyName UIAutomationTypes

    $configToolPath = Join-Path $Path 'configtool.exe'
    $process = Start-Process -FilePath $configToolPath -WorkingDirectory $Path -PassThru
    $window = $null
    for ($attempt = 0; $attempt -lt 100; $attempt++) {
        Start-Sleep -Milliseconds 200
        $process.Refresh()
        if ($process.HasExited) {
            throw 'configtool.exe closed before its settings could be automated.'
        }
        $condition = New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::ProcessIdProperty,
            $process.Id
        )
        $window = [System.Windows.Automation.AutomationElement]::RootElement.FindFirst(
            [System.Windows.Automation.TreeScope]::Children,
            $condition
        )
        if ($null -ne $window) {
            break
        }
    }
    if ($null -eq $window) {
        throw 'configtool.exe did not expose a window that can be automated.'
    }

    $elements = Get-ConfigToolElements -Window $window
    $renderer = Find-ConfigToolControl -Elements $elements -ControlType ([System.Windows.Automation.ControlType]::RadioButton) -NamePattern '(?i)^\s*direct\s*3d\s*$' -Description 'Direct3D renderer option'
    $rendererPattern = $renderer.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
    if (-not $rendererPattern.Current.IsSelected) {
        $rendererPattern.Select()
    }
    if (-not $rendererPattern.Current.IsSelected) {
        throw 'configtool.exe did not select the Direct3D renderer option.'
    }

    $resolutionCombos = @($elements | Where-Object {
        $_.Current.ControlType -eq [System.Windows.Automation.ControlType]::ComboBox -and
        (Get-ConfigToolName -Element $_) -match '(?i)resolution|display'
    })
    if ($resolutionCombos.Count -ne 1) {
        throw 'Could not identify the resolution selector in configtool.exe; refusing to guess.'
    }
    $expandPattern = $resolutionCombos[0].GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
    $expandPattern.Expand()
    Start-Sleep -Milliseconds 250
    $elements = Get-ConfigToolElements -Window $window
    $resolution = Find-ConfigToolControl -Elements $elements -ControlType ([System.Windows.Automation.ControlType]::ListItem) -NamePattern '^\s*1280\s*[x×]\s*720\s*$' -Description '1280 x 720 resolution option'
    $resolutionPattern = $resolution.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
    $resolutionPattern.Select()
    if (-not $resolutionPattern.Current.IsSelected) {
        throw 'configtool.exe did not select the 1280 x 720 resolution.'
    }

    $elements = Get-ConfigToolElements -Window $window
    $smoothness = Find-ConfigToolControl -Elements $elements -ControlType ([System.Windows.Automation.ControlType]::CheckBox) -NamePattern '(?i)smooth' -Description 'Smoothness checkbox'
    $alphaBit = Find-ConfigToolControl -Elements $elements -ControlType ([System.Windows.Automation.ControlType]::CheckBox) -NamePattern '(?i)alpha\s*bit' -Description 'AlphaBit checkbox'
    Set-ConfigToolToggle -Element $smoothness -Enabled $true
    Set-ConfigToolToggle -Element $alphaBit -Enabled $false

    $applyButton = Find-ConfigToolControl -Elements $elements -ControlType ([System.Windows.Automation.ControlType]::Button) -NamePattern '(?i)apply\s*(?:and|&)\s*close' -Description 'Apply and Close button'
    $applyButton.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    Start-Sleep -Milliseconds 500
    Assert-ConfigDivSettings -Path (Join-Path $Path 'config.div')
}

function Invoke-Setup {
    param([string]$Path)

    $resolvedPath = (Resolve-Path -LiteralPath $Path).Path
    Assert-GameInstallation -Path $resolvedPath

    if (-not (Test-IsAdministrator)) {
        $scriptPath = $PSCommandPath
        $argumentLine = '-NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $scriptPath
        $elevatedProcess = Start-Process -FilePath 'powershell.exe' -ArgumentList $argumentLine -Verb RunAs -Wait -PassThru
        exit $elevatedProcess.ExitCode
    }

    $temporaryDirectory = Join-Path ([System.IO.Path]::GetTempPath()) ('divine-divinity-setup-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $temporaryDirectory | Out-Null
    try {
        $archivePath = Join-Path $temporaryDirectory 'dgVoodoo2_87_6.zip'
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri 'https://github.com/dege-diosg/dgVoodoo2/releases/download/2.87.6/dgVoodoo2_87_6.zip' -OutFile $archivePath -UseBasicParsing
        $stagingDirectory = Join-Path $temporaryDirectory 'payload'
        Expand-DgVoodooArchive -ArchivePath $archivePath -Destination $stagingDirectory

        $backupDirectory = New-SetupBackupDirectory -Path $resolvedPath
        foreach ($payloadFile in Get-ChildItem -LiteralPath $stagingDirectory -File) {
            Copy-FileWithBackup -Source $payloadFile.FullName -Destination (Join-Path $resolvedPath $payloadFile.Name) -BackupDirectory $backupDirectory
        }

        Set-ConfigDivSettings -Path (Join-Path $resolvedPath 'config.div') -BackupDirectory $backupDirectory
        Set-CompatibilitySettings -ExecutablePath (Join-Path $resolvedPath 'div.exe') -BackupDirectory $backupDirectory
        $launcherContent = New-LauncherContent
        Write-TextWithBackup -Path (Join-Path $resolvedPath 'DD.cmd') -Content $launcherContent -BackupDirectory $backupDirectory

        Invoke-ConfigToolSetup -Path $resolvedPath
        Write-Host 'Setup completed. If configtool.exe launched the game, close it and use DD.cmd for future launches.'
        Write-Host "Backups of replaced files and compatibility values are in '$backupDirectory'."
        Write-Host 'Force vSync is enabled in dgVoodooCpl.exe > DirectX > Miscellaneous. To change optional scaling, use DirectX > Resolution.'
    }
    finally {
        if (Test-Path -LiteralPath $temporaryDirectory) {
            Remove-Item -LiteralPath $temporaryDirectory -Recurse -Force
        }
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    Invoke-Setup -Path $GameDirectory
}