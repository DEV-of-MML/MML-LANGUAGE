# --- MML_Executor_Full_WithFileOps.ps1 ---

Add-Type -AssemblyName System.Windows.Forms

$variables = @{}
$commands = @("help","exit","reset-var","reset-console","opfl","p","mkd","wr","aw","rd","del","rmd")

function Run-MMLLine($line) {
    if ([string]::IsNullOrWhiteSpace($line)) { return }

    # Þ?rhl?ri atla
    if ($line.TrimStart().StartsWith("#") -or $line.TrimStart().StartsWith("**") -or $line.TrimStart().StartsWith("*")) { return }

    # --- Assignment: type name=value ---
    if ($line -match '^(it|st|bl|fl|ls|unv)\s+(\w+)(?:=(.+))?$') {
        $type = $matches[1]
        $name = $matches[2]
        $value = if ($matches[3]) { $matches[3].Trim() } else { $null }

        switch ($type) {
            "it" {
                if ($value -match '^-?\d+$') { $variables[$name] = [int]$value }
                else { Write-Host "[ERROR] Wrong type for it (expected int)" -ForegroundColor Red }
            }
            "st" {
                if (($value.StartsWith('"') -and $value.EndsWith('"')) -or ($value.StartsWith("'") -and $value.EndsWith("'"))) {
                    $variables[$name] = $value.Substring(1, $value.Length - 2)
                } else { Write-Host "[ERROR] Wrong type for st (expected string in quotes)" -ForegroundColor Red }
            }
            "bl" {
                if ($value -match '^(true|false)$') { $variables[$name] = [bool]::Parse($value) }
                else { Write-Host "[ERROR] Wrong type for bl (expected true/false)" -ForegroundColor Red }
            }
            "fl" {
                if ($value -match '^-?\d+(\.\d+)?$') { $variables[$name] = [double]$value }
                else { Write-Host "[ERROR] Wrong type for fl (expected float)" -ForegroundColor Red }
            }
            "ls" {
                if ($value -match '^\[.*\]$') {
                    try { $variables[$name] = ($value.Trim('[',']') -split ',' | ForEach-Object { $_.Trim() }) }
                    catch { Write-Host "[ERROR] Wrong type for ls (expected [item1,item2,...])" -ForegroundColor Red }
                } else { Write-Host "[ERROR] Wrong type for ls (expected [item1,item2,...])" -ForegroundColor Red }
            }
            "unv" { $variables[$name] = $value } # universal tip
        }
        return
    }

    # --- Print ---
    if ($line -match '^p\s+(.+)$') {
        $target = $matches[1].Trim()
        if (($target.StartsWith('"') -and $target.EndsWith('"'))) {
            Write-Host $target.Substring(1, $target.Length - 2)
        }
        elseif ($variables.ContainsKey($target)) {
            if ($null -eq $variables[$target]) { Write-Host "undefined" }
            else {
                $val = $variables[$target]
                if ($val -is [System.Array]) { Write-Host ($val -join ' ') }
                else { Write-Host $val }
            }
        } else { Write-Host "[ERROR] Variable '$target' not found" -ForegroundColor Red }
        return
    }

    # --- Control Structures ---
    if ($line -match '^(f|w|wd|r|ifr)\s+(.+)\.$') {
        $type = $matches[1]
        $body = $matches[2].Trim()

        switch ($type) {
            "f" { # simple if
                $parts = $body -split ';'
                $condition = $parts[0].Trim()
                $commands = $parts[1..($parts.Length-1)] | ForEach-Object { $_.Trim() }
                if (Invoke-MMLCondition $condition) {
                    foreach ($cmd in $commands) { Run-MMLLine $cmd }
                }
            }
            "w" { # while
                $parts = $body -split ';'
                $condition = $parts[0].Trim()
                $commands = $parts[1..($parts.Length-1)] | ForEach-Object { $_.Trim() }
                while (Invoke-MMLCondition $condition) {
                    foreach ($cmd in $commands) { Run-MMLLine $cmd }
                }
            }
            "wd" { # while-do
                $parts = $body -split ';'
                $condition = $parts[0].Trim()
                $commands = $parts[1..($parts.Length-1)] | ForEach-Object { $_.Trim() }
                do {
                    foreach ($cmd in $commands) { Run-MMLLine $cmd }
                } while (Invoke-MMLCondition $condition)
            }
            "r" { # for loop
                $forParts = $body -split '\.'
                $initCond = $forParts[0].Trim().Split(';')
                $init = $initCond[0].Trim()
                $condition = $initCond[1].Trim()
                $iteration = $initCond[2].Trim()
                $commands = $forParts[1..($forParts.Length-1)] | ForEach-Object { $_.Trim() }

                Run-MMLLine $init
                while (Invoke-MMLCondition $condition) {
                    foreach ($cmd in $commands) { Run-MMLLine $cmd }
                    Run-MMLLine $iteration
                }
            }
            "ifr" { # if-else
                $parts = $body -split ';'
                $condition = $parts[0].Trim()
                $commands = $parts[1..($parts.Length-1)] | ForEach-Object { $_.Trim() }
                if (Invoke-MMLCondition $condition) {
                    foreach ($cmd in $commands) { Run-MMLLine $cmd }
                }
            }
        }
        return
    }

    # --- File/Directory Commands ---
    if ($line -match '^(mkd|wr|aw|rd|del|rmd)\s+.+$') {
        Run-MMLFileCmd $line
        return
    }

    # --- Commands ---
    switch ($line.ToLower()) {
        "reset-var" { $variables.Clear(); return }
        "reset-console" { Clear-Host; return }
        "exit" { exit }
        "help" {
            Write-Host "Available Commands:"
            $commands | ForEach-Object { Write-Host " - $_" }
            return
        }
        "opfl" { Open-MMLFileDialog; return }
        default { Write-Host "[ERROR] Unknown command or keyword '$line'" -ForegroundColor Red }
    }
}

