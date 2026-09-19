#Requires -Version 5.1
Set-StrictMode -Version Latest

function Get-WinAutomateRepoRoot {
    <#
    .SYNOPSIS
        Resolves the repository root from the installed WinAutomate.Common module path.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    # modules/WinAutomate.Common -> repo root
    return (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
}

function ConvertTo-ByteSize {
    <#
    .SYNOPSIS
        Converts a byte count into a human-readable size string.
    .PARAMETER Bytes
        Number of bytes. Null or negative values return N/A.
    .PARAMETER Precision
        Decimal places for units larger than bytes. Default is 2.
    .EXAMPLE
        ConvertTo-ByteSize -Bytes 1048576
        1.00 MB
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
        [AllowNull()]
        [Nullable[int64]]$Bytes,

        [Parameter()]
        [ValidateRange(0, 4)]
        [int]$Precision = 2
    )

    process {
        if ($null -eq $Bytes -or $Bytes -lt 0) {
            return 'N/A'
        }

        $units = @('B', 'KB', 'MB', 'GB', 'TB', 'PB')
        $value = [double]$Bytes
        $unitIndex = 0

        while ($value -ge 1024 -and $unitIndex -lt ($units.Count - 1)) {
            $value = $value / 1024
            $unitIndex++
        }

        if ($unitIndex -eq 0) {
            return ('{0} {1}' -f $Bytes, $units[$unitIndex])
        }

        $formatted = $value.ToString("N$Precision", [System.Globalization.CultureInfo]::InvariantCulture)
        return ('{0} {1}' -f $formatted, $units[$unitIndex])
    }
}

function Test-ElevatedSession {
    <#
    .SYNOPSIS
        Returns $true when the current process is running as a Windows administrator.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    catch {
        return $false
    }
}

function Write-WinAutomateLog {
    <#
    .SYNOPSIS
        Writes a timestamped log line to the host and optionally to a file.
    .PARAMETER Message
        Log message text.
    .PARAMETER Level
        Severity: INFO, WARN, ERROR, or DEBUG.
    .PARAMETER LogPath
        Optional file path. Parent directories are created if missing.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,

        [Parameter()]
        [ValidateSet('INFO', 'WARN', 'ERROR', 'DEBUG')]
        [string]$Level = 'INFO',

        [Parameter()]
        [string]$LogPath
    )

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = '[{0}] [{1}] {2}' -f $timestamp, $Level, $Message

    switch ($Level) {
        'WARN' { Write-Warning $Message }
        'ERROR' { Write-Error $Message -ErrorAction Continue }
        'DEBUG' { Write-Verbose $line }
        default { Write-Information $line -InformationAction Continue }
    }

    if ($LogPath) {
        $directory = Split-Path -Parent $LogPath
        if ($directory -and -not (Test-Path -LiteralPath $directory)) {
            New-Item -ItemType Directory -Path $directory -Force | Out-Null
        }
        Add-Content -Path $LogPath -Value $line -Encoding UTF8
    }
}

function Get-WinAutomateConfig {
    <#
    .SYNOPSIS
        Loads repository config from settings.json, falling back to settings.example.json.
    .PARAMETER Path
        Explicit config file path. When omitted, the repo config folder is used.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [string]$Path
    )

    if (-not $Path) {
        $configDir = Join-Path (Get-WinAutomateRepoRoot) 'config'
        $localPath = Join-Path $configDir 'settings.json'
        $examplePath = Join-Path $configDir 'settings.example.json'

        if (Test-Path -LiteralPath $localPath) {
            $Path = $localPath
        }
        else {
            $Path = $examplePath
        }
    }

    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Config file not found: $Path"
    }

    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    return ($raw | ConvertFrom-Json)
}

function Export-WinAutomateReport {
    <#
    .SYNOPSIS
        Writes objects to CSV, JSON, or HTML based on the output path extension.
    .PARAMETER InputObject
        Objects to export. Accepts pipeline input.
    .PARAMETER Path
        Destination file path. Parent directories are created if missing.
    .PARAMETER Format
        Optional override. Inferred from the file extension when omitted.
    #>
    [CmdletBinding()]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
        [object]$InputObject,

        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter()]
        [ValidateSet('Csv', 'Json', 'Html')]
        [string]$Format
    )

    begin {
        $items = New-Object System.Collections.Generic.List[object]

        if (-not $Format) {
            $extension = [System.IO.Path]::GetExtension($Path).TrimStart('.').ToLowerInvariant()
            switch ($extension) {
                'csv' { $Format = 'Csv' }
                'html' { $Format = 'Html' }
                default { $Format = 'Json' }
            }
        }
    }

    process {
        if ($null -ne $InputObject) {
            [void]$items.Add($InputObject)
        }
    }

    end {
        $directory = Split-Path -Parent $Path
        if ($directory -and -not (Test-Path -LiteralPath $directory)) {
            New-Item -ItemType Directory -Path $directory -Force | Out-Null
        }

        switch ($Format) {
            'Csv' {
                $items | Export-Csv -Path $Path -NoTypeInformation -Encoding UTF8
            }
            'Html' {
                $generated = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
                $items |
                    ConvertTo-Html -Title 'WinAutomate Report' -PreContent "<h1>WinAutomate Report</h1><p>Generated $generated</p>" |
                    Set-Content -Path $Path -Encoding UTF8
            }
            default {
                $items | ConvertTo-Json -Depth 8 | Set-Content -Path $Path -Encoding UTF8
            }
        }

        return (Get-Item -LiteralPath $Path)
    }
}

