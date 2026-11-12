' ============================================================
'  ZARI_Watchdog.vbs  (v2 — heartbeat-aware)
'  Runs hidden. Every 3 minutes it checks:
'    1. Is ZariBackend.exe running at all?
'    2. If yes, is the .heartbeat file fresh (< 8 min)?
'  If the process is missing OR the heartbeat is stale (hung),
'  it force-kills and restarts ZariBackend.exe.
'  Placed in Startup folder — guarantees the collector NEVER stops.
' ============================================================

On Error Resume Next ' <-- CRITICAL: never let a transient error kill the watchdog

Dim exePath
exePath = "ZARI_EXE_PATH_PLACEHOLDER"

Dim shell, fso
Set shell = CreateObject("WScript.Shell")
Set fso   = CreateObject("Scripting.FileSystemObject")

' Resolve the exe path — if missing, wait and retry (USB drive, slow boot, etc.)
Dim retries
retries = 0
Do While Not fso.FileExists(exePath) And retries < 10
    WScript.Sleep 30000 ' wait 30s
    retries = retries + 1
Loop
If Not fso.FileExists(exePath) Then WScript.Quit

Dim workDir
workDir = fso.GetParentFolderName(exePath)

' Heartbeat file lives next to the CSV, in the REAL Documents folder.
' SpecialFolders follows OneDrive / folder redirection, exactly like the
' engine's Environment.SpecialFolder.MyDocuments. (v2 used %USERPROFILE%\Documents:
' with Documents redirected to OneDrive it never saw the heartbeat and killed
' the healthy engine every 3 minutes.)
Dim docsPath, heartbeatPath
docsPath      = shell.SpecialFolders("MyDocuments") & "\ZARI_Data"
heartbeatPath = docsPath & "\.heartbeat"

' Max age in minutes before we consider the process "hung"
Const MAX_HEARTBEAT_AGE_MIN = 8

Do While True
    Err.Clear

    ' --- Step 1: Is ZariBackend.exe in the process list? ---
    Dim running
    running = False

    Dim objWMI, colProcesses
    Set objWMI = GetObject("winmgmts:\\.\root\cimv2")
    If Not objWMI Is Nothing Then
        Set colProcesses = objWMI.ExecQuery("SELECT Name FROM Win32_Process WHERE Name = 'ZariBackend.exe'")
        If Err.Number = 0 And Not colProcesses Is Nothing Then
            If colProcesses.Count > 0 Then
                running = True
            End If
        End If
        Err.Clear
        Set colProcesses = Nothing
        Set objWMI = Nothing
    End If
    Err.Clear

    ' --- Step 2: If running, check if the heartbeat is fresh ---
    Dim heartbeatStale
    heartbeatStale = False

    If running Then
        If fso.FileExists(heartbeatPath) Then
            Dim hbFile, lastMod, ageMins
            Set hbFile = fso.GetFile(heartbeatPath)
            lastMod = hbFile.DateLastModified
            ageMins = DateDiff("n", lastMod, Now)
            Set hbFile = Nothing
            Err.Clear

            If ageMins > MAX_HEARTBEAT_AGE_MIN Then
                heartbeatStale = True
            End If
        Else
            ' No heartbeat file at all — treat as stale/hung
            heartbeatStale = True
        End If
    End If
    Err.Clear

    ' --- Step 3: Act ---
    If heartbeatStale Then
        ' Process exists but is hung — force kill first
        shell.Run "taskkill /F /IM ZariBackend.exe", 0, True
        Err.Clear
        WScript.Sleep 2000
        running = False
    End If

    If Not running Then
        ' Start ZariBackend.exe hidden (0 = SW_HIDE)
        shell.Run Chr(34) & exePath & Chr(34), 0, False
        Err.Clear
    End If

    ' Wait 3 minutes (180000 ms)
    WScript.Sleep 180000
Loop
