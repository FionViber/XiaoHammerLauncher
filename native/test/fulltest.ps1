param(
    [string]$ExePath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'publish\XHLauncher.exe')
)

$ErrorActionPreference = 'Stop'

$publishDir = Split-Path -Parent (Resolve-Path -LiteralPath $ExePath)
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$testRoot = Join-Path $publishDir "_fulltest_$stamp"
New-Item -ItemType Directory -Force -Path $testRoot | Out-Null

$writerExe = Join-Path $testRoot 'Writer.exe'
Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Text;

public class XhlWriterProgram {
    public static void Main(string[] args) {
        if (args.Length < 1) return;
        string path = Path.GetFullPath(args[0]);
        string dir = Path.GetDirectoryName(path);
        if (!String.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
        StringBuilder text = new StringBuilder();
        for (int i = 1; i < args.Length; ++i) {
            if (i > 1) text.Append(" ");
            text.Append(args[i]);
        }
        text.Append("\r\ncwd=");
        text.Append(Directory.GetCurrentDirectory());
        File.WriteAllText(path, text.ToString(), Encoding.UTF8);
    }
}
'@ -OutputAssembly $writerExe -OutputType WindowsApplication

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public static class XhlWin32Test {
    public const int BM_CLICK = 0x00F5;
    public const int WM_CLOSE = 0x0010;
    public const int WM_SETTEXT = 0x000C;
    public const int WM_GETTEXT = 0x000D;
    public const int WM_GETTEXTLENGTH = 0x000E;
    public const int CB_GETCURSEL = 0x0147;
    public const int CB_GETCOUNT = 0x0146;
    public const int CB_GETLBTEXT = 0x0148;
    public const int CB_GETLBTEXTLEN = 0x0149;
    public const int CB_SETCURSEL = 0x014E;
    public const int CBN_SELCHANGE = 1;
    public const int LVM_GETITEMCOUNT = 0x1004;
    public const int SW_RESTORE = 9;
    public const int WM_COMMAND = 0x0111;

    public struct RECT {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    public struct POINT {
        public int X;
        public int Y;
    }

    private delegate bool EnumProc(IntPtr hwnd, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern bool EnumWindows(EnumProc callback, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern bool EnumChildWindows(IntPtr hwndParent, EnumProc callback, IntPtr lParam);

    [DllImport("user32.dll")]
    public static extern bool IsWindowVisible(IntPtr hwnd);

    [DllImport("user32.dll")]
    public static extern bool IsWindowEnabled(IntPtr hwnd);

    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint processId);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetClassName(IntPtr hwnd, StringBuilder className, int maxCount);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowTextLength(IntPtr hwnd);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowText(IntPtr hwnd, StringBuilder text, int maxCount);

    [DllImport("user32.dll")]
    public static extern IntPtr GetDlgItem(IntPtr hwnd, int id);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr hwnd, int msg, IntPtr wParam, string lParam);

    [DllImport("user32.dll")]
    private static extern IntPtr SendMessage(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr hwnd, int msg, IntPtr wParam, StringBuilder lParam);

    [DllImport("user32.dll")]
    public static extern bool PostMessage(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr hwnd, out RECT rect);

    [DllImport("user32.dll")]
    public static extern bool IsIconic(IntPtr hwnd);

    [DllImport("user32.dll")]
    public static extern bool ShowWindow(IntPtr hwnd, int nCmdShow);

    [DllImport("user32.dll")]
    public static extern bool GetClientRect(IntPtr hwnd, out RECT rect);

    [DllImport("user32.dll")]
    public static extern bool ClientToScreen(IntPtr hwnd, ref POINT point);

    public static string Text(IntPtr hwnd) {
        if (hwnd == IntPtr.Zero) return "";
        int len = SendMessage(hwnd, WM_GETTEXTLENGTH, IntPtr.Zero, IntPtr.Zero).ToInt32();
        if (len <= 0) len = GetWindowTextLength(hwnd);
        StringBuilder text = new StringBuilder(Math.Max(len + 1, 256));
        SendMessage(hwnd, WM_GETTEXT, (IntPtr)text.Capacity, text);
        if (text.Length == 0) GetWindowText(hwnd, text, text.Capacity);
        return text.ToString();
    }

    public static string ClassName(IntPtr hwnd) {
        if (hwnd == IntPtr.Zero) return "";
        StringBuilder className = new StringBuilder(256);
        GetClassName(hwnd, className, className.Capacity);
        return className.ToString();
    }

    public static IntPtr FindTopWindow(int processId, string className, string titleContains) {
        IntPtr found = IntPtr.Zero;
        EnumWindows(delegate(IntPtr hwnd, IntPtr lParam) {
            if (!IsWindowVisible(hwnd)) return true;
            uint pid;
            GetWindowThreadProcessId(hwnd, out pid);
            if (processId > 0 && pid != (uint)processId) return true;
            string actualClass = ClassName(hwnd);
            string title = Text(hwnd);
            if ((className == null || actualClass == className)
                && (titleContains == null || title.IndexOf(titleContains, StringComparison.Ordinal) >= 0)) {
                found = hwnd;
                return false;
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    public static IntPtr[] ChildWindows(IntPtr parent) {
        List<IntPtr> children = new List<IntPtr>();
        EnumChildWindows(parent, delegate(IntPtr hwnd, IntPtr lParam) {
            children.Add(hwnd);
            return true;
        }, IntPtr.Zero);
        return children.ToArray();
    }

    public static string[] ChildTexts(IntPtr parent) {
        List<string> texts = new List<string>();
        foreach (IntPtr child in ChildWindows(parent)) {
            string text = Text(child);
            if (!String.IsNullOrEmpty(text)) texts.Add(text);
        }
        return texts.ToArray();
    }

    public static void SetText(IntPtr hwnd, string text) {
        SendMessage(hwnd, WM_SETTEXT, IntPtr.Zero, text);
    }

    public static void Click(IntPtr hwnd) {
        SendMessage(hwnd, BM_CLICK, IntPtr.Zero, IntPtr.Zero);
    }

    public static void Close(IntPtr hwnd) {
        PostMessage(hwnd, WM_CLOSE, IntPtr.Zero, IntPtr.Zero);
    }

    public static int ListCount(IntPtr hwnd) {
        return (int)SendMessage(hwnd, LVM_GETITEMCOUNT, IntPtr.Zero, IntPtr.Zero);
    }

    public static string ComboSelectedText(IntPtr hwnd) {
        if (hwnd == IntPtr.Zero) return "";
        int selected = (int)SendMessage(hwnd, CB_GETCURSEL, IntPtr.Zero, IntPtr.Zero);
        if (selected < 0) return "";
        int len = (int)SendMessage(hwnd, CB_GETLBTEXTLEN, new IntPtr(selected), IntPtr.Zero);
        if (len < 0) return "";
        StringBuilder text = new StringBuilder(len + 1);
        SendMessage(hwnd, CB_GETLBTEXT, new IntPtr(selected), text);
        return text.ToString();
    }

    public static string[] ComboItems(IntPtr hwnd) {
        if (hwnd == IntPtr.Zero) return new string[0];
        int count = (int)SendMessage(hwnd, CB_GETCOUNT, IntPtr.Zero, IntPtr.Zero);
        if (count <= 0) return new string[0];
        List<string> items = new List<string>();
        for (int i = 0; i < count; ++i) {
            int len = (int)SendMessage(hwnd, CB_GETLBTEXTLEN, new IntPtr(i), IntPtr.Zero);
            if (len < 0) continue;
            StringBuilder text = new StringBuilder(len + 1);
            SendMessage(hwnd, CB_GETLBTEXT, new IntPtr(i), text);
            items.Add(text.ToString());
        }
        return items.ToArray();
    }

    public static bool SelectComboAndNotify(IntPtr parent, int id, int selected) {
        IntPtr combo = GetDlgItem(parent, id);
        if (parent == IntPtr.Zero || combo == IntPtr.Zero) return false;
        SendMessage(combo, CB_SETCURSEL, new IntPtr(selected), IntPtr.Zero);
        IntPtr wParam = new IntPtr(id | (CBN_SELCHANGE << 16));
        SendMessage(parent, WM_COMMAND, wParam, combo);
        return true;
    }

    public static int[] RectArray(IntPtr hwnd) {
        RECT rect;
        GetWindowRect(hwnd, out rect);
        return new int[] { rect.Left, rect.Top, rect.Right, rect.Bottom };
    }

    public static int[] ClientSize(IntPtr hwnd) {
        RECT rect;
        GetClientRect(hwnd, out rect);
        return new int[] { rect.Right - rect.Left, rect.Bottom - rect.Top };
    }

    public static int[] ClientOrigin(IntPtr hwnd) {
        POINT point = new POINT();
        ClientToScreen(hwnd, ref point);
        return new int[] { point.X, point.Y };
    }
}
'@

$script:Results = New-Object System.Collections.Generic.List[object]

function Add-Result {
    param([string]$Name, [bool]$Pass, [string]$Detail = '')
    $script:Results.Add([pscustomobject]@{ Name = $Name; Pass = $Pass; Detail = $Detail }) | Out-Null
    if ($Pass) {
        Write-Host "PASS $Name $Detail"
    } else {
        Write-Host "FAIL $Name $Detail"
    }
}

function Wait-For {
    param([scriptblock]$Probe, [int]$TimeoutMs = 5000)
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $TimeoutMs) {
        $value = & $Probe
        if ($null -ne $value) {
            if ($value -is [IntPtr]) {
                if ($value -ne [IntPtr]::Zero) { return $value }
            } elseif ($value -is [bool]) {
                if ($value) { return $value }
            } elseif ($value) {
                return $value
            }
        }
        Start-Sleep -Milliseconds 100
    }
    return [IntPtr]::Zero
}

function New-CaseDir {
    param([string]$Name)
    $dir = Join-Path $testRoot $Name
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    return $dir
}

function Copy-CaseExe {
    param([string]$CaseDir, [string]$Name)
    $target = Join-Path $CaseDir $Name
    Copy-Item -LiteralPath $ExePath -Destination $target -Force
    return $target
}

function Stop-CaseProcess {
    param($Process)
    if ($Process -and -not $Process.HasExited) {
        try { $Process.CloseMainWindow() | Out-Null } catch {}
        Start-Sleep -Milliseconds 300
        if (-not $Process.HasExited) {
            try { $Process.Kill() } catch {}
        }
    }
}

function Wait-CaseProcessExit {
    param($Process, [int]$TimeoutSeconds = 15)
    if (-not $Process -or $Process.HasExited) {
        return
    }
    try {
        Wait-Process -Id $Process.Id -Timeout $TimeoutSeconds -ErrorAction SilentlyContinue
    } catch {
    }
}

function Get-WindowTextSafe {
    param($Handle)
    if ($null -eq $Handle -or $Handle -eq [IntPtr]::Zero) { return '' }
    return [XhlWin32Test]::Text($Handle)
}

try {
    $oldEnvXHLM1V5 = $env:XHLM1V5
    $oldEnvXHLM2V2 = $env:XHLM2V2
    $oldEnvXHLM2V10 = $env:XHLM2V10
    $oldEnvXHLM2V12 = $env:XHLM2V12
    $env:XHLM1V5 = 'ENV_SHOULD_NOT_REPLACE'
    $env:XHLM2V2 = 'ENV_SHOULD_NOT_REPLACE'
    $env:XHLM2V10 = 'ENV_SHOULD_NOT_REPLACE_10'
    $env:XHLM2V12 = 'ENV_SHOULD_NOT_REPLACE_12'
    $zhOkText = (([char]0x786E).ToString() + ([char]0x5B9A).ToString())

    # 1. Missing INI should release a default Mode=0 config.
    $dir = New-CaseDir 'missing_ini'
    $exe = Copy-CaseExe $dir 'DefaultRelease.exe'
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    $ini = Join-Path $dir 'DefaultRelease.ini'
    Wait-For { if (Test-Path -LiteralPath $ini) { $true } else { $false } } 5000 | Out-Null
    $modeLine = if (Test-Path -LiteralPath $ini) { Select-String -LiteralPath $ini -Pattern '^Mode=' | Select-Object -First 1 } else { $null }
    $versionLine = if (Test-Path -LiteralPath $ini) { Select-String -LiteralPath $ini -Pattern '^Version=' | Select-Object -First 1 } else { $null }
    $publishVersionLine = Select-String -LiteralPath (Join-Path $publishDir 'XHLauncher.ini') -Pattern '^Version=' | Select-Object -First 1
    Add-Result 'Missing INI releases template' ([bool]$modeLine) ($modeLine.Line)
    Add-Result 'Released template default Mode=0' ($modeLine -and $modeLine.Line -eq 'Mode=0') ($modeLine.Line)
    Add-Result 'Released template version matches publish template' ($versionLine -and $publishVersionLine -and $versionLine.Line -eq $publishVersionLine.Line) ($(if ($versionLine) { $versionLine.Line } else { 'missing' }))
    $editor = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, 'XHLauncherGraphEditorWindow', $null) } 5000
    Add-Result 'Released template opens editor' ($editor -ne [IntPtr]::Zero) (Get-WindowTextSafe $editor)
    if ($editor -ne [IntPtr]::Zero) { [XhlWin32Test]::Close($editor) }
    Stop-CaseProcess $proc

    # 2. Empty and invalid numeric INI should show a read/config error instead of entering a mode.
    foreach ($case in @(
        @{ Name = 'empty_ini'; Exe = 'Empty.exe'; Content = '' },
        @{ Name = 'invalid_mode'; Exe = 'Invalid.exe'; Content = "[Launcher]`r`nTitle=InvalidTest`r`nVersion=1`r`nLanguage=zh-Hans`r`nMode=abc`r`n"; ExpectEnglish = $false },
        @{ Name = 'invalid_mode_en'; Exe = 'InvalidEn.exe'; Content = "[Launcher]`r`nTitle=InvalidEnTest`r`nVersion=1`r`nLanguage=en-US`r`nMode=abc`r`n"; ExpectEnglish = $true },
        @{ Name = 'invalid_language'; Exe = 'InvalidLanguage.exe'; Content = "[Launcher]`r`nTitle=InvalidLanguageTest`r`nVersion=1`r`nLanguage=zhcn`r`nMode=0`r`n"; ExpectEnglish = $true }
    )) {
        $dir = New-CaseDir $case.Name
        $exe = Copy-CaseExe $dir $case.Exe
        $iniName = [IO.Path]::GetFileNameWithoutExtension($case.Exe) + '.ini'
        Set-Content -LiteralPath (Join-Path $dir $iniName) -Value $case.Content -Encoding UTF8
        $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
        $dialog = Wait-For {
            $found = [XhlWin32Test]::FindTopWindow($proc.Id, '#32770', $null)
            if ($found -ne [IntPtr]::Zero) { $found } else { [XhlWin32Test]::FindTopWindow(0, '#32770', 'XHLauncher') }
        } 5000
        Add-Result "$($case.Name) shows error dialog" ($dialog -ne [IntPtr]::Zero) (Get-WindowTextSafe $dialog)
        $dialogTexts = if ($dialog -ne [IntPtr]::Zero) { [XhlWin32Test]::ChildTexts($dialog) -join ' | ' } else { '' }
        if ($case.ContainsKey('ExpectEnglish') -and $case.ExpectEnglish) {
            Add-Result "$($case.Name) uses English dialog button" ($dialogTexts -like '*OK*' -and $dialogTexts -notlike "*$zhOkText*") $dialogTexts
        } elseif ($case.ContainsKey('ExpectEnglish')) {
            Add-Result "$($case.Name) uses Chinese dialog button" ($dialogTexts -like "*$zhOkText*" -and $dialogTexts -notlike '*OK*') $dialogTexts
        }
        if ($dialog -ne [IntPtr]::Zero) {
            $ok = [XhlWin32Test]::GetDlgItem($dialog, 1)
            if ($ok -ne [IntPtr]::Zero) { [XhlWin32Test]::Click($ok) } else { [XhlWin32Test]::Close($dialog) }
        }
        Stop-CaseProcess $proc
    }

    $dir = New-CaseDir 'odd_utf16_ini'
    $exe = Copy-CaseExe $dir 'OddUtf16.exe'
    [byte[]]$badUtf16 = 0xFF, 0xFE, 0x5B
    [IO.File]::WriteAllBytes((Join-Path $dir 'OddUtf16.ini'), $badUtf16)
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    $dialog = Wait-For {
        $found = [XhlWin32Test]::FindTopWindow($proc.Id, '#32770', $null)
        if ($found -ne [IntPtr]::Zero) { $found } else { [XhlWin32Test]::FindTopWindow(0, '#32770', 'XHLauncher') }
    } 5000
    Add-Result 'Odd-byte UTF-16 INI shows error dialog' ($dialog -ne [IntPtr]::Zero) (Get-WindowTextSafe $dialog)
    if ($dialog -ne [IntPtr]::Zero) {
        $ok = [XhlWin32Test]::GetDlgItem($dialog, 1)
        if ($ok -ne [IntPtr]::Zero) { [XhlWin32Test]::Click($ok) } else { [XhlWin32Test]::Close($dialog) }
    }
    Stop-CaseProcess $proc

    foreach ($case in @(
        @{ Name = 'mode2_invalid_visible_type'; Exe = 'BadType.exe'; Content = "[Launcher]`r`nTitle=BadType`r`nVersion=1`r`nLanguage=en-US`r`nMode=2`r`n[Mode2.Element1]`r`nShow=1`r`nType=NotAType`r`n" },
        @{ Name = 'enabled_splash_invalid_numeric'; Exe = 'BadSplash.exe'; Content = "[Launcher]`r`nTitle=BadSplash`r`nVersion=1`r`nLanguage=en-US`r`nMode=1`r`nSplashEnable=1`r`nSplashUseRelativePath=1`r`nSplashImage=missing.png`r`nSplashDurationMs=abc`r`nSplashScale=abc`r`nSplashPosition=Nowhere`r`n" },
        @{ Name = 'mode1_invalid_working_directory_mode'; Exe = 'BadM1WorkMode.exe'; Content = "[Launcher]`r`nTitle=BadM1WorkMode`r`nVersion=1`r`nLanguage=en-US`r`nMode=1`r`n[Mode1.Run1]`r`nRun=1`r`nUseRelativePath=1`r`nFileName=missing.exe`r`nWorkingDirectoryMode=BadValue`r`n" },
        @{ Name = 'mode2_invalid_working_directory_mode'; Exe = 'BadM2WorkMode.exe'; Content = "[Launcher]`r`nTitle=BadM2WorkMode`r`nVersion=1`r`nLanguage=en-US`r`nMode=2`r`n[Mode2.Element1]`r`nShow=1`r`nType=OpenButton`r`nText=Open`r`nRun1=1`r`nUseRelativePath1=1`r`nFileName1=missing.exe`r`nWorkingDirectoryMode1=BadValue`r`n" },
        @{ Name = 'control_field_variable_is_invalid'; Exe = 'BadControlVariable.exe'; Content = "[Launcher]`r`nTitle=BadControlVariable`r`nVersion=1`r`nLanguage=en-US`r`nMode=1`r`n[Mode1.Variable1]`r`nEnable=1`r`nValue=1`r`n[Mode1.Run1]`r`nRun=%XHLM1V1%`r`nUseRelativePath=1`r`nFileName=missing.exe`r`n" }
    )) {
        $dir = New-CaseDir $case.Name
        $exe = Copy-CaseExe $dir $case.Exe
        $iniName = [IO.Path]::GetFileNameWithoutExtension($case.Exe) + '.ini'
        Set-Content -LiteralPath (Join-Path $dir $iniName) -Value $case.Content -Encoding UTF8
        $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
        $dialog = Wait-For {
            $found = [XhlWin32Test]::FindTopWindow($proc.Id, '#32770', $null)
            if ($found -ne [IntPtr]::Zero) { $found } else { [XhlWin32Test]::FindTopWindow(0, '#32770', 'XHLauncher') }
        } 5000
        Add-Result "$($case.Name) shows error dialog" ($dialog -ne [IntPtr]::Zero) (Get-WindowTextSafe $dialog)
        if ($dialog -ne [IntPtr]::Zero) {
            $ok = [XhlWin32Test]::GetDlgItem($dialog, 1)
            if ($ok -ne [IntPtr]::Zero) { [XhlWin32Test]::Click($ok) } else { [XhlWin32Test]::Close($dialog) }
        }
        Stop-CaseProcess $proc
    }

    $dir = New-CaseDir 'disabled_splash_ignores_invalid_values'
    New-Item -ItemType Directory -Force -Path (Join-Path $dir 'out') | Out-Null
    $exe = Copy-CaseExe $dir 'SplashOff.exe'
    Copy-Item -LiteralPath $writerExe -Destination (Join-Path $dir 'Writer.exe') -Force
    $outFile = Join-Path $dir 'out\splash_off.txt'
    $ini = @"
[Launcher]
Title=SplashOff
Version=1
Language=en-US
Mode=1
SplashEnable=0
SplashUseRelativePath=x
SplashImage=missing.png
SplashDurationMs=abc
SplashScale=abc
SplashPosition=Nowhere

[Mode1.Run1]
Run=1
UseRelativePath=1
FileName=Writer.exe
Arguments=$outFile SPLASH_OFF_OK
"@
    Set-Content -LiteralPath (Join-Path $dir 'SplashOff.ini') -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    Wait-CaseProcessExit $proc 15
    Wait-For { if (Test-Path $outFile) { $true } else { $false } } 5000 | Out-Null
    Add-Result 'Disabled splash ignores invalid splash-only values' ((Test-Path $outFile) -and ((Get-Content $outFile -Raw).Trim() -like 'SPLASH_OFF_OK*')) ($(if (Test-Path $outFile) { (Get-Content $outFile -Raw).Trim() } else { 'missing' }))

    $dir = New-CaseDir 'control_whitespace'
    New-Item -ItemType Directory -Force -Path (Join-Path $dir 'out') | Out-Null
    $exe = Copy-CaseExe $dir 'ControlWhitespace.exe'
    Copy-Item -LiteralPath $writerExe -Destination (Join-Path $dir 'Writer.exe') -Force
    $outFile = Join-Path $dir 'out\control_whitespace.txt'
    $ini = @"
[Launcher]
Title=ControlWhitespace
Version=1
Language=en-US
Mode= 1 

[Mode1.Run1]
Run= 1 
UseRelativePath= 1 
FileName=.\Writer.exe
Arguments=$outFile CONTROL_SPACES_OK
WorkingDirectoryMode= LauncherDir 
"@
    Set-Content -LiteralPath (Join-Path $dir 'ControlWhitespace.ini') -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    Wait-CaseProcessExit $proc 15
    Wait-For { if (Test-Path $outFile) { $true } else { $false } } 5000 | Out-Null
    Add-Result 'Control fields tolerate surrounding spaces' ((Test-Path $outFile) -and ((Get-Content $outFile -Raw).Trim() -like 'CONTROL_SPACES_OK*')) ($(if (Test-Path $outFile) { (Get-Content $outFile -Raw).Trim() } else { 'missing' }))

    $dir = New-CaseDir 'path_leading_space_not_trimmed'
    New-Item -ItemType Directory -Force -Path (Join-Path $dir 'out') | Out-Null
    $exe = Copy-CaseExe $dir 'PathNoTrim.exe'
    Copy-Item -LiteralPath $writerExe -Destination (Join-Path $dir 'Writer.exe') -Force
    $outFile = Join-Path $dir 'out\path_no_trim.txt'
    $ini = @"
[Launcher]
Title=PathNoTrim
Version=1
Language=en-US
Mode=1

[Mode1.Run1]
Run=1
UseRelativePath=1
FileName= .\Writer.exe
Arguments=$outFile SHOULD_NOT_RUN
WorkingDirectoryMode=LauncherDir
"@
    Set-Content -LiteralPath (Join-Path $dir 'PathNoTrim.ini') -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    Wait-CaseProcessExit $proc 15
    Start-Sleep -Milliseconds 500
    Add-Result 'Path values keep leading spaces' (-not (Test-Path $outFile)) ($(if (Test-Path $outFile) { Get-Content $outFile -Raw } else { 'not created' }))

    $dir = New-CaseDir 'mode1_relative_parent_escape'
    New-Item -ItemType Directory -Force -Path (Join-Path $dir 'out') | Out-Null
    $exe = Copy-CaseExe $dir 'M1ParentEscape.exe'
    $outFile = Join-Path $dir 'out\parent_escape.txt'
    $ini = @"
[Launcher]
Title=M1ParentEscape
Version=1
Language=en-US
Mode=1

[Mode1.Run1]
Run=1
UseRelativePath=1
FileName=..\Writer.exe
Arguments=$outFile SHOULD_NOT_RUN
WorkingDirectoryMode=LauncherDir
"@
    Set-Content -LiteralPath (Join-Path $dir 'M1ParentEscape.ini') -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    Wait-CaseProcessExit $proc 15
    Start-Sleep -Milliseconds 500
    Add-Result 'Mode1 relative path rejects parent-folder escape even when target exists' (-not (Test-Path $outFile)) ($(if (Test-Path $outFile) { Get-Content $outFile -Raw } else { 'not created' }))

    $dir = New-CaseDir 'mode1_relative_junction_file_escape'
    New-Item -ItemType Directory -Force -Path (Join-Path $dir 'out') | Out-Null
    $outsideDir = Join-Path $testRoot 'junction_file_target'
    New-Item -ItemType Directory -Force -Path $outsideDir | Out-Null
    Copy-Item -LiteralPath $writerExe -Destination (Join-Path $outsideDir 'Writer.exe') -Force
    $junction = Join-Path $dir 'escape'
    $junctionOutput = & cmd /d /c mklink /J $junction $outsideDir 2>&1
    $junctionCreated = $LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $junction)
    Add-Result 'Test setup creates file escape junction' $junctionCreated (($junctionOutput -join ' ') -replace '\s+', ' ')
    $exe = Copy-CaseExe $dir 'M1JunctionFile.exe'
    $outFile = Join-Path $dir 'out\junction_file_escape.txt'
    $ini = @"
[Launcher]
Title=M1JunctionFile
Version=1
Language=en-US
Mode=1

[Mode1.Run1]
Run=1
UseRelativePath=1
FileName=.\escape\Writer.exe
Arguments=$outFile SHOULD_NOT_RUN
WorkingDirectoryMode=LauncherDir
"@
    Set-Content -LiteralPath (Join-Path $dir 'M1JunctionFile.ini') -Value $ini -Encoding UTF8
    if ($junctionCreated) {
        $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
        Wait-CaseProcessExit $proc 15
        Start-Sleep -Milliseconds 500
    }
    Add-Result 'Mode1 relative file path rejects junction escape' ($junctionCreated -and -not (Test-Path $outFile)) ($(if (Test-Path $outFile) { Get-Content $outFile -Raw } else { 'not created' }))

    $dir = New-CaseDir 'mode1_relative_junction_workdir_escape'
    New-Item -ItemType Directory -Force -Path (Join-Path $dir 'out') | Out-Null
    $outsideDir = Join-Path $testRoot 'junction_work_target'
    New-Item -ItemType Directory -Force -Path $outsideDir | Out-Null
    $junction = Join-Path $dir 'worklink'
    $junctionOutput = & cmd /d /c mklink /J $junction $outsideDir 2>&1
    $junctionCreated = $LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $junction)
    Add-Result 'Test setup creates working-directory escape junction' $junctionCreated (($junctionOutput -join ' ') -replace '\s+', ' ')
    $exe = Copy-CaseExe $dir 'M1JunctionWork.exe'
    Copy-Item -LiteralPath $writerExe -Destination (Join-Path $dir 'Writer.exe') -Force
    $outFile = Join-Path $dir 'out\junction_work_escape.txt'
    $ini = @"
[Launcher]
Title=M1JunctionWork
Version=1
Language=en-US
Mode=1

[Mode1.Run1]
Run=1
UseRelativePath=1
FileName=.\Writer.exe
Arguments=$outFile SHOULD_NOT_RUN
WorkingDirectoryMode=Custom
WorkingDirectory=.\worklink
"@
    Set-Content -LiteralPath (Join-Path $dir 'M1JunctionWork.ini') -Value $ini -Encoding UTF8
    if ($junctionCreated) {
        $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
        Wait-CaseProcessExit $proc 15
        Start-Sleep -Milliseconds 500
    }
    Add-Result 'Mode1 relative working directory rejects junction escape' ($junctionCreated -and -not (Test-Path $outFile)) ($(if (Test-Path $outFile) { Get-Content $outFile -Raw } else { 'not created' }))

    # 3. Current mode validation should ignore inactive-mode sections and disabled/hidden fields.
    $dir = New-CaseDir 'mode1_ignores_mode2_invalid'
    New-Item -ItemType Directory -Force -Path (Join-Path $dir 'out') | Out-Null
    $exe = Copy-CaseExe $dir 'M1Ignore.exe'
    Copy-Item -LiteralPath $writerExe -Destination (Join-Path $dir 'Writer.exe') -Force
    $ini = @"
[Launcher]
Title=M1Ignore
Version=1
Mode=1

[Mode1.Run1]
Run=1
UseRelativePath=0
FileName=%XHLROOT%\Writer.exe
Arguments=%XHLROOT%\out\m1_ignore.txt OK
WorkingDirectoryMode=LauncherDir

[Mode2.Element1]
Show=0
Type=Table
CsvUseRelativePath=x
Variable=0
HeightScale=9
Run1=x
UseRelativePath1=x
"@
    Set-Content -LiteralPath (Join-Path $dir 'M1Ignore.ini') -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    $outFile = Join-Path $dir 'out\m1_ignore.txt'
    Wait-For { Test-Path -LiteralPath $outFile } 5000 | Out-Null
    $outText = if (Test-Path -LiteralPath $outFile) { Get-Content -LiteralPath $outFile -Raw } else { '' }
    Add-Result 'Mode1 ignores invalid hidden Mode2 config' ($outText -like 'OK*') $outText
    Stop-CaseProcess $proc

    $dir = New-CaseDir 'mode2_ignores_mode1_invalid'
    $exe = Copy-CaseExe $dir 'M2Ignore.exe'
    $ini = @"
[Launcher]
Title=M2Ignore
Version=1
Mode=2

[Mode1.Variable1]
Enable=x
Value=BAD

[Mode1.Registry]
AddReg=x
UseRelativePath=x
RegImported=x

[Mode1.Run1]
Run=x
UseRelativePath=x

[Mode2.Element1]
Show=1
Type=Text
Text=OK

[Mode2.Element2]
Show=0
Type=Input
Variable=0
CsvUseRelativePath=x
HeightScale=9

[Mode2.Element3]
Show=1
Type=OpenButton
Text=Disabled run
Run1=0
UseRelativePath1=x
"@
    Set-Content -LiteralPath (Join-Path $dir 'M2Ignore.ini') -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    $main = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, 'XHLauncherWindow', 'M2Ignore') } 5000
    Add-Result 'Mode2 ignores invalid Mode1 and hidden/disabled fields' ($main -ne [IntPtr]::Zero -and [XhlWin32Test]::Text($main) -eq 'M2Ignore 1') (Get-WindowTextSafe $main)
    if ($main -ne [IntPtr]::Zero) { [XhlWin32Test]::Close($main) }
    Stop-CaseProcess $proc

    $dir = New-CaseDir 'mode2_control_whitespace'
    $exe = Copy-CaseExe $dir 'M2ControlWhitespace.exe'
    $ini = @"