function Show-WinAutomateGui {
    <#
    .SYNOPSIS
        Displays a simple Windows Forms launcher for the repository actions.
    #>
    [CmdletBinding()]
    param()

    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing

    $repoRoot = Get-WinAutomateRepoRoot
    $scriptsDir = Join-Path $repoRoot 'scripts'

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'windows-automate'
    $form.Size = New-Object System.Drawing.Size(470, 280)
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedSingle'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false

    $label = New-Object System.Windows.Forms.Label
    $label.Location = New-Object System.Drawing.Point(20, 20)
    $label.Size = New-Object System.Drawing.Size(180, 20)
    $label.Text = 'Select an action:'
    $form.Controls.Add($label)

    $actionCombo = New-Object System.Windows.Forms.ComboBox
    $actionCombo.Location = New-Object System.Drawing.Point(20, 45)
    $actionCombo.Size = New-Object System.Drawing.Size(220, 24)
    $actionCombo.DropDownStyle = 'DropDownList'
    $actionCombo.Items.AddRange(@('Inventory', 'Disk report', 'Temp cleanup'))
    $actionCombo.SelectedIndex = 0
    $form.Controls.Add($actionCombo)

    $outputLabel = New-Object System.Windows.Forms.Label
    $outputLabel.Location = New-Object System.Drawing.Point(20, 90)
    $outputLabel.Size = New-Object System.Drawing.Size(200, 20)
    $outputLabel.Text = 'Optional output path:'
    $form.Controls.Add($outputLabel)

    $outputText = New-Object System.Windows.Forms.TextBox
    $outputText.Location = New-Object System.Drawing.Point(20, 115)
    $outputText.Size = New-Object System.Drawing.Size(300, 24)
    $outputText.Text = ''
    $form.Controls.Add($outputText)

    $buttonRun = New-Object System.Windows.Forms.Button
    $buttonRun.Location = New-Object System.Drawing.Point(20, 160)
    $buttonRun.Size = New-Object System.Drawing.Size(110, 30)
    $buttonRun.Text = 'Run'
    $buttonRun.Add_Click({
        $selection = $actionCombo.SelectedItem
        $scriptPath = $null
        $scriptParams = @{}

        if ($outputText.Text) {
            $scriptParams['OutputPath'] = $outputText.Text
        }

        switch ($selection) {
            'Inventory' {
                $scriptPath = Join-Path $scriptsDir 'Get-MachineInventory.ps1'
            }
            'Disk report' {
                $scriptPath = Join-Path $scriptsDir 'Get-DiskSpaceReport.ps1'
            }
            'Temp cleanup' {
                $scriptPath = Join-Path $scriptsDir 'Clear-TempFiles.ps1'
            }
        }

        if ($scriptPath) {
            & $scriptPath @scriptParams
        }
    })
    $form.Controls.Add($buttonRun)

    $buttonOutput = New-Object System.Windows.Forms.Button
    $buttonOutput.Location = New-Object System.Drawing.Point(145, 160)
    $buttonOutput.Size = New-Object System.Drawing.Size(120, 30)
    $buttonOutput.Text = 'Open output folder'
    $buttonOutput.Add_Click({
        $outputDir = Join-Path $repoRoot 'output'
        if (-not (Test-Path -LiteralPath $outputDir)) {
            New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
        }
        Start-Process $outputDir
    })
    $form.Controls.Add($buttonOutput)

    $buttonClose = New-Object System.Windows.Forms.Button
    $buttonClose.Location = New-Object System.Drawing.Point(280, 160)
    $buttonClose.Size = New-Object System.Drawing.Size(90, 30)
    $buttonClose.Text = 'Close'
    $buttonClose.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $form.Controls.Add($buttonClose)

    $form.AcceptButton = $buttonRun
    $form.CancelButton = $buttonClose

    [void]$form.ShowDialog()
    return $form
}

Export-ModuleMember -Function @(
    'ConvertTo-ByteSize',
    'Export-WinAutomateReport',
    'Get-WinAutomateConfig',
    'Get-WinAutomateRepoRoot',
    'Show-WinAutomateGui',
    'Test-ElevatedSession',
    'Write-WinAutomateLog'
)