# --- Helper to evaluate conditions ---
function Invoke-MMLCondition($cond) {
    foreach ($v in $variables.Keys) {
        $cond = $cond -replace "\b$v\b", "`$variables['$v']"
    }
    try { return Invoke-Expression $cond }
    catch { return $false }
}

# --- File/Directory Operations ---
function Run-MMLFileCmd($cmdLine) {
    $cmdLine = $cmdLine.Trim()
    
    if ($cmdLine -match '^mkd\s+"(.+)"$') {
        $path = $matches[1]
        if (-not (Test-Path $path)) { New-Item -ItemType Directory -Path $path | Out-Null; Write-Host "Directory created: $path" }
        else { Write-Host "Directory already exists: $path" }
        return
    }
    if ($cmdLine -match '^wr\s+"(.+?)";\s*"(.*)"$') {
        $file = $matches[1]; $text = $matches[2]; $dir = Split-Path $file
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
        Set-Content -Path $file -Value $text; Write-Host "File written: $file"
        return
    }
    if ($cmdLine -match '^aw\s+"(.+?)";\s*"(.*)"$') {
        $file = $matches[1]; $text = $matches[2]; $dir = Split-Path $file
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
        Add-Content -Path $file -Value $text; Write-Host "Appended to file: $file"
        return
    }
    if ($cmdLine -match '^rd\s+"(.+)"$') {
        $file = $matches[1]
        if (Test-Path $file) { Get-Content $file | ForEach-Object { Write-Host $_ } }
        else { Write-Host "[ERROR] File not found: $file" -ForegroundColor Red }
        return
    }
    if ($cmdLine -match '^del\s+"(.+)"$') {
        $file = $matches[1]
        if (Test-Path $file) { Remove-Item $file; Write-Host "File deleted: $file" }
        else { Write-Host "[ERROR] File not found: $file" -ForegroundColor Red }
        return
    }
    if ($cmdLine -match '^rmd\s+"(.+)"$') {
        $dir = $matches[1]
        if (Test-Path $dir) { Remove-Item -Path $dir -Recurse -Force; Write-Host "Directory deleted: $dir" }
        else { Write-Host "[ERROR] Directory not found: $dir" -ForegroundColor Red }
        return
    }
}

# --- Open File Dialog ---
function Open-MMLFileDialog {
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    $ofd.Filter = "MML files (*.mml)|*.mml|All files (*.*)|*.*"
    $ofd.Multiselect = $false
    if ($ofd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $filePath = $ofd.FileName
        Write-Host "Selected file: $filePath"
        Get-Content $filePath | ForEach-Object { Run-MMLLine $_ }
    }
}

# --- Main Loop ---
while ($true) {
    $line = Read-Host "input >"
    Run-MMLLine $line
}