[Launcher]
Title=M2ControlWhitespace
Version=1
Language= en-US 
Mode= 2 

[Mode2.Element1]
Show= 1 
Type= Text 
Text=OK
"@
    Set-Content -LiteralPath (Join-Path $dir 'M2ControlWhitespace.ini') -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    $main = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, 'XHLauncherWindow', 'M2ControlWhitespace') } 5000
    Add-Result 'Mode2 control fields tolerate surrounding spaces' ($main -ne [IntPtr]::Zero -and [XhlWin32Test]::Text($main) -eq 'M2ControlWhitespace 1') (Get-WindowTextSafe $main)
    if ($main -ne [IntPtr]::Zero) { [XhlWin32Test]::Close($main) }
    Stop-CaseProcess $proc

    # 3. Mode1 silent mode: relative/absolute paths, variables, arguments, work dirs, disabled runs, bad .reg skip.
    $dir = New-CaseDir 'mode1'
    New-Item -ItemType Directory -Force -Path (Join-Path $dir 'scripts'), (Join-Path $dir 'out'), (Join-Path $dir 'work') | Out-Null
    $exe = Copy-CaseExe $dir 'M1.exe'
    Copy-Item -LiteralPath $writerExe -Destination (Join-Path $dir 'Writer.exe') -Force
    $marker = Join-Path $dir 'scripts\marker.cmd'
    Set-Content -LiteralPath $marker -Encoding ASCII -Value @(
        '@echo off',
        'echo %*>"%~dp0..\out\mode1_run1.txt"',
        'echo %cd%>"%~dp0..\out\mode1_run1_cwd.txt"'
    )
    Set-Content -LiteralPath (Join-Path $dir 'scripts\marker2.cmd') -Encoding ASCII -Value @(
        '@echo off',
        'echo %*>"%~dp0..\out\mode1_run2.txt"'
    )
    Set-Content -LiteralPath (Join-Path $dir 'scripts\marker4.cmd') -Encoding ASCII -Value @(
        '@echo off',
        'echo %cd%>"%~dp0..\out\mode1_run4_cwd.txt"'
    )
    Set-Content -LiteralPath (Join-Path $dir 'notreg.txt') -Encoding UTF8 -Value 'not a reg file'
    $longMode1Variable = 'L' * 1500
    $ini = @"
