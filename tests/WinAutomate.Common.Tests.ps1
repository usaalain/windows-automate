#Requires -Version 5.1
# These tests target Pester 5. Run:  .\tests\Invoke-Tests.ps1
# If Pester is missing, that wrapper prints the Install-Module command and exits.

BeforeAll {
    $manifest = Join-Path (Join-Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'modules') 'WinAutomate.Common') 'WinAutomate.Common.psd1'
    Import-Module $manifest -Force
}

Describe 'ConvertTo-ByteSize' {
    It 'formats a byte count without a decimal' {
        ConvertTo-ByteSize -Bytes 512 | Should -Be '512 B'
    }

    It 'formats kibibytes with two decimal places' {
        ConvertTo-ByteSize -Bytes 2048 | Should -Be '2.00 KB'
    }

    It 'formats mebibytes' {
        ConvertTo-ByteSize -Bytes 1048576 | Should -Be '1.00 MB'
    }

    It 'formats gibibytes' {
        ConvertTo-ByteSize -Bytes 1073741824 | Should -Be '1.00 GB'
    }

    It 'returns N/A for null input' {
        ConvertTo-ByteSize -Bytes $null | Should -Be 'N/A'
    }

    It 'returns N/A for negative input' {
        ConvertTo-ByteSize -Bytes -1 | Should -Be 'N/A'
    }
}

Describe 'Get-WinAutomateRepoRoot' {
    It 'resolves the repository root from the module directory' {
        $root = Get-WinAutomateRepoRoot
        $root | Should -Be (Split-Path $PSScriptRoot -Parent)
        (Join-Path $root 'config') | Should -Exist
    }
}

Describe 'Get-WinAutomateConfig' {
    It 'loads the example config when no local settings.json exists' {
        $config = Get-WinAutomateConfig
        $config.diskSpace.warningPercentFree | Should -Be 15
        $config.tempCleanup.olderThanDays | Should -Be 7
    }

    It 'loads an explicit config file path' {
        $example = Join-Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'config') 'settings.example.json'
        $config = Get-WinAutomateConfig -Path $example
        $config.defaultOutputDirectory | Should -Be 'output'
    }

    It 'throws when the requested config path does not exist' {
        $missing = Join-Path ([System.IO.Path]::GetTempPath()) ([System.Guid]::NewGuid().ToString() + '.json')
        { Get-WinAutomateConfig -Path $missing } | Should -Throw
    }
}

Describe 'Write-WinAutomateLog' {
    It 'creates the log directory and writes a message to the file' {
        $tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('winautomate-log-' + [System.Guid]::NewGuid())
        $logPath = Join-Path $tempRoot 'nested\app.log'

        Write-WinAutomateLog -Message 'hello from log test' -Level INFO -LogPath $logPath

        $logPath | Should -Exist
        (Get-Content -LiteralPath $logPath -Raw) | Should -Match 'hello from log test'

        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Describe 'Export-WinAutomateReport' {
    BeforeEach {
        $script:tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('winautomate-report-' + [System.Guid]::NewGuid())
        New-Item -ItemType Directory -Path $script:tempRoot -Force | Out-Null
    }

    AfterEach {
        if (Test-Path -LiteralPath $script:tempRoot) {
            Remove-Item -LiteralPath $script:tempRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'exports CSV using the extension when no format is supplied' {
        $reportPath = Join-Path $script:tempRoot 'summary.csv'
        $items = @(
            [pscustomobject]@{ Name = 'alpha'; Value = 10 },
            [pscustomobject]@{ Name = 'beta'; Value = 20 }
        )

        $exported = $items | Export-WinAutomateReport -Path $reportPath

        $exported.FullName | Should -Be $reportPath
        $reportPath | Should -Exist
        (Get-Content -LiteralPath $reportPath -Raw) | Should -Match 'Name.*Value'
    }

    It 'exports JSON when the format is explicit' {
        $reportPath = Join-Path $script:tempRoot 'summary.json'
        $items = @([pscustomobject]@{ Name = 'gamma'; Value = 30 })

        $items | Export-WinAutomateReport -Path $reportPath -Format Json | Out-Null

        $reportPath | Should -Exist
        (Get-Content -LiteralPath $reportPath -Raw) | Should -Match '"Name"'
        (Get-Content -LiteralPath $reportPath -Raw) | Should -Match 'gamma'
    }

    It 'exports HTML for html files' {
        $reportPath = Join-Path $script:tempRoot 'summary.html'
        $items = @([pscustomobject]@{ Name = 'delta'; Value = 40 })

        $items | Export-WinAutomateReport -Path $reportPath -Format Html | Out-Null

        $reportPath | Should -Exist
        (Get-Content -LiteralPath $reportPath -Raw) | Should -Match '<html'
        (Get-Content -LiteralPath $reportPath -Raw) | Should -Match 'delta'
    }
}

Describe 'Show-WinAutomateGui' {
    It 'is exported from the module' {
        Get-Command Show-WinAutomateGui -ErrorAction Stop | Should -Not -BeNullOrEmpty
    }
}

Describe 'Test-ElevatedSession' {
    It 'returns a boolean' {
        Test-ElevatedSession | Should -BeOfType [bool]
    }
}

Describe 'Starter scripts' {
    BeforeAll {
        $script:scriptDir = Join-Path (Split-Path $PSScriptRoot -Parent) 'scripts'
        $script:scripts = @(Get-ChildItem -LiteralPath $script:scriptDir -Filter *.ps1)
    }

    It 'includes at least three runnable scripts' {
        $script:scripts.Count | Should -BeGreaterOrEqual 3
    }

    It '<Name> has comment-based help with a synopsis' -TestCases @(
        @{ Name = 'Get-MachineInventory.ps1' }
        @{ Name = 'Get-DiskSpaceReport.ps1' }
        @{ Name = 'Clear-TempFiles.ps1' }
    ) {
        param($Name)
        $path = Join-Path $script:scriptDir $Name
        $help = Get-Help $path -ErrorAction Stop
        $help.Synopsis | Should -Not -BeNullOrEmpty
        $help.Synopsis | Should -Not -Match 'not found'
    }
}
