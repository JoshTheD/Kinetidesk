param(
    [Parameter(Mandatory = $true)]
    [long]$Hwnd
)

# Attaches an Electron BrowserWindow HWND to Windows' WorkerW desktop layer
# (behind desktop icons) using pure Win32 P/Invoke — no native C++ addons needed.
$code = @"
using System;
using System.Runtime.InteropServices;

public static class KinetiDeskWin32 {
    public delegate bool EnumWindowsProc(IntPtr hwnd, IntPtr lParam);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern IntPtr FindWindow(string lpClassName, string lpWindowName);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern IntPtr FindWindowEx(IntPtr parentHandle, IntPtr childAfter, string lclassName, string windowTitle);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam, uint fuFlags, uint uTimeout, out IntPtr lpdwResult);

    [DllImport("user32.dll")]
    public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern IntPtr SetParent(IntPtr hWndChild, IntPtr hWndNewParent);

    public static bool AttachToDesktop(long rawHwnd) {
        IntPtr progman = FindWindow("Progman", null);
        if (progman == IntPtr.Zero) return false;

        IntPtr result;
        // Spawn WorkerW behind desktop icons
        SendMessageTimeout(progman, 0x052C, IntPtr.Zero, IntPtr.Zero, 0x0000, 1000, out result);

        IntPtr workerw = IntPtr.Zero;
        EnumWindows((tophandle, topparam) => {
            IntPtr p = FindWindowEx(tophandle, IntPtr.Zero, "SHELLDLL_DefView", null);
            if (p != IntPtr.Zero) {
                workerw = FindWindowEx(IntPtr.Zero, tophandle, "WorkerW", null);
            }
            return true;
        }, IntPtr.Zero);

        if (workerw == IntPtr.Zero) return false;
        IntPtr target = new IntPtr(rawHwnd);
        SetParent(target, workerw);
        return true;
    }
}
"@

try {
    Add-Type -TypeDefinition $code -ErrorAction Stop
    $ok = [KinetiDeskWin32]::AttachToDesktop($Hwnd)
    if ($ok) {
        Write-Output "ATTACHED_WORKERW"
    } else {
        Write-Output "FALLBACK_DESKTOP"
    }
} catch {
    Write-Output "FALLBACK_ERROR"
}