[Launcher]
Title=M1Test
Version=1
Language=zh-Hans
Mode=1
SplashEnable=0
SplashUseRelativePath=1

[Mode1.Variable1]
Enable=1
Value=Alpha
[Mode1.Variable2]
Enable=1
Value=Run1Arg
[Mode1.Variable3]
Enable=1
Value=%XHLROOT%\Writer.exe
[Mode1.Variable4]
Enable=1
Value=$env:WINDIR\System32
[Mode1.Variable5]
Enable=0
Value=DisabledValue
[Mode1.Variable6]
Enable=1
Value=$longMode1Variable

[Mode1.Registry]
AddReg=1
UseRelativePath=1
RegFileName=.\notreg.txt
RegImported=0
WorkingDirectoryMode=TargetDir
WorkingDirectory=

[Mode1.Run1]
Run=1
UseRelativePath=1
FileName=.\Writer.exe
Arguments=%XHLROOT%\out\mode1_run1.txt R1-%XHLM1V1%-%XHLM1V2%
WorkingDirectoryMode=TargetDir
WorkingDirectory=

[Mode1.Run2]
Run=1
UseRelativePath=0
FileName=%XHLROOT%\Writer.exe
Arguments=%XHLROOT%\out\mode1_run2.txt R2-%USERPROFILE%-%XHLROOT%
WorkingDirectoryMode=LauncherDir
WorkingDirectory=

