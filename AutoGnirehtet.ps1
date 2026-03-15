# === AutoGnirehtet.ps1 ===
$GnirehtetPath = "C:\Users\manus\vpn"
$ADBPath       = "C:\Users\manus\adb\platform-tools\adb.exe"
$ApkPath       = "$GnirehtetPath\gnirehtet.apk"
$ExePath       = "$GnirehtetPath\gnirehtet.exe"

@($ADBPath,$ApkPath,$ExePath) | ForEach-Object { if(!(Test-Path $_)){Write-Error "Missing $_"; pause; exit} }

$currentlyRunning = $false
$gnirehtetProcess = $null

function Test-VpnActive {
    # Check if gnirehtet VPN interface is up on the phone
    $vpnCheck = & $ADBPath shell "ip route show table 0" 2>$null
    return ($vpnCheck -match "tun0|gnirehtet")
}

function Uninstall-Gnirehtet {
    Write-Host "Uninstalling Gnirehtet APK..." -ForegroundColor Yellow
    & $ADBPath shell pm uninstall com.genymobile.gnirehtet 2>$null
    Write-Host "Uninstalled." -ForegroundColor Red
}

Write-Host "Gnirehtet Auto-Reconnect Monitor Started`n" -ForegroundColor Green

while ($true) {
    $devices = & $ADBPath devices | Where-Object { $_ -match 'device$' -and $_ -notmatch 'unauthorized|offline' }

    if ($devices -and -not $currentlyRunning) {
        Write-Host "$(Get-Date -Format HH:mm:ss) - Phone connected -> Starting Gnirehtet..." -ForegroundColor Cyan

        if (-not (& $ADBPath shell pm list packages com.genymobile.gnirehtet 2>$null)) {
            Write-Host "Installing APK..."
            & $ADBPath install -r "$ApkPath"
        }

        Get-Process -Name gnirehtet -ErrorAction SilentlyContinue | Stop-Process -Force

        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $ExePath
        $psi.Arguments = "run"
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardInput = $true
        $psi.WindowStyle = "Hidden"
        $gnirehtetProcess = [System.Diagnostics.Process]::Start($psi)
        $gnirehtetProcess.StandardInput.Close()

        Start-Sleep -Seconds 3

        & $ADBPath shell am start -a android.intent.action.VIEW -d "gnirehtet://start" com.genymobile.gnirehtet >$null 2>&1
        Start-Sleep -Seconds 2
        & $ADBPath shell input tap 540 1780 >$null 2>&1

        # Wait a moment then verify VPN actually came up
        Start-Sleep -Seconds 3

        if (Test-VpnActive) {
            Write-Host "Gnirehtet VPN is ACTIVE - perfect!" -ForegroundColor Green
            $currentlyRunning = $true
        } else {
            # VPN dialog was likely cancelled
            Write-Host ""
            Write-Host "VPN tunnel NOT detected - user may have cancelled the dialog." -ForegroundColor Red

            if ($gnirehtetProcess -and !$gnirehtetProcess.HasExited) { $gnirehtetProcess.Kill() }
            Get-Process -Name gnirehtet -ErrorAction SilentlyContinue | Stop-Process -Force

            $confirm = Read-Host "Uninstall Gnirehtet APK from phone? (y/n)"
            if ($confirm -eq 'y') {
                Uninstall-Gnirehtet
            } else {
                Write-Host "Skipped uninstall. Will retry on next connection." -ForegroundColor Gray
            }

            $currentlyRunning = $false
        }
    }
    elseif (-not $devices -and $currentlyRunning) {
        Write-Host "$(Get-Date -Format HH:mm:ss) - Phone disconnected -> Stopping Gnirehtet" -ForegroundColor Yellow
        if ($gnirehtetProcess -and !$gnirehtetProcess.HasExited) { $gnirehtetProcess.Kill() }
        Get-Process -Name gnirehtet -ErrorAction SilentlyContinue | Stop-Process -Force
        $currentlyRunning = $false
    }
    else {
        Write-Host -NoNewline "."
    }

    Start-Sleep -Seconds 3
}