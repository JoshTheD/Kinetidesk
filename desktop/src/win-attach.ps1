param(
    [Parameter(Mandatory = $true)]
    [long]$Hwnd,
    [Parameter(Mandatory = $false)]
    [int]$X = 0,
    [Parameter(Mandatory = $false)]
    [int]$Y = 0,
    [Parameter(Mandatory = $false)]
    [int]$Width = 0,
    [Parameter(Mandatory = $false)]
    [int]$Height = 0
)

# Attaches an Electron BrowserWindow HWND cleanly behind Windows desktop icons
# on BOTH Windows 10 / Windows 11 <=23H2 (sibling WorkerW) AND Windows 11 24H2/25H2
# (child WorkerW inside Progman), with Per-Monitor DPI Aware V2, ScreenToClient
# coordinate conversion, WS_CHILD / WS_EX_TOOLWINDOW / WS_EX_NOACTIVATE style fixup,
# and SetWindowPos z-order placement strictly below SHELLDLL_DefView.
$code = @"
using System;
using System.Runtime.InteropServices;

public static class KinetiDeskWin32 {
    public delegate bool EnumWindowsProc(IntPtr hwnd, IntPtr lParam);

    [StructLayout(LayoutKind.Sequential)]
    public struct POINT {
        public int X;
        public int Y;
    }

    const int GWL_STYLE = -16;
    const int GWL_EXSTYLE = -20;

    const long WS_CHILD = 0x40000000L;
    const long WS_VISIBLE = 0x10000000L;
    const long WS_POPUP = 0x80000000L;
    const long WS_CAPTION = 0x00C00000L;
    const long WS_THICKFRAME = 0x00040000L;
    const long WS_BORDER = 0x00800000L;
    const long WS_MINIMIZEBOX = 0x00020000L;
    const long WS_MAXIMIZEBOX = 0x00010000L;

    const long WS_EX_APPWINDOW = 0x00040000L;
    const long WS_EX_TOOLWINDOW = 0x00000080L;
    const long WS_EX_NOACTIVATE = 0x08000000L;

    const uint SWP_NOACTIVATE = 0x0010;
    const uint SWP_FRAMECHANGED = 0x0020;
    const uint SWP_SHOWWINDOW = 0x0040;
    const uint SMTO_NORMAL = 0x0000;

