[Setup]
AppId=NikDevPy.Sok
AppName={cm:Product}
AppVersion={#Version}
AppPublisher=NikDevPy
DefaultDirName={code:InstallFolder}
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ShowLanguageDialog=yes
UsePreviousLanguage=no
WizardStyle=modern
SetupIconFile=Sok.ico
UninstallDisplayIcon={app}\Sok.ico
OutputDir=dist
OutputBaseFilename=Sok-Setup
CloseApplications=no
Uninstallable=not Staging
DisableDirPage=no
[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"
[CustomMessages]
en.Product=Sok
ru.Product=Сок
en.Busy=Close Sok and wait for album search to finish.
ru.Busy=Закройте Сок и дождитесь завершения поиска альбомов.
[Files]
Source: "{#Payload}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs
[Icons]
Name: "{userdesktop}\{cm:Product}"; Filename: "{sys}\wscript.exe"; Parameters: """{app}\launch-widget.vbs"""; WorkingDir: "{app}"; IconFilename: "{app}\Sok.ico"; Check: InstallLinks
Name: "{userstartup}\{cm:Product}"; Filename: "{sys}\wscript.exe"; Parameters: """{app}\launch-widget.vbs"""; WorkingDir: "{app}"; IconFilename: "{app}\Sok.ico"; Check: InstallLinks
[Run]
Filename: "{sys}\wscript.exe"; Parameters: """{app}\launch-widget.vbs"""; Flags: nowait runhidden; Check: InstallLinks
[Code]
function Staging: Boolean;
begin
  Result := ExpandConstant('{param:STAGE|0}') = '1';
end;
function InstallLinks: Boolean;
begin
  Result := not Staging and (ExpandConstant('{param:UPDATE|0}') <> '1');
end;
function InstallFolder(Param: String): String;
begin
  Result := ExpandConstant('{localappdata}\Sok');
  if not FileExists(Result + '\widget.ps1') and FileExists('C:\FridayRecords\widget.ps1')
     and FileExists('C:\FridayRecords\Sok.ico') then Result := 'C:\FridayRecords';
end;
function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  if not Staging and (CheckForMutexes('Local\FridayRecords.Widget') or CheckForMutexes('Local\FridayRecords.Search')) then
    Result := CustomMessage('Busy');
end;
procedure CurStepChanged(Step: TSetupStep);
var P: String;
begin
  if Step = ssPostInstall then begin
    P := ExpandConstant('{app}\albums.json');
    if not FileExists(P) then SaveStringToFile(P, '{"albums":[]}', False);
    P := ExpandConstant('{app}\language.txt');
    if not FileExists(P) and not FileExists(ExpandConstant('{app}\settings.json')) then
      SaveStringToFile(P, ActiveLanguage, False);
  end;
end;

