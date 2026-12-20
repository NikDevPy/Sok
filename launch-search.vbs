Option Explicit
Dim shell, root, command
Set shell = CreateObject("WScript.Shell")
root = shell.ExpandEnvironmentStrings("%SystemRoot%")
command = """" & root & "\System32\WindowsPowerShell\v1.0\powershell.exe"" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName) & "\add-albums.ps1"""
If WScript.Arguments.Count > 0 Then
 Select Case WScript.Arguments(0)
  Case "similar", "surprise"
   command = command & " -ModeName " & WScript.Arguments(0)
 End Select
End If
shell.Run command, 0, False

