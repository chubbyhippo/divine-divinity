. (Join-Path (Split-Path $PSScriptRoot -Parent) 'Setup-DivineDivinity.ps1')

Describe 'Divine Divinity setup helpers' {
    Context 'game installation validation' {
        It 'rejects a folder with missing game files' {
            $gamePath = Join-Path $TestDrive 'missing-game'
            New-Item -ItemType Directory -Path $gamePath | Out-Null

            { Assert-GameInstallation -Path $gamePath } | Should Throw
        }
    }

    Context 'config.div updates' {
        It 'sets the documented resolution, Smoothness and AlphaBit values' {
            $gamePath = Join-Path $TestDrive 'config-game'
            New-Item -ItemType Directory -Path $gamePath | Out-Null
            $configPath = Join-Path $gamePath 'config.div'
            $backupPath = Join-Path $gamePath 'backups'
            New-Item -ItemType Directory -Path $backupPath | Out-Null
            [System.IO.File]::WriteAllText($configPath, "width 800`r`nheight 600`r`nsmooth 0`r`nAlpha bit 1`r`n")

            Set-ConfigDivSettings -Path $configPath -BackupDirectory $backupPath

            $result = [System.IO.File]::ReadAllText($configPath)
            $result | Should Match '(?m)^width 1280\r?$'
            $result | Should Match '(?m)^height 720\r?$'
            $result | Should Match '(?m)^smooth 1\r?$'
            $result | Should Match '(?m)^Alpha bit 0\r?$'
            { Assert-ConfigDivSettings -Path $configPath } | Should Not Throw
        }

        It 'keeps one original backup and makes repeated runs idempotent' {
            $gamePath = Join-Path $TestDrive 'repeat-game'
            New-Item -ItemType Directory -Path $gamePath | Out-Null
            $configPath = Join-Path $gamePath 'config.div'
            $backupPath = Join-Path $gamePath 'backups'
            New-Item -ItemType Directory -Path $backupPath | Out-Null
            $original = "width 800`nheight 600`nsmooth 0`nAlpha bit 1`n"
            [System.IO.File]::WriteAllText($configPath, $original)

            Set-ConfigDivSettings -Path $configPath -BackupDirectory $backupPath
            Set-ConfigDivSettings -Path $configPath -BackupDirectory $backupPath

            [System.IO.File]::ReadAllText((Join-Path $backupPath 'config.div')) | Should Be $original
            (Get-ChildItem -LiteralPath $backupPath -File).Count | Should Be 1
        }

        It 'rejects duplicate settings instead of choosing one silently' {
            $gamePath = Join-Path $TestDrive 'duplicate-game'
            New-Item -ItemType Directory -Path $gamePath | Out-Null
            $configPath = Join-Path $gamePath 'config.div'
            [System.IO.File]::WriteAllText($configPath, "width 800`nwidth 1024`nheight 600`n")

            { Set-ConfigDivSettings -Path $configPath -BackupDirectory $gamePath } | Should Throw
        }
    }

    Context 'dgVoodoo payload handling' {
        It 'enables Force vSync in DirectX without changing other settings' {
            $configPath = Join-Path $TestDrive 'dgVoodoo.conf'
            $original = "[DirectX]`r`nForceVerticalSync = false`nFastVideoMemoryAccess = false`r`n`r`n[Glide]`nForceVerticalSync = false`r`n"
            [System.IO.File]::WriteAllText($configPath, $original)

            Set-DgVoodooVSync -Path $configPath
            $updated = [System.IO.File]::ReadAllText($configPath)

            $updated | Should Be "[DirectX]`r`nForceVerticalSync = true`nFastVideoMemoryAccess = false`r`n`r`n[Glide]`nForceVerticalSync = false`r`n"
            $updated | Should Match '(?m)^ForceVerticalSync = true\r?$'
            $updated | Should Match '(?m)^FastVideoMemoryAccess = false\r?$'
            [regex]::Matches($updated, '(?m)^ForceVerticalSync = false\r?$').Count | Should Be 1
            [regex]::Matches($updated, '(?m)^ForceVerticalSync = true\r?$').Count | Should Be 1

            Set-DgVoodooVSync -Path $configPath
            [System.IO.File]::ReadAllText($configPath) | Should Be $updated
        }

        It 'rejects missing or ambiguous DirectX vSync settings' {
            $configPath = Join-Path $TestDrive 'invalid-dgVoodoo.conf'
            [System.IO.File]::WriteAllText($configPath, "[DirectX]`nFastVideoMemoryAccess = false`n")
            { Set-DgVoodooVSync -Path $configPath } | Should Throw

            [System.IO.File]::WriteAllText($configPath, "[DirectX]`nForceVerticalSync = false`n[DirectX]`nForceVerticalSync = false`n")
            { Set-DgVoodooVSync -Path $configPath } | Should Throw

            [System.IO.File]::WriteAllText($configPath, "[DirectX]`nForceVerticalSync = false`nForceVerticalSync = false`n")
            { Set-DgVoodooVSync -Path $configPath } | Should Throw
        }

        It 'rejects a malformed or binary dgVoodoo configuration' {
            $configPath = Join-Path $TestDrive 'malformed-dgVoodoo.conf'
            [System.IO.File]::WriteAllText($configPath, "[DirectX]`nForceVerticalSync = maybe`n")
            { Set-DgVoodooVSync -Path $configPath } | Should Throw

            [System.IO.File]::WriteAllText($configPath, "[DirectX]`nForceVerticalSync = false`n`0")
            { Set-DgVoodooVSync -Path $configPath } | Should Throw
        }

        It 'rejects an invalid archive without installing files' {
            $archivePath = Join-Path $TestDrive 'invalid.zip'
            $destination = Join-Path $TestDrive 'payload'
            [System.IO.File]::WriteAllText($archivePath, 'not a zip')

            { Expand-DgVoodooArchive -ArchivePath $archivePath -Destination $destination } | Should Throw
            (Test-Path -LiteralPath $destination) | Should Be $false
        }

        It 'extracts the required control files and every 32-bit file' {
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $sourcePath = Join-Path $TestDrive 'archive-source'
            $x86Path = Join-Path $sourcePath 'MS\x86'
            $destination = Join-Path $TestDrive 'valid-payload'
            $archivePath = Join-Path $TestDrive 'valid.zip'
            New-Item -ItemType Directory -Path $x86Path -Force | Out-Null
            [System.IO.File]::WriteAllText((Join-Path $sourcePath 'dgVoodooCpl.exe'), 'control panel')
            [System.IO.File]::WriteAllText((Join-Path $sourcePath 'dgVoodoo.conf'), "[DirectX]`nForceVerticalSync = false`nFastVideoMemoryAccess = false`n[Glide]`nForceVerticalSync = false`n")
            [System.IO.File]::WriteAllText((Join-Path $x86Path 'DDraw.dll'), 'ddraw')
            [System.IO.File]::WriteAllText((Join-Path $x86Path 'D3DImm.dll'), 'd3dimm')
            [System.IO.File]::WriteAllText((Join-Path $x86Path 'D3D8.dll'), 'd3d8')
            [System.IO.Compression.ZipFile]::CreateFromDirectory($sourcePath, $archivePath)

            Expand-DgVoodooArchive -ArchivePath $archivePath -Destination $destination

            (Get-ChildItem -LiteralPath $destination -File).Count | Should Be 5
            [System.IO.File]::ReadAllText((Join-Path $destination 'D3D8.dll')) | Should Be 'd3d8'
            $configuration = [System.IO.File]::ReadAllText((Join-Path $destination 'dgVoodoo.conf'))
            [regex]::Matches($configuration, '(?m)^ForceVerticalSync = true$').Count | Should Be 1
            [regex]::Matches($configuration, '(?m)^ForceVerticalSync = false$').Count | Should Be 1
        }

        It 'backs up replaced files and preserves the backup on repeated installation' {
            $gamePath = Join-Path $TestDrive 'install-game'
            $payloadPath = Join-Path $TestDrive 'payload-files'
            $backupPath = Join-Path $gamePath 'backups'
            New-Item -ItemType Directory -Path $gamePath | Out-Null
            New-Item -ItemType Directory -Path $payloadPath | Out-Null
            New-Item -ItemType Directory -Path $backupPath | Out-Null
            $destination = Join-Path $gamePath 'ddraw.dll'
            $payload = Join-Path $payloadPath 'ddraw.dll'
            [System.IO.File]::WriteAllText($destination, 'existing wrapper')
            [System.IO.File]::WriteAllText($payload, 'dgVoodoo wrapper')

            Copy-FileWithBackup -Source $payload -Destination $destination -BackupDirectory $backupPath
            Copy-FileWithBackup -Source $payload -Destination $destination -BackupDirectory $backupPath

            [System.IO.File]::ReadAllText((Join-Path $backupPath 'ddraw.dll')) | Should Be 'existing wrapper'
            [System.IO.File]::ReadAllText($destination) | Should Be 'dgVoodoo wrapper'
            (Get-ChildItem -LiteralPath $backupPath -File).Count | Should Be 1
        }

        It 'backs up the installed dgVoodoo configuration before enabling vSync' {
            $gamePath = Join-Path $TestDrive 'config-install-game'
            $payloadPath = Join-Path $TestDrive 'config-payload'
            $backupPath = Join-Path $gamePath 'backups'
            New-Item -ItemType Directory -Path $gamePath | Out-Null
            New-Item -ItemType Directory -Path $payloadPath | Out-Null
            New-Item -ItemType Directory -Path $backupPath | Out-Null
            $destination = Join-Path $gamePath 'dgVoodoo.conf'
            $payload = Join-Path $payloadPath 'dgVoodoo.conf'
            [System.IO.File]::WriteAllText($destination, '[DirectX]' + "`nForceVerticalSync = false`n")
            [System.IO.File]::WriteAllText($payload, '[DirectX]' + "`nForceVerticalSync = true`n")

            Copy-FileWithBackup -Source $payload -Destination $destination -BackupDirectory $backupPath
            Copy-FileWithBackup -Source $payload -Destination $destination -BackupDirectory $backupPath

            [System.IO.File]::ReadAllText((Join-Path $backupPath 'dgVoodoo.conf')) | Should Be "[DirectX]`nForceVerticalSync = false`n"
            [System.IO.File]::ReadAllText($destination) | Should Be "[DirectX]`nForceVerticalSync = true`n"
            (Get-ChildItem -LiteralPath $backupPath -File).Count | Should Be 1
        }
    }

    Context 'launcher content' {
        It 'uses the affinity mask when more than one processor is available' {
            (New-LauncherContent -ProcessorCount 4) | Should Match '(?m)^start "" /affinity 2 div\.exe\r?$'
        }

        It 'omits an invalid affinity mask on a single-processor system' {
            (New-LauncherContent -ProcessorCount 1) | Should Not Match '/affinity'
        }
    }
}