#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

#define RepoRoot AddBackslash(SourcePath) + "..\..\"

#ifndef AppSourceDir
  #define AppSourceDir AddBackslash(RepoRoot) + "build\windows\x64\runner\Release"
#endif

#ifndef AppOutputDir
  #define AppOutputDir AddBackslash(RepoRoot) + "dist"
#endif

#define AppId "{{B7F0D98A-6D0C-4EAA-A63C-9A5E4A9C0F7D}"
#define AppName "Axichat"
#define AppPublisher "Axichat"
#define AppExeName "Axichat.exe"

[Setup]
AppId={#AppId}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#AppPublisher}
AppPublisherURL=https://axi.chat
AppSupportURL=https://axi.chat
AppUpdatesURL=https://github.com/axichat/axichat/releases
DefaultDirName={autopf}\Axichat
DefaultGroupName=Axichat
DisableDirPage=no
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
UsePreviousPrivileges=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
OutputDir={#AppOutputDir}
OutputBaseFilename=axichat-windows-setup
SetupIconFile={#AddBackslash(RepoRoot) + "windows\runner\resources\app_icon.ico"}
UninstallDisplayIcon={app}\{#AppExeName}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
#ifdef WebViewInstaller
Source: "{#WebViewInstaller}"; Flags: dontcopy
#endif
Source: "{#AppSourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Axichat"; Filename: "{app}\{#AppExeName}"; WorkingDir: "{app}"
Name: "{autodesktop}\Axichat"; Filename: "{app}\{#AppExeName}"; Tasks: desktopicon; WorkingDir: "{app}"

[Run]
Filename: "{app}\{#AppExeName}"; Description: "{cm:LaunchProgram,Axichat}"; Flags: nowait postinstall skipifsilent

#ifdef WebViewInstaller
[Code]
function HasWebView(Root: Integer): Boolean;
var
  Version: String;
begin
  Result := RegQueryStringValue(Root,
    'Software\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}',
    'pv', Version) and (Version <> '') and (Version <> '0.0.0.0');
end;

function WebViewAvailable: Boolean;
begin
  Result := HasWebView(HKLM32) or (not IsAdminInstallMode and HasWebView(HKCU32));
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ExitCode: Integer;
begin
  Result := '';
  if WebViewAvailable then Exit;
  ExtractTemporaryFile('WebView2.exe');
  if not Exec(ExpandConstant('{tmp}\WebView2.exe'), '/silent /install', '',
    SW_HIDE, ewWaitUntilTerminated, ExitCode) or
    not WebViewAvailable then
    Result := 'Axichat needs Microsoft Edge WebView2. Connect to the internet and retry, or install the WebView2 Runtime separately.';
end;
#endif
