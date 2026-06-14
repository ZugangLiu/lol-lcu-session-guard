Option Explicit

Dim shell, fso, scriptDir, ps1Path, args
Set shell = CreateObject("Shell.Application")
Set fso = CreateObject("Scripting.FileSystemObject")

scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
ps1Path = fso.BuildPath(scriptDir, "LoLSessionGuard.ps1")
args = "-NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File " & Chr(34) & ps1Path & Chr(34)

shell.ShellExecute "powershell.exe", args, scriptDir, "runas", 0
