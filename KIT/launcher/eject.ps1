# The last step of Safe eject. The menu copies this file to the PC's temp folder and starts it there.
# It waits for the menu to close, checks that nothing uses the stick, ejects it, and deletes itself.
param([string]$Letter, [int]$MenuId)
$Letter = "$Letter".ToUpper()
$Host.UI.RawUI.WindowTitle = 'Ejecting the USB kit'
try {
    if ($Letter -notmatch '^[A-Z]$' -or "${Letter}:" -eq $env:SystemDrive) { throw 'That is not a USB stick.' }
    Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices; using Microsoft.Win32.SafeHandles;
public static class KitEject {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern SafeFileHandle CreateFile(string n, uint a, uint s, IntPtr p, uint d, uint f, IntPtr t);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool DeviceIoControl(SafeFileHandle h, uint c, IntPtr i, int il, IntPtr o, int ol, out int r, IntPtr v);
    // 0 = ejected, 1 = in use, 2 = could not eject
    public static int Go(string letter) {
        using (var h = CreateFile(@"\\.\" + letter + ":", 0xC0000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero)) {
            if (h.IsInvalid) return 2;
            int r;
            if (!DeviceIoControl(h, 0x00090018, IntPtr.Zero, 0, IntPtr.Zero, 0, out r, IntPtr.Zero)) return 1;   // lock: fails while any file is open
            if (!DeviceIoControl(h, 0x00090020, IntPtr.Zero, 0, IntPtr.Zero, 0, out r, IntPtr.Zero)) return 2;   // dismount
            return DeviceIoControl(h, 0x002D4808, IntPtr.Zero, 0, IntPtr.Zero, 0, out r, IntPtr.Zero) ? 0 : 2;   // eject
        }
    }
}
'@
    Write-Host "`n  Waiting for the menu to close..."
    try { Wait-Process -Id $MenuId -Timeout 40 -ErrorAction Stop } catch { }
    $result = 1
    for ($i = 0; $i -lt 20 -and $result -eq 1; $i++) { $result = [KitEject]::Go($Letter); if ($result -eq 1) { Start-Sleep -Milliseconds 700 } }
    if ($result -eq 0) { Write-Host "`n  You can take the stick out now." -ForegroundColor Green }
    elseif ($result -eq 1) { Write-Host "`n  Something still uses drive ${Letter}: so it was not ejected.`n  Close open files and folders on it, then use Eject in Windows." -ForegroundColor Yellow }
    else { Write-Host "`n  Windows would not eject it from here. Use the Eject icon near the clock." -ForegroundColor Yellow }
} catch { Write-Host "`n  $($_.Exception.Message)" -ForegroundColor Yellow }
Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue
Write-Host '  This window closes in 15 seconds.'
Start-Sleep -Seconds 15