[Mode1.Run3]
Run=1
UseRelativePath=1
FileName=%XHLM1V4%\cmd.exe
Arguments=/d /c echo SHOULD_NOT_RUN>"%XHLROOT%\out\mode1_run3.txt"
WorkingDirectoryMode=LauncherDir
WorkingDirectory=

[Mode1.Run4]
Run=1
UseRelativePath=0
FileName=%XHLM1V3%
Arguments=%XHLROOT%\out\mode1_run4_cwd.txt R4-%XHLM1V5%-Long:%XHLM1V6%
WorkingDirectoryMode=Custom
WorkingDirectory=%XHLROOT%\work

[Mode1.Run5]
Run=0
UseRelativePath=0
FileName=%COMSPEC%
Arguments=/d /c echo SHOULD_NOT_RUN>"%XHLROOT%\out\mode1_run5.txt"
WorkingDirectoryMode=LauncherDir
WorkingDirectory=
"@
    Set-Content -LiteralPath (Join-Path $dir 'M1.ini') -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    Wait-CaseProcessExit $proc 15
    $out = Join-Path $dir 'out'
    $run1 = Join-Path $out 'mode1_run1.txt'
    $run2 = Join-Path $out 'mode1_run2.txt'
    $run3 = Join-Path $out 'mode1_run3.txt'
    $run4 = Join-Path $out 'mode1_run4_cwd.txt'
    $run5 = Join-Path $out 'mode1_run5.txt'
    Wait-For { if (Test-Path $run1) { $true } else { $false } } 5000 | Out-Null
    Wait-For { if (Test-Path $run2) { $true } else { $false } } 5000 | Out-Null
    Wait-For { if (Test-Path $run4) { $true } else { $false } } 5000 | Out-Null
    $run4Text = if (Test-Path $run4) { Get-Content $run4 -Raw } else { '' }
    Add-Result 'Mode1 Run1 relative path + variables' ((Test-Path $run1) -and ((Get-Content $run1 -Raw).Trim() -like 'R1-Alpha-Run1Arg*')) ($(if (Test-Path $run1) { (Get-Content $run1 -Raw).Trim() } else { 'missing' }))
    Add-Result 'Mode1 Run2 absolute path + env + XHLROOT' ((Test-Path $run2) -and ((Get-Content $run2 -Raw).Trim() -like "R2-$env:USERPROFILE-$dir*")) ($(if (Test-Path $run2) { (Get-Content $run2 -Raw).Trim() } else { 'missing' }))
    Add-Result 'Mode1 relative path rejects absolute variable result' (-not (Test-Path $run3)) ''
    Add-Result 'Mode1 custom working directory' ((Test-Path $run4) -and ($run4Text.Trim().TrimEnd('\') -like ("*cwd=" + (Join-Path $dir 'work').TrimEnd('\')))) ("length=" + $run4Text.Length)
    Add-Result 'Mode1 disabled variable remains literal text' ((Test-Path $run4) -and ($run4Text.Trim() -like 'R4-%XHLM1V5%*')) ("length=" + $run4Text.Length)
    Add-Result 'Mode1 variable supports text beyond old 1024 char limit' ($run4Text.Contains("Long:$longMode1Variable")) ("length=" + $longMode1Variable.Length)
    Add-Result 'Mode1 disabled run stays skipped' (-not (Test-Path $run5)) ''
    $regImportedLine = Select-String -LiteralPath (Join-Path $dir 'M1.ini') -Pattern '^RegImported=' | Select-Object -First 1
    Add-Result 'Mode1 bad registry extension is skipped' ($regImportedLine.Line -eq 'RegImported=0') $regImportedLine.Line

    # 4. Mode2 window: all visible element types, element 11 ignored, input variable, message/open/reg/table.
    $dir = New-CaseDir 'mode2'
    New-Item -ItemType Directory -Force -Path (Join-Path $dir 'out') | Out-Null
    $exe = Copy-CaseExe $dir 'M2.exe'
    Copy-Item -LiteralPath $writerExe -Destination (Join-Path $dir 'Writer.exe') -Force
    Set-Content -LiteralPath (Join-Path $dir 'data.csv') -Encoding UTF8 -Value "Name,Value`r`nA,1`r`nB,2"
    $longTextFileContent = "From file`nLine two`n" + ('L' * 5000) + "`nTAIL_MARKER"
    $utf8NoBomForTest = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText((Join-Path $dir 'note.txt'), $longTextFileContent, $utf8NoBomForTest)
    $longMode2Text = 'TEXT_' + ('T' * 500) + '_END'
    $longMode2ButtonText = 'BUTTON_' + ('B' * 500) + '_END'
    Set-Content -LiteralPath (Join-Path $dir 'm2marker.cmd') -Encoding ASCII -Value @(
        '@echo off',
        'echo %*>"%~dp0out\m2_open.txt"'
    )
    $regText = @"
Windows Registry Editor Version 5.00

[HKEY_CURRENT_USER\Software\XHLauncherFullTest]
"Value"="OK"
"@
    [System.IO.File]::WriteAllText((Join-Path $dir 'test.reg'), $regText, $utf8NoBomForTest)
    $ini = @"
[Launcher]
Title=M2Auto
Version=9
Language=zh-Hans
Mode=2
SplashEnable=0
SplashUseRelativePath=1

[Mode2.Variable1]
Enable=1
Answer=USERVALUE
TargetElement=8
TargetActive=1
[Mode2.Variable2]
Enable=0
Answer=
TargetElement=0
TargetActive=1
[Mode2.Variable3]
Enable=0
Answer=
TargetElement=0
TargetActive=1
[Mode2.Variable4]
Enable=0
Answer=
TargetElement=0
TargetActive=1
[Mode2.Variable5]
Enable=0
Answer=
TargetElement=0
TargetActive=1
[Mode2.Variable6]
Enable=0
Answer=
TargetElement=0
TargetActive=1
[Mode2.Variable7]
Enable=1
Answer=1
TargetElement=9
TargetActive=1
[Mode2.Variable8]
Enable=0
Answer=0
TargetElement=0
TargetActive=1
[Mode2.Variable9]
Enable=0
Answer=0
TargetElement=0
TargetActive=1
[Mode2.Variable10]
Enable=0
Answer=0
TargetElement=0
TargetActive=1
[Mode2.Variable11]
Enable=0
Answer=0
TargetElement=0
TargetActive=1
[Mode2.Variable12]
Enable=0
Answer=0
TargetElement=0
TargetActive=1

[Mode2.Element1]
Show=1
Type=TextBox
Text=Line1\nLine2
HeightScale=1

[Mode2.Element2]
Show=1
Type=Text
Text=$longMode2Text

[Mode2.Element3]
Show=1
Type=Input
Variable=1

[Mode2.Element4]
Show=1
Type=MessageButton
Text=Show Message
Message=Message:%XHLM2V1%\nSecondLine
ClickVariable=7
ClickDelta=1

[Mode2.Element5]
Show=1
Type=OpenButton
Text=Open File
Run1=1
UseRelativePath1=0
FileName1=%XHLROOT%\Writer.exe
Arguments1=%XHLROOT%\out\m2_open.txt M2:%XHLM2V1%|%XHLM2V2%
WorkingDirectoryMode1=LauncherDir
WorkingDirectory1=

[Mode2.Element6]
Show=1
Type=Table
HeightScale=1
CsvUseRelativePath=1
CsvFileName=.\data.csv

[Mode2.Element7]
Show=1
Type=RegButton
Text=Reg Button
UseRelativePath=1
RegFileName=.\test.reg
WorkingDirectoryMode=TargetDir
WorkingDirectory=
RegImportingText=Importing Test
RegSuccessMessage=RegOK:%XHLM2V1%
RegFailureMessage=RegFAIL
RegTimeoutMessage=RegTIMEOUT

[Mode2.Element8]
Show=1
Type=OpenButton
Active=0
Text=$longMode2ButtonText
MinimizeOnClick=1

[Mode2.Element9]
Show=1
Type=CloseButton
Active=0
Text=$longMode2ButtonText

[Mode2.Element10]
Show=1
Type=TextFileBox
HeightScale=1
TextFileUseRelativePath=1
TextFileName=.\note.txt

[Mode2.Element11]
Show=1
Type=Text
Text=SHOULD_IGNORE
"@
    Set-Content -LiteralPath (Join-Path $dir 'M2.ini') -Value $ini -Encoding UTF8
    cmd /d /c "reg delete HKCU\Software\XHLauncherFullTest /f >nul 2>nul"
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    $main = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, 'XHLauncherWindow', 'M2Auto') } 5000
    Add-Result 'Mode2 main window opens with title + version' ($main -ne [IntPtr]::Zero -and [XhlWin32Test]::Text($main) -eq 'M2Auto 9') (Get-WindowTextSafe $main)
    $classes = @{}
    foreach ($id in 2001..2010) {
        $h = [XhlWin32Test]::GetDlgItem($main, $id)
        $classes[$id] = [XhlWin32Test]::ClassName($h)
    }
    Add-Result 'Mode2 creates TextBox/Text/Input/Buttons/Table/Close button/TextFileBox' (
        $classes[2001] -eq 'Edit' -and
        $classes[2002] -eq 'Static' -and
        $classes[2003] -eq 'Edit' -and
        $classes[2004] -eq 'Button' -and
        $classes[2005] -eq 'Button' -and
        $classes[2006] -eq 'SysListView32' -and
        $classes[2007] -eq 'Button' -and
        $classes[2008] -eq 'Button' -and
        $classes[2009] -eq 'Button' -and
        $classes[2010] -eq 'Edit'
    ) (($classes.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ', ')
    $textElementText = [XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2002))
    Add-Result 'Mode2 Text element supports up to 512 characters' ($textElementText -eq $longMode2Text) ("length=" + $textElementText.Length)
    $buttonElementText = [XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2008))
    Add-Result 'Mode2 button labels support up to 512 characters' ($buttonElementText -eq $longMode2ButtonText) ("length=" + $buttonElementText.Length)
    $h11 = [XhlWin32Test]::GetDlgItem($main, 2011)
    Add-Result 'Mode2 ignores Element11 and higher' ($h11 -eq [IntPtr]::Zero) ''
    $table = [XhlWin32Test]::GetDlgItem($main, 2006)
    Add-Result 'Mode2 table loads CSV rows' ([XhlWin32Test]::ListCount($table) -eq 2) ("rows=" + [XhlWin32Test]::ListCount($table))
    $fileBoxText = [XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2010))
    Add-Result 'Mode2 TextFileBox loads text file' ($fileBoxText.Contains('From file') -and $fileBoxText.Contains('Line two')) ("length=" + $fileBoxText.Length)
    Add-Result 'Mode2 TextFileBox supports LF and text beyond 4096 characters' ($fileBoxText.Contains("From file`r`nLine two") -and $fileBoxText.Contains('TAIL_MARKER')) ("length=" + $fileBoxText.Length)
    $inputClearButton = [XhlWin32Test]::GetDlgItem($main, 2103)
    $inputApplyButton = [XhlWin32Test]::GetDlgItem($main, 2203)
    Add-Result 'Mode2 input creates clear and apply buttons' ($inputClearButton -ne [IntPtr]::Zero -and $inputApplyButton -ne [IntPtr]::Zero) (([XhlWin32Test]::ClassName($inputClearButton)) + ' / ' + ([XhlWin32Test]::ClassName($inputApplyButton)))
    Add-Result 'Mode2 variable rule keeps target buttons disabled before match' ((-not [XhlWin32Test]::IsWindowEnabled([XhlWin32Test]::GetDlgItem($main, 2008))) -and (-not [XhlWin32Test]::IsWindowEnabled([XhlWin32Test]::GetDlgItem($main, 2009)))) ''
    $mode2Rects = @()
    foreach ($id in 2001..2010) {
        if ($id -eq 2003) {
            $clearRect = [XhlWin32Test]::RectArray($inputClearButton)
            $editRect = [XhlWin32Test]::RectArray([XhlWin32Test]::GetDlgItem($main, 2003))
            $applyRect = [XhlWin32Test]::RectArray($inputApplyButton)
            $mode2Rects += ,@(
                [Math]::Min($clearRect[0], [Math]::Min($editRect[0], $applyRect[0])),
                [Math]::Min($clearRect[1], [Math]::Min($editRect[1], $applyRect[1])),
                [Math]::Max($clearRect[2], [Math]::Max($editRect[2], $applyRect[2])),
                [Math]::Max($clearRect[3], [Math]::Max($editRect[3], $applyRect[3]))
            )
        } else {
            $mode2Rects += ,([XhlWin32Test]::RectArray([XhlWin32Test]::GetDlgItem($main, $id)))
        }
    }
    $origin = [XhlWin32Test]::ClientOrigin($main)
    $clientSize = [XhlWin32Test]::ClientSize($main)
    $clientRight = $origin[0] + $clientSize[0]
    $mode2LeftGap = $mode2Rects[0][0] - $origin[0]
    $mode2RightGap = $clientRight - $mode2Rects[0][2]
    $mode2Aligned = $true
    for ($ri = 1; $ri -lt $mode2Rects.Count; ++$ri) {
        if ([Math]::Abs($mode2Rects[$ri][0] - $mode2Rects[0][0]) -gt 2 -or [Math]::Abs($mode2Rects[$ri][2] - $mode2Rects[0][2]) -gt 2 -or $mode2Rects[$ri][1] -le $mode2Rects[$ri - 1][1]) {
            $mode2Aligned = $false
        }
    }
    Add-Result 'Mode2 controls keep equal margins and vertical order' ($mode2Aligned -and [Math]::Abs($mode2LeftGap - $mode2RightGap) -le 2) ("left=$mode2LeftGap right=$mode2RightGap")
    [XhlWin32Test]::PostMessage([XhlWin32Test]::GetDlgItem($main, 2005), [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    $m2out = Join-Path $dir 'out\m2_open.txt'
    Wait-For { if (Test-Path $m2out) { $true } else { $false } } 5000 | Out-Null
    Add-Result 'Mode2 empty input maps to empty variable value' ((Test-Path $m2out) -and ((Get-Content $m2out -Raw).Trim() -like 'M2:|%XHLM2V2%*')) ($(if (Test-Path $m2out) { (Get-Content $m2out -Raw).Trim() } else { 'missing' }))
    Remove-Item -LiteralPath $m2out -Force -ErrorAction SilentlyContinue
    [XhlWin32Test]::SetText([XhlWin32Test]::GetDlgItem($main, 2003), 'USERVALUE')
    [XhlWin32Test]::PostMessage($inputApplyButton, [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    Wait-For { [XhlWin32Test]::IsWindowEnabled([XhlWin32Test]::GetDlgItem($main, 2008)) } 5000 | Out-Null
    Add-Result 'Mode2 input apply updates variable and enables target button' ([XhlWin32Test]::IsWindowEnabled([XhlWin32Test]::GetDlgItem($main, 2008))) ''
    [XhlWin32Test]::PostMessage([XhlWin32Test]::GetDlgItem($main, 2005), [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    Wait-For { if (Test-Path $m2out) { $true } else { $false } } 5000 | Out-Null
    Add-Result 'Mode2 input maps to variable while missing input variable stays literal' ((Test-Path $m2out) -and ((Get-Content $m2out -Raw).Trim() -like 'M2:USERVALUE|%XHLM2V2%*')) ($(if (Test-Path $m2out) { (Get-Content $m2out -Raw).Trim() } else { 'missing' }))
    Remove-Item -LiteralPath $m2out -Force -ErrorAction SilentlyContinue
    [XhlWin32Test]::SetText([XhlWin32Test]::GetDlgItem($main, 2003), 'OTHER')
    [XhlWin32Test]::PostMessage($inputClearButton, [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    [XhlWin32Test]::PostMessage([XhlWin32Test]::GetDlgItem($main, 2005), [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    Wait-For { if (Test-Path $m2out) { $true } else { $false } } 5000 | Out-Null
    Add-Result 'Mode2 input clear does not overwrite applied variable' ((Test-Path $m2out) -and ((Get-Content $m2out -Raw).Trim() -like 'M2:USERVALUE|%XHLM2V2%*')) ($(if (Test-Path $m2out) { (Get-Content $m2out -Raw).Trim() } else { 'missing' }))
    Remove-Item -LiteralPath $m2out -Force -ErrorAction SilentlyContinue
    $longMode2Input = 'Q' * 1500
    [XhlWin32Test]::SetText([XhlWin32Test]::GetDlgItem($main, 2003), $longMode2Input)
    [XhlWin32Test]::PostMessage($inputApplyButton, [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    [XhlWin32Test]::PostMessage([XhlWin32Test]::GetDlgItem($main, 2005), [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    Wait-For { if (Test-Path $m2out) { $true } else { $false } } 5000 | Out-Null
    $m2LongText = if (Test-Path $m2out) { Get-Content $m2out -Raw } else { '' }
    Add-Result 'Mode2 input supports text beyond old 1024 char limit' ($m2LongText.Contains("M2:$longMode2Input|%XHLM2V2%")) ("length=" + $longMode2Input.Length)
    [XhlWin32Test]::SetText([XhlWin32Test]::GetDlgItem($main, 2003), 'USERVALUE')
    [XhlWin32Test]::PostMessage($inputApplyButton, [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    [XhlWin32Test]::PostMessage([XhlWin32Test]::GetDlgItem($main, 2004), [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    $msg = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, '#32770', 'M2Auto') } 5000
    $msgTexts = if ($msg -ne [IntPtr]::Zero) { [XhlWin32Test]::ChildTexts($msg) -join ' | ' } else { '' }
    Add-Result 'Mode2 message button opens a localized dialog' ($msg -ne [IntPtr]::Zero -and $msgTexts -like "*$zhOkText*") $msgTexts
    if ($msg -ne [IntPtr]::Zero) {
        [XhlWin32Test]::Click([XhlWin32Test]::GetDlgItem($msg, 1))
        [XhlWin32Test]::Close($msg)
    }
    $swClose = [Diagnostics.Stopwatch]::StartNew()
    while ($swClose.ElapsedMilliseconds -lt 3000) {
        $left = [XhlWin32Test]::FindTopWindow($proc.Id, '#32770', 'M2Auto')
        if ($left -eq [IntPtr]::Zero) { break }
        [XhlWin32Test]::Close($left)
        Start-Sleep -Milliseconds 100
    }
    Wait-For { [XhlWin32Test]::IsWindowEnabled([XhlWin32Test]::GetDlgItem($main, 2009)) } 5000 | Out-Null
    Add-Result 'Mode2 button variable enables close button after message click' ([XhlWin32Test]::IsWindowEnabled([XhlWin32Test]::GetDlgItem($main, 2009))) ''
    [XhlWin32Test]::PostMessage([XhlWin32Test]::GetDlgItem($main, 2007), [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    $regDlg = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, '#32770', 'M2Auto') } 10000
    $regTexts = if ($regDlg -ne [IntPtr]::Zero) { [XhlWin32Test]::ChildTexts($regDlg) -join ' | ' } else { '' }
    Add-Result 'Mode2 registry button imports HKCU reg and shows result dialog' ($regDlg -ne [IntPtr]::Zero -and $regTexts -like "*$zhOkText*") $regTexts
    if ($regDlg -ne [IntPtr]::Zero) { [XhlWin32Test]::Click([XhlWin32Test]::GetDlgItem($regDlg, 1)) }
    $regValue = cmd /d /c "reg query HKCU\Software\XHLauncherFullTest /v Value 2>nul"
    Add-Result 'Mode2 registry import actually wrote test value' ($LASTEXITCODE -eq 0 -and (($regValue -join "`n") -like '*OK*')) (($regValue -join ' ') -replace '\s+', ' ')
    cmd /d /c "reg delete HKCU\Software\XHLauncherFullTest /f >nul 2>nul"

    [XhlWin32Test]::PostMessage([XhlWin32Test]::GetDlgItem($main, 2008), [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    $minimized = Wait-For { [XhlWin32Test]::IsIconic($main) } 5000
    Add-Result 'Mode2 button MinimizeOnClick minimizes the window' ([bool]$minimized) ''
    [XhlWin32Test]::ShowWindow($main, [XhlWin32Test]::SW_RESTORE) | Out-Null
    Wait-For { -not [XhlWin32Test]::IsIconic($main) } 5000 | Out-Null

    [XhlWin32Test]::PostMessage([XhlWin32Test]::GetDlgItem($main, 2009), [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    $closedByButton = Wait-For { $proc.HasExited } 5000
    Add-Result 'Mode2 close button exits like window close' ([bool]$closedByButton) ''
    Stop-CaseProcess $proc

    $dir = New-CaseDir 'mode2_dynamic_refresh'
    $exe = Copy-CaseExe $dir 'DynamicRefresh.exe'
    Set-Content -LiteralPath (Join-Path $dir 'table_.csv') -Encoding UTF8 -Value @(
        'Name,Value',
        'Initial,1'
    )
    Set-Content -LiteralPath (Join-Path $dir 'table_USERVALUE.csv') -Encoding UTF8 -Value @(
        'Name,Value',
        'Updated,1',
        'Updated,2',
        'Updated,3'
    )
    Set-Content -LiteralPath (Join-Path $dir 'note_.txt') -Encoding UTF8 -Value 'Initial file'
    Set-Content -LiteralPath (Join-Path $dir 'note_USERVALUE.txt') -Encoding UTF8 -Value 'Updated file'
    $ini = @"
[Launcher]
Title=DynamicRefresh
Version=1
Mode=2

[Mode2.Variable1]
Enable=1
Answer=unused
TargetElement=0
TargetActive=1

[Mode2.Element1]
Show=1
Type=Text
Text=Text:%XHLM2V1%

[Mode2.Element2]
Show=1
Type=TextBox
Text=Box:%XHLM2V1%
HeightScale=1

[Mode2.Element3]
Show=1
Type=Input
Variable=1

[Mode2.Element4]
Show=1
Type=MessageButton
Text=Button:%XHLM2V1%
Message=Message:%XHLM2V1%

[Mode2.Element5]
Show=1
Type=Table
HeightScale=1
CsvUseRelativePath=1
CsvFileName=.\table_%XHLM2V1%.csv

[Mode2.Element6]
Show=1
Type=TextFileBox
HeightScale=1
TextFileUseRelativePath=1
TextFileName=.\note_%XHLM2V1%.txt
"@
    Set-Content -LiteralPath (Join-Path $dir 'DynamicRefresh.ini') -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    $main = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, 'XHLauncherWindow', 'DynamicRefresh') } 5000
    $dynamicInitialOk = $main -ne [IntPtr]::Zero `
        -and [XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2001)) -eq 'Text:' `
        -and [XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2002)) -eq 'Box:' `
        -and [XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2004)) -eq 'Button:' `
        -and [XhlWin32Test]::ListCount([XhlWin32Test]::GetDlgItem($main, 2005)) -eq 1 `
        -and [XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2006)) -like '*Initial file*'
    Add-Result 'Mode2 dynamic refresh starts with empty variable content' $dynamicInitialOk ''
    [XhlWin32Test]::SetText([XhlWin32Test]::GetDlgItem($main, 2003), 'USERVALUE')
    [XhlWin32Test]::PostMessage([XhlWin32Test]::GetDlgItem($main, 2203), [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    Wait-For {
        [XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2001)) -eq 'Text:USERVALUE' -and
        [XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2002)) -eq 'Box:USERVALUE' -and
        [XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2004)) -eq 'Button:USERVALUE' -and
        [XhlWin32Test]::ListCount([XhlWin32Test]::GetDlgItem($main, 2005)) -eq 3 -and
        [XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2006)) -like '*Updated file*'
    } 5000 | Out-Null
    $dynamicTextOk = [XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2001)) -eq 'Text:USERVALUE' -and [XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2002)) -eq 'Box:USERVALUE'
    $dynamicFileOk = [XhlWin32Test]::ListCount([XhlWin32Test]::GetDlgItem($main, 2005)) -eq 3 -and [XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2006)) -like '*Updated file*'
    Add-Result 'Mode2 input apply refreshes Text and TextBox variable references' $dynamicTextOk (([XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2001))) + ' / ' + ([XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2002))))
    Add-Result 'Mode2 input apply refreshes Table and TextFileBox variable paths' $dynamicFileOk (('rows=' + [XhlWin32Test]::ListCount([XhlWin32Test]::GetDlgItem($main, 2005))) + ' / ' + ([XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2006))))
    Add-Result 'Mode2 input apply refreshes button text variable references' ([XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2004)) -eq 'Button:USERVALUE') ([XhlWin32Test]::Text([XhlWin32Test]::GetDlgItem($main, 2004)))
    [XhlWin32Test]::Close($main)
    Stop-CaseProcess $proc

    $dir = New-CaseDir 'mode2_disabled_two_digit_env_collision'
    New-Item -ItemType Directory -Force -Path (Join-Path $dir 'out') | Out-Null
    $exe = Copy-CaseExe $dir 'M2EnvCollision.exe'
    Copy-Item -LiteralPath $writerExe -Destination (Join-Path $dir 'Writer.exe') -Force
    $outFile = Join-Path $dir 'out\env_collision.txt'
    $ini = @"
[Launcher]
Title=M2EnvCollision
Version=1
Mode=2

[Mode2.Element1]
Show=1
Type=OpenButton
Text=Open
Run1=1
UseRelativePath1=0
FileName1=%XHLROOT%\Writer.exe
Arguments1=%XHLROOT%\out\env_collision.txt V10:%XHLM2V10% V12:%XHLM2V12%
WorkingDirectoryMode1=LauncherDir
"@
    Set-Content -LiteralPath (Join-Path $dir 'M2EnvCollision.ini') -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    $main = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, 'XHLauncherWindow', 'M2EnvCollision') } 5000
    if ($main -ne [IntPtr]::Zero) {
        [XhlWin32Test]::PostMessage([XhlWin32Test]::GetDlgItem($main, 2001), [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    }
    Wait-For { if (Test-Path $outFile) { $true } else { $false } } 5000 | Out-Null
    $collisionText = if (Test-Path $outFile) { Get-Content $outFile -Raw } else { '' }
    Add-Result 'Mode2 disabled two-digit variables ignore matching environment variables' ($collisionText.Trim() -like 'V10:%XHLM2V10% V12:%XHLM2V12%*') ($collisionText.Trim())
    if ($main -ne [IntPtr]::Zero) { [XhlWin32Test]::Close($main) }
    Stop-CaseProcess $proc

    $dir = New-CaseDir 'mode2_relative_variable_escape'
    $exe = Copy-CaseExe $dir 'M2RelEscape.exe'
    $outsideCsv = Join-Path $testRoot 'outside.csv'
    Set-Content -LiteralPath $outsideCsv -Encoding UTF8 -Value @(
        'Name,Value',
        'Outside,1'
    )
    Set-Content -LiteralPath (Join-Path $dir 'inside.csv') -Encoding UTF8 -Value @(
        'Name,Value',
        'Inside,1'
    )
    $ini = @"
[Launcher]
Title=M2RelEscape
Version=1
Mode=2

[Mode2.Variable1]
Enable=1
Answer=unused
TargetElement=0
TargetActive=1

[Mode2.Element1]
Show=1
Type=Input
Variable=1

[Mode2.Element2]
Show=1
Type=Table
HeightScale=1
CsvUseRelativePath=1
CsvFileName=%XHLM2V1%
"@
    Set-Content -LiteralPath (Join-Path $dir 'M2RelEscape.ini') -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    $main = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, 'XHLauncherWindow', 'M2RelEscape') } 5000
    $table = if ($main -ne [IntPtr]::Zero) { [XhlWin32Test]::GetDlgItem($main, 2002) } else { [IntPtr]::Zero }
    if ($main -ne [IntPtr]::Zero) {
        [XhlWin32Test]::SetText([XhlWin32Test]::GetDlgItem($main, 2001), '..\outside.csv')
        [XhlWin32Test]::PostMessage([XhlWin32Test]::GetDlgItem($main, 2201), [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    }
    Start-Sleep -Milliseconds 500
    Add-Result 'Mode2 relative table path rejects parent-folder variable escape' ([XhlWin32Test]::ListCount($table) -eq 0) ("rows=" + [XhlWin32Test]::ListCount($table))
    if ($main -ne [IntPtr]::Zero) {
        [XhlWin32Test]::SetText([XhlWin32Test]::GetDlgItem($main, 2001), $outsideCsv)
        [XhlWin32Test]::PostMessage([XhlWin32Test]::GetDlgItem($main, 2201), [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    }
    Start-Sleep -Milliseconds 500
    Add-Result 'Mode2 relative table path rejects absolute variable result' ([XhlWin32Test]::ListCount($table) -eq 0) ("rows=" + [XhlWin32Test]::ListCount($table))
    if ($main -ne [IntPtr]::Zero) {
        [XhlWin32Test]::SetText([XhlWin32Test]::GetDlgItem($main, 2001), 'inside.csv')
        [XhlWin32Test]::PostMessage([XhlWin32Test]::GetDlgItem($main, 2201), [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
        Wait-For { [XhlWin32Test]::ListCount($table) -eq 1 } 5000 | Out-Null
    }
    Add-Result 'Mode2 relative table path still accepts in-folder variable result' ([XhlWin32Test]::ListCount($table) -eq 1) ("rows=" + [XhlWin32Test]::ListCount($table))
    if ($main -ne [IntPtr]::Zero) { [XhlWin32Test]::Close($main) }
    Stop-CaseProcess $proc

    $dir = New-CaseDir 'mode2_junction_table_escape'
    $outsideDir = Join-Path $testRoot 'junction_table_target'
    New-Item -ItemType Directory -Force -Path $outsideDir | Out-Null
    Set-Content -LiteralPath (Join-Path $outsideDir 'data.csv') -Encoding UTF8 -Value @(
        'Name,Value',
        'Outside,1'
    )
    $junction = Join-Path $dir 'escape'
    $junctionOutput = & cmd /d /c mklink /J $junction $outsideDir 2>&1
    $junctionCreated = $LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $junction)
    Add-Result 'Test setup creates table escape junction' $junctionCreated (($junctionOutput -join ' ') -replace '\s+', ' ')
    $exe = Copy-CaseExe $dir 'M2JunctionTable.exe'
    $ini = @"
[Launcher]
Title=M2JunctionTable
Version=1
Mode=2

[Mode2.Element1]
Show=1
Type=Table
HeightScale=1
CsvUseRelativePath=1
CsvFileName=.\escape\data.csv
"@
    Set-Content -LiteralPath (Join-Path $dir 'M2JunctionTable.ini') -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    $main = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, 'XHLauncherWindow', 'M2JunctionTable') } 5000
    $table = if ($main -ne [IntPtr]::Zero) { [XhlWin32Test]::GetDlgItem($main, 2001) } else { [IntPtr]::Zero }
    Add-Result 'Mode2 relative table path rejects junction escape' ($junctionCreated -and [XhlWin32Test]::ListCount($table) -eq 0) ("rows=" + [XhlWin32Test]::ListCount($table))
    if ($main -ne [IntPtr]::Zero) { [XhlWin32Test]::Close($main) }
    Stop-CaseProcess $proc

    $dir = New-CaseDir 'mode2_csv_strict'
    $exe = Copy-CaseExe $dir 'CsvStrict.exe'
    Set-Content -LiteralPath (Join-Path $dir 'valid.csv') -Encoding UTF8 -Value @(
        'Name,Note',
        '"A, B","He said ""Hi"""'
    )
    Set-Content -LiteralPath (Join-Path $dir 'bad_unclosed.csv') -Encoding UTF8 -Value @(
        'Name,Note',
        'A,"broken'
    )
    Set-Content -LiteralPath (Join-Path $dir 'bad_quote.csv') -Encoding UTF8 -Value @(
        'Name,Note',
        'A,bad"quote'
    )
    $ini = @"
[Launcher]
Title=CsvStrict
Version=1
Mode=2

[Mode2.Element1]
Show=1
Type=Table
HeightScale=1
CsvUseRelativePath=1
CsvFileName=.\valid.csv

[Mode2.Element2]
Show=1
Type=Table
HeightScale=1
CsvUseRelativePath=1
CsvFileName=.\bad_unclosed.csv

[Mode2.Element3]
Show=1
Type=Table
HeightScale=1
CsvUseRelativePath=1
CsvFileName=.\bad_quote.csv
"@
    Set-Content -LiteralPath (Join-Path $dir 'CsvStrict.ini') -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    $main = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, 'XHLauncherWindow', 'CsvStrict') } 5000
    $validTable = if ($main -ne [IntPtr]::Zero) { [XhlWin32Test]::GetDlgItem($main, 2001) } else { [IntPtr]::Zero }
    $badUnclosedTable = if ($main -ne [IntPtr]::Zero) { [XhlWin32Test]::GetDlgItem($main, 2002) } else { [IntPtr]::Zero }
    $badQuoteTable = if ($main -ne [IntPtr]::Zero) { [XhlWin32Test]::GetDlgItem($main, 2003) } else { [IntPtr]::Zero }
    Add-Result 'CSV accepts quoted comma and escaped quotes' ([XhlWin32Test]::ListCount($validTable) -eq 1) ("rows=" + [XhlWin32Test]::ListCount($validTable))
    Add-Result 'CSV rejects unclosed quotes' ([XhlWin32Test]::ListCount($badUnclosedTable) -eq 0) ("rows=" + [XhlWin32Test]::ListCount($badUnclosedTable))
    Add-Result 'CSV rejects quotes inside unquoted fields' ([XhlWin32Test]::ListCount($badQuoteTable) -eq 0) ("rows=" + [XhlWin32Test]::ListCount($badQuoteTable))
    if ($main -ne [IntPtr]::Zero) { [XhlWin32Test]::Close($main) }
    Stop-CaseProcess $proc

    # 5. Mode0 editor and About dialog.
    $dir = New-CaseDir 'mode0'
    $exe = Copy-CaseExe $dir 'Editor.exe'
    $ini = @"
[Launcher]
Title=EditorAuto
Version=1
Language=en-US
Mode=0
SplashEnable=0
SplashUseRelativePath=1
"@
    Set-Content -LiteralPath (Join-Path $dir 'Editor.ini') -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    $editor = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, 'XHLauncherGraphEditorWindow', 'EditorAuto') } 5000
    Add-Result 'Mode0 editor opens with title + version' ($editor -ne [IntPtr]::Zero -and [XhlWin32Test]::Text($editor) -eq 'EditorAuto 1') (Get-WindowTextSafe $editor)
    $panel = [XhlWin32Test]::GetDlgItem($editor, 3010)
    $readmeBox = [XhlWin32Test]::GetDlgItem($panel, 3101)
    Add-Result 'Mode0 editor contains read-only ReadMe text box' ($readmeBox -ne [IntPtr]::Zero -and [XhlWin32Test]::ClassName($readmeBox) -eq 'Edit') ([XhlWin32Test]::ClassName($readmeBox))
    $editorOrigin = [XhlWin32Test]::ClientOrigin($editor)
    $editorClientSize = [XhlWin32Test]::ClientSize($editor)
    $editorClientRight = $editorOrigin[0] + $editorClientSize[0]
    $panelRect = [XhlWin32Test]::RectArray($panel)
    $editorLeftGap = $panelRect[0] - $editorOrigin[0]
    $editorRightGap = $editorClientRight - $panelRect[2]
    Add-Result 'Mode0 editor panel keeps equal horizontal margins' ($panel -ne [IntPtr]::Zero -and [Math]::Abs($editorLeftGap - $editorRightGap) -le 2) ("left=$editorLeftGap right=$editorRightGap")
    $aboutButton = [XhlWin32Test]::GetDlgItem($editor, 3016)
    Add-Result 'Mode0 editor has About button' ($aboutButton -ne [IntPtr]::Zero -and [XhlWin32Test]::Text($aboutButton).Length -gt 0) ([XhlWin32Test]::Text($aboutButton))
    $modeCombo = [XhlWin32Test]::GetDlgItem($editor, 3004)
    $languageCombo = [XhlWin32Test]::GetDlgItem($editor, 3002)
    $modeText = [XhlWin32Test]::ComboSelectedText($modeCombo)
    $languageText = [XhlWin32Test]::ComboSelectedText($languageCombo)
    Add-Result 'Mode0 editor uses mode and language drop-downs' ($modeCombo -ne [IntPtr]::Zero -and $languageCombo -ne [IntPtr]::Zero -and [XhlWin32Test]::ClassName($modeCombo) -eq 'ComboBox' -and [XhlWin32Test]::ClassName($languageCombo) -eq 'ComboBox' -and $modeText -eq 'Editor mode' -and $languageText -eq 'English') ($modeText + ' / ' + $languageText)
    [XhlWin32Test]::SelectComboAndNotify($editor, 3004, 2) | Out-Null
    $panel = Wait-For {
        $candidate = [XhlWin32Test]::GetDlgItem($editor, 3010)
        if ($candidate -ne [IntPtr]::Zero -and [XhlWin32Test]::GetDlgItem($candidate, 3111) -ne [IntPtr]::Zero) { $candidate } else { [IntPtr]::Zero }
    } 5000
    $typeCombo = if ($panel -ne [IntPtr]::Zero) { [XhlWin32Test]::GetDlgItem($panel, 5103) } else { [IntPtr]::Zero }
    $typeItems = [XhlWin32Test]::ComboItems($typeCombo)
    $expectedTypeItems = @('Input field', 'Table', 'Text', 'TextBox', 'TextFileBox', 'Close button', 'Message button', 'Open button', 'Registry button')
    Add-Result 'Mode0 editor Window Mode type list keeps non-buttons first and buttons last' (($typeItems -join '|') -eq ($expectedTypeItems -join '|')) ($typeItems -join ' / ')
    $targetActionCombo = if ($panel -ne [IntPtr]::Zero) { [XhlWin32Test]::GetDlgItem($panel, 6304) } else { [IntPtr]::Zero }
    $targetActionItems = [XhlWin32Test]::ComboItems($targetActionCombo)
    Add-Result 'Mode0 editor Variable Rule uses action drop-down' (($targetActionItems -join '|') -eq 'Set Activate|Set Deactivate') ($targetActionItems -join ' / ')
    if ($aboutButton -ne [IntPtr]::Zero) { [XhlWin32Test]::PostMessage($aboutButton, [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }
    $about = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, 'XHLauncherAboutWindow', $null) } 5000
    $close = if ($about -ne [IntPtr]::Zero) { [XhlWin32Test]::GetDlgItem($about, 3020) } else { [IntPtr]::Zero }
    $aboutRect = if ($about -ne [IntPtr]::Zero) { [XhlWin32Test]::RectArray($about) } else { @(0,0,0,0) }
    $closeRect = if ($close -ne [IntPtr]::Zero) { [XhlWin32Test]::RectArray($close) } else { @(0,0,0,0) }
    $aboutCenter = [int](($aboutRect[0] + $aboutRect[2]) / 2)
    $closeCenter = [int](($closeRect[0] + $closeRect[2]) / 2)
    Add-Result 'About dialog uses Close button centered' ($about -ne [IntPtr]::Zero -and [XhlWin32Test]::Text($close) -eq 'Close' -and [Math]::Abs($aboutCenter - $closeCenter) -lt 35) ("button=" + [XhlWin32Test]::Text($close))
    if ($close -ne [IntPtr]::Zero) { [XhlWin32Test]::Click($close) }
    if ($editor -ne [IntPtr]::Zero) { [XhlWin32Test]::Close($editor) }
    Stop-CaseProcess $proc

    $dir = New-CaseDir 'mode0_zh_hant'
    $exe = Copy-CaseExe $dir 'EditorHant.exe'
    $iniPath = Join-Path $dir 'EditorHant.ini'
    $ini = @"
[Launcher]
Title=EditorHant
Version=1
Language=zh-Hant
Mode=0
SplashEnable=0
SplashUseRelativePath=1
"@
    Set-Content -LiteralPath $iniPath -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    $editor = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, 'XHLauncherGraphEditorWindow', 'EditorHant') } 5000
    $panel = if ($editor -ne [IntPtr]::Zero) { [XhlWin32Test]::GetDlgItem($editor, 3010) } else { [IntPtr]::Zero }
    $readmeBox = if ($panel -ne [IntPtr]::Zero) { [XhlWin32Test]::GetDlgItem($panel, 3101) } else { [IntPtr]::Zero }
    $modeCombo = if ($editor -ne [IntPtr]::Zero) { [XhlWin32Test]::GetDlgItem($editor, 3004) } else { [IntPtr]::Zero }
    $languageCombo = if ($editor -ne [IntPtr]::Zero) { [XhlWin32Test]::GetDlgItem($editor, 3002) } else { [IntPtr]::Zero }
    $modeText = [XhlWin32Test]::ComboSelectedText($modeCombo)
    $languageText = [XhlWin32Test]::ComboSelectedText($languageCombo)
    $expectedHantMode = [string]::Concat([char[]](0x7DE8,0x8F2F,0x6A21,0x5F0F))
    $expectedHantLanguage = [string]::Concat([char[]](0x7E41,0x9AD4,0x4E2D,0x6587))
    $expectedHantTitle = [string]::Concat([char[]](0x5C0F,0x9318,0x555F,0x52D5,0x5668))
    $publishHantReadme = Join-Path $publishDir 'XHLauncherReadMe.zh-Hant.txt'
    $publishHantReadmeText = if (Test-Path -LiteralPath $publishHantReadme) { Get-Content -LiteralPath $publishHantReadme -Raw -Encoding UTF8 } else { '' }
    Add-Result 'Mode0 zh-Hant uses Traditional Chinese UI and ReadMe' ($editor -ne [IntPtr]::Zero -and $readmeBox -ne [IntPtr]::Zero -and $modeText -eq $expectedHantMode -and $languageText -eq $expectedHantLanguage -and $publishHantReadmeText.Contains($expectedHantTitle) -and $publishHantReadmeText.Contains($expectedHantLanguage)) ($modeText + ' / ' + $languageText)
    $sibling = $iniPath + '.tmp.' + $proc.Id
    [IO.File]::WriteAllText($sibling, 'independent file')
    $saveButton = if ($editor -ne [IntPtr]::Zero) { [XhlWin32Test]::GetDlgItem($editor, 3008) } else { [IntPtr]::Zero }
    if ($saveButton -ne [IntPtr]::Zero) { [XhlWin32Test]::Click($saveButton) }
    Wait-For { $proc.HasExited } 5000 | Out-Null
    $savedLanguage = Select-String -LiteralPath $iniPath -Pattern '^Language=' | Select-Object -First 1
    Add-Result 'Mode0 zh-Hant save keeps zh-Hant language value' ($savedLanguage.Line -eq 'Language=zh-Hant') $savedLanguage.Line
    Stop-CaseProcess $proc

    Add-Result 'Saving leaves existing sibling files intact' ((Test-Path -LiteralPath $sibling) -and [IO.File]::ReadAllText($sibling) -eq 'independent file') $sibling

    $dir = New-CaseDir 'mode0_external_edit'
    $exe = Copy-CaseExe $dir 'Conflict.exe'
    $iniPath = Join-Path $dir 'Conflict.ini'
    Set-Content -LiteralPath $iniPath -Value $ini -Encoding UTF8
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -PassThru
    $editor = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, 'XHLauncherGraphEditorWindow', 'EditorHant') } 5000
    [IO.File]::AppendAllText($iniPath, [Environment]::NewLine + '[Notes]' + [Environment]::NewLine + 'Keep=newer')
    $expected = [IO.File]::ReadAllBytes($iniPath)
    $saveButton = [XhlWin32Test]::GetDlgItem($editor, 3008)
    if ($saveButton -ne [IntPtr]::Zero) { [XhlWin32Test]::PostMessage($saveButton, [XhlWin32Test]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }
    $warning = Wait-For { [XhlWin32Test]::FindTopWindow($proc.Id, '#32770', $null) } 5000
    $unchanged = [Convert]::ToBase64String([IO.File]::ReadAllBytes($iniPath)) -eq [Convert]::ToBase64String($expected)
    Add-Result 'Editor rejects saving over a newer INI' ($warning -ne [IntPtr]::Zero -and $unchanged) $iniPath
    Stop-CaseProcess $proc

    # 6. Publish/docs checks.
    $pubIni = Join-Path $publishDir 'XHLauncher.ini'
    $pubReadme = Join-Path $publishDir 'XHLauncherReadMe.txt'
    $pubIniMode = Select-String -LiteralPath $pubIni -Pattern '^Mode=' | Select-Object -First 1
    Add-Result 'Publish template default Mode=0' ($pubIniMode.Line -eq 'Mode=0') $pubIniMode.Line
    $zipRoot = Split-Path -Parent (Split-Path -Parent $publishDir)
    $archiveRoot = Join-Path $zipRoot 'archive'
    $zip = $null
    if (Test-Path -LiteralPath $archiveRoot) {
        $zip = Get-ChildItem -LiteralPath $archiveRoot -Filter 'XHLauncher-v*.zip' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    }
    if ($zip) {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $entries = [IO.Compression.ZipFile]::OpenRead($zip.FullName)
        try {
            $names = $entries.Entries | ForEach-Object { $_.FullName -replace '\\', '/' }
            Add-Result 'Latest package is stored in archive' ($zip.DirectoryName -eq (Resolve-Path -LiteralPath $archiveRoot).Path) $zip.FullName
            Add-Result 'Latest package includes ReadMe' ($names -contains 'XHLauncherReadMe.txt') $zip.Name
            Add-Result 'Latest package includes zh-Hans ReadMe' ($names -contains 'XHLauncherReadMe.zh-Hans.txt') $zip.Name
            Add-Result 'Latest package includes zh-Hant ReadMe' ($names -contains 'XHLauncherReadMe.zh-Hant.txt') $zip.Name
            Add-Result 'Latest package includes Markdown ReadMe' ($names -contains 'README.md') $zip.Name
            Add-Result 'Latest package includes zh-Hans Markdown ReadMe' ($names -contains 'README.zh-Hans.md') $zip.Name
            Add-Result 'Latest package includes zh-Hant Markdown ReadMe' ($names -contains 'README.zh-Hant.md') $zip.Name
            Add-Result 'Latest package includes License' ($names -contains 'LICENSE') $zip.Name
            Add-Result 'Latest package includes default template text' ($names -contains 'DEFAULT_TEMPLATE.txt') $zip.Name
            Add-Result 'Latest package includes zh-Hans default template text' ($names -contains 'DEFAULT_TEMPLATE.zh-Hans.txt') $zip.Name
            Add-Result 'Latest package includes zh-Hant default template text' ($names -contains 'DEFAULT_TEMPLATE.zh-Hant.txt') $zip.Name
            Add-Result 'Latest package excludes default template Markdown files' (-not ($names | Where-Object { $_ -like 'DEFAULT_TEMPLATE*.md' })) (($names | Where-Object { $_ -like 'DEFAULT_TEMPLATE*.md' }) -join ', ')
            Add-Result 'Latest package includes template INI' ($names -contains 'XHLauncher.ini') $zip.Name
            Add-Result 'Latest package includes Example.png' ($names -contains 'Example.png') $zip.Name
            Add-Result 'Latest package excludes GitHub Actions workflow' (-not ($names -contains '.github/workflows/build-windows.yml')) $zip.Name
            Add-Result 'Latest package excludes GameLauncher files' (-not ($names | Where-Object { $_ -like 'GameLauncher*' })) (($names | Where-Object { $_ -like 'GameLauncher*' }) -join ', ')
        } finally {
            $entries.Dispose()
        }
    } else {
        Add-Result 'Latest package exists' $false ''
    }
    $oldWords = Select-String -Path (Join-Path $publishDir '*') -Pattern '填空|填控' -SimpleMatch -ErrorAction SilentlyContinue
    Add-Result 'Publish text has no old Input wording' (-not $oldWords) ''
    $readmeHasReadme = Select-String -LiteralPath $pubReadme -Pattern 'Input' -SimpleMatch -ErrorAction SilentlyContinue
    Add-Result 'ReadMe mentions Input element' ([bool]$readmeHasReadme) ''
    $templateText = Get-Content -LiteralPath $pubIni -Raw
    $templateHasMode2VarBlocks = [regex]::IsMatch($templateText, '(?m)^\[Mode2\.Variable1\]') -and [regex]::IsMatch($templateText, '(?m)^\[Mode2\.Variable12\]')
    Add-Result 'Template includes Mode2 variable rule blocks' $templateHasMode2VarBlocks ''
}
finally {
    $env:XHLM1V5 = $oldEnvXHLM1V5
    $env:XHLM2V2 = $oldEnvXHLM2V2
    $env:XHLM2V10 = $oldEnvXHLM2V10
    $env:XHLM2V12 = $oldEnvXHLM2V12
    Get-Process XHLauncher, DefaultRelease, Empty, Invalid, M1, M2, Editor, M1ParentEscape, M1JunctionFile, M1JunctionWork, M2EnvCollision, M2RelEscape, M2JunctionTable -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
}

$failed = @($script:Results | Where-Object { -not $_.Pass })
Write-Host ''
Write-Host "Full test root: $testRoot"
Write-Host "Total: $($script:Results.Count), Passed: $($script:Results.Count - $failed.Count), Failed: $($failed.Count)"
if ($failed.Count -gt 0) {
    Write-Host 'Failed tests:'
    $failed | Format-Table -AutoSize | Out-String | Write-Host
    exit 1
}

exit 0
