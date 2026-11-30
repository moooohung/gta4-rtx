@echo off
setlocal enabledelayedexpansion

:: Check for admin rights - relaunch with UAC prompt
net session >nul 2>&1
if %errorLevel% neq 0 (
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b 0
)

cd /d "%~dp0"

echo ============================================================================
echo  GTA IV RTX Remix - Hybrid CPU P-Core Only Affinity Launcher
echo  Detects P-cores via Windows GetSystemCpuSetInformation (EfficiencyClass)
echo  and isolates GTAIV.exe and NvRemixBridge.exe onto separate P-cores only.
echo ============================================================================
echo.

tasklist /fi "imagename eq GTAIV.exe" 2>nul | find /i "GTAIV.exe" >nul
if %errorlevel% neq 0 (
    echo Starting GTAIV.exe...
    start "" "GTAIV.exe"
) else (
    echo GTAIV.exe is already running. Skipping launch...
)

echo Detecting P-core topology...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $q=[char]34; $cs='using System; using System.Collections.Generic; using System.Runtime.InteropServices; public static class CpuSet { [StructLayout(LayoutKind.Sequential)] struct Info { public uint Size; public uint Type; public uint Id; public ushort Group; public byte LP; public byte Core; public byte Llc; public byte Numa; public byte Eff; public byte Flags; public byte Res; public ushort Res2; public ulong Tag; } [DllImport('+$q+'kernel32.dll'+$q+')] static extern bool GetSystemCpuSetInformation(IntPtr buf, uint len, out uint retLen, IntPtr proc, uint flags); public static List<int[]> Get() { uint sz = 0; GetSystemCpuSetInformation(IntPtr.Zero, 0, out sz, IntPtr.Zero, 0); var list = new List<int[]>(); if (sz == 0) return list; IntPtr mem = Marshal.AllocHGlobal((int)sz); try { if (!GetSystemCpuSetInformation(mem, sz, out sz, IntPtr.Zero, 0)) return list; int off = 0; while (off < sz) { var item = Marshal.PtrToStructure<Info>(IntPtr.Add(mem, off)); if (item.Type == 0 && item.Group == 0 && item.LP < 64) list.Add(new int[]{item.LP, item.Eff}); off += (int)item.Size; } } finally { Marshal.FreeHGlobal(mem); } return list; } }'; Add-Type -TypeDefinition $cs; $cpus = [CpuSet]::Get(); if ($cpus.Count -lt 2) { throw 'Failed to query CPU sets' }; $maxEff = ($cpus | ForEach-Object { $_[1] } | Measure-Object -Maximum).Maximum; $pLps = @($cpus | Where-Object { $_[1] -eq $maxEff } | ForEach-Object { $_[0] } | Sort-Object -Unique); if ($pLps.Count -lt 2) { $pLps = @($cpus | ForEach-Object { $_[0] } | Sort-Object -Unique) }; $gtaCount = [Math]::Min(8, [Math]::Max(1, [int][Math]::Floor($pLps.Count / 2))); $gtaLps = $pLps[0..($gtaCount - 1)]; $nvLps = $pLps[$gtaCount..($pLps.Count - 1)]; [uint64]$gtaU64 = 0; foreach ($b in $gtaLps) { $gtaU64 = $gtaU64 -bor ([uint64]1 -shl $b) }; [uint64]$nvU64 = 0; foreach ($b in $nvLps) { $nvU64 = $nvU64 -bor ([uint64]1 -shl $b) }; $gtaMask = [BitConverter]::ToInt64([BitConverter]::GetBytes($gtaU64), 0); $nvMask = [BitConverter]::ToInt64([BitConverter]::GetBytes($nvU64), 0); Write-Output ($gtaMask.ToString()+' '+$nvMask.ToString()+' '+$gtaU64.ToString('X')+' '+$nvU64.ToString('X')+' '+$pLps.Count.ToString()+' '+$cpus.Count.ToString())" > "%TEMP%\gta4_pcore_masks.txt"

if %errorlevel% neq 0 (
    echo Failed to detect CPU topology.
    if exist "%TEMP%\gta4_pcore_masks.txt" del "%TEMP%\gta4_pcore_masks.txt" >nul 2>&1
    timeout /t 5
    exit /b 1
)

set /p maskLine=<"%TEMP%\gta4_pcore_masks.txt"
del "%TEMP%\gta4_pcore_masks.txt" >nul 2>&1
for /f "tokens=1-6" %%a in ("%maskLine%") do (
    set "gtaMask=%%a"
    set "nvMask=%%b"
    set "gtaHex=%%c"
    set "nvHex=%%d"
    set "pCount=%%e"
    set "totCount=%%f"
)

echo Detected %pCount% P-core logical processors out of %totCount% total.
echo   GTAIV.exe         mask: 0x%gtaHex%
echo   NvRemixBridge.exe mask: 0x%nvHex%
echo.

echo Waiting for GTAIV.exe and NvRemixBridge.exe...
set /a maxWait=60
set /a waitCount=0

:waitloop
tasklist /fi "imagename eq GTAIV.exe" 2>nul | find /i "GTAIV.exe" >nul
set "GTAIVFound=!errorlevel!"
tasklist /fi "imagename eq NvRemixBridge.exe" 2>nul | find /i "NvRemixBridge.exe" >nul
set "NvRemixFound=!errorlevel!"

if !GTAIVFound! equ 0 if !NvRemixFound! equ 0 goto :setaffinity

set /a waitCount+=1
if !waitCount! geq !maxWait! (
    echo Timeout waiting for GTAIV.exe and NvRemixBridge.exe.
    timeout /t 5
    exit /b 1
)
timeout /t 2 >nul
goto :waitloop

:setaffinity
echo Applying P-core masks and High priority...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; Get-Process -Name 'GTAIV' | ForEach-Object { $_.ProcessorAffinity = [IntPtr]([long](%gtaMask%)); $_.PriorityClass = 'High' }; Get-Process -Name 'NvRemixBridge' | ForEach-Object { $_.ProcessorAffinity = [IntPtr]([long](%nvMask%)); $_.PriorityClass = 'High' }; Get-Process -Name 'GTAIV','NvRemixBridge' | Select-Object ProcessName, Id, @{N='AffinityHex';E={'0x' + $_.ProcessorAffinity.ToInt64().ToString('X')}}, PriorityClass | Format-Table -AutoSize"

echo Done!
timeout /t 5
endlocal
exit /b 0
