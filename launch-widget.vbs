Option Explicit
Dim shell, root, command
Set shell = CreateObject("WScript.Shell")
root = shell.ExpandEnvironmentStrings("%SystemRoot%")
command = """" & root & "\System32\WindowsPowerShell\v1.0\powershell.exe"" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName) & "\widget.ps1"""
shell.Run command, 0, False