    [DllImport("user32.dll")]
    private static extern bool SetProcessDpiAwarenessContext(IntPtr value);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr FindWindow(string lpClassName, string lpWindowName);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr FindWindowEx(IntPtr parentHandle, IntPtr childAfter, string lclassName, string windowTitle);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam, uint fuFlags, uint uTimeout, out IntPtr lpdwResult);

    [DllImport("user32.dll")]
    private static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr SetParent(IntPtr hWndChild, IntPtr hWndNewParent);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);

    [DllImport("user32.dll")]
    private static extern bool ScreenToClient(IntPtr hWnd, ref POINT lpPoint);

    [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW", SetLastError = true)]
    private static extern IntPtr GetWindowLongPtr64(IntPtr hWnd, int nIndex);

    [DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW", SetLastError = true)]
    private static extern IntPtr SetWindowLongPtr64(IntPtr hWnd, int nIndex, IntPtr dwNewLong);

    [DllImport("user32.dll", EntryPoint = "GetWindowLongW", SetLastError = true)]
    private static extern int GetWindowLong32(IntPtr hWnd, int nIndex);

    [DllImport("user32.dll", EntryPoint = "SetWindowLongW", SetLastError = true)]
    private static extern int SetWindowLong32(IntPtr hWnd, int nIndex, int dwNewLong);

    private static long GetStyle(IntPtr hWnd, int idx) {
        if (IntPtr.Size == 8) return GetWindowLongPtr64(hWnd, idx).ToInt64();
        return GetWindowLong32(hWnd, idx);
    }

    private static void SetStyle(IntPtr hWnd, int idx, long value) {
        if (IntPtr.Size == 8) SetWindowLongPtr64(hWnd, idx, new IntPtr(value));
        else SetWindowLong32(hWnd, idx, unchecked((int)value));
    }

    public static string AttachToDesktop(long rawHwnd, int x, int y, int w, int h) {
        try {
            // DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 = -4
            SetProcessDpiAwarenessContext(new IntPtr(-4));
        } catch {}

        IntPtr progman = FindWindow("Progman", null);
        if (progman == IntPtr.Zero) return "FALLBACK_NO_PROGMAN";

        IntPtr result;
        // Ask Progman to split/spawn the WorkerW wallpaper layer (0xD, 0x1 works on Win10 & Win11)
        SendMessageTimeout(progman, 0x052C, new IntPtr(0xD), new IntPtr(0x1), SMTO_NORMAL, 1500, out result);
        SendMessageTimeout(progman, 0x052C, IntPtr.Zero, IntPtr.Zero, SMTO_NORMAL, 1000, out result);

        IntPtr target = new IntPtr(rawHwnd);
        IntPtr parent = IntPtr.Zero;
        IntPtr insertAfter = IntPtr.Zero; // HWND_TOP = 0
        string mode = "FALLBACK_DESKTOP";

        // 1) Try classic Win10 / Win11 <=23H2 sibling WorkerW behind the WorkerW holding SHELLDLL_DefView
        IntPtr siblingWorkerW = IntPtr.Zero;
        EnumWindows((tophandle, topparam) => {
            IntPtr p = FindWindowEx(tophandle, IntPtr.Zero, "SHELLDLL_DefView", null);
            if (p != IntPtr.Zero) {
                siblingWorkerW = FindWindowEx(IntPtr.Zero, tophandle, "WorkerW", null);
            }
            return true;
        }, IntPtr.Zero);

        if (siblingWorkerW != IntPtr.Zero) {
            parent = siblingWorkerW;
            insertAfter = IntPtr.Zero;
            mode = "ATTACHED_WORKERW";
        } else {
            // 2) Windows 11 24H2 / 25H2: SHELLDLL_DefView & WorkerW are children inside Progman
            IntPtr progmanDefView = FindWindowEx(progman, IntPtr.Zero, "SHELLDLL_DefView", null);
            IntPtr progmanWorkerW = FindWindowEx(progman, IntPtr.Zero, "WorkerW", null);
            if (progmanDefView != IntPtr.Zero) {
                // Parenting to Progman with hWndInsertAfter = SHELLDLL_DefView guarantees we stay
                // strictly behind desktop icons and above the static wallpaper WorkerW.
                parent = progman;
                insertAfter = progmanDefView;
                mode = progmanWorkerW != IntPtr.Zero ? "ATTACHED_WIN11_PROGMAN_WORKERW" : "ATTACHED_WIN11_PROGMAN";
            } else if (progmanWorkerW != IntPtr.Zero) {
                parent = progmanWorkerW;
                insertAfter = IntPtr.Zero;
                mode = "ATTACHED_PROGMAN_CHILD_WORKERW";
            }
        }

        if (parent == IntPtr.Zero) return "FALLBACK_DESKTOP";

        // Strip popup/frame/appwindow styles and configure as non-activating tool child window
        long style = GetStyle(target, GWL_STYLE);
        style &= ~(WS_POPUP | WS_CAPTION | WS_THICKFRAME | WS_BORDER | WS_MINIMIZEBOX | WS_MAXIMIZEBOX);
        style |= (WS_CHILD | WS_VISIBLE);
        SetStyle(target, GWL_STYLE, style);

        long exStyle = GetStyle(target, GWL_EXSTYLE);
        exStyle &= ~WS_EX_APPWINDOW;
        exStyle |= (WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE);
        SetStyle(target, GWL_EXSTYLE, exStyle);

        SetParent(target, parent);

        if (w > 0 && h > 0) {
            POINT pt = new POINT { X = x, Y = y };
            ScreenToClient(parent, ref pt);
            SetWindowPos(target, insertAfter, pt.X, pt.Y, w, h, SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_SHOWWINDOW);
        } else {
            SetWindowPos(target, insertAfter, 0, 0, 0, 0, SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_SHOWWINDOW | 0x0001 | 0x0002);
        }

        return mode;
    }
}
"@

try {
    Add-Type -TypeDefinition $code -ErrorAction Stop
    $status = [KinetiDeskWin32]::AttachToDesktop($Hwnd, $X, $Y, $Width, $Height)
    Write-Output $status
} catch {
    Write-Output ("FALLBACK_ERROR:" + $_.Exception.Message)
}
