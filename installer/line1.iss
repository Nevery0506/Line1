; 출근길 살아남기 Windows 설치 프로그램 (Inno Setup 6)
; 빌드: ISCC.exe /DAppVersion=0.1.0 installer\line1.iss
; 입력: build\windows\Line1.exe (x64), build\windows-arm64\Line1.exe (ARM64) — Godot 내보내기 결과
; 설치하는 PC가 ARM64(Snapdragon 등)면 ARM64 빌드를, 아니면 x64 빌드를 설치한다.
; 출력: dist\Line1_v<버전>_Setup.exe

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#define AppName "출근길 살아남기"
#define AppExeName "Line1.exe"

[Setup]
; AppId는 절대 바꾸지 말 것: 바꾸면 업데이트가 아니라 별도 프로그램으로 설치된다.
AppId={{8E0B7C52-3D5A-4F7E-9C61-2A1B5D7E4F10}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=Line1
AppPublisherURL=https://github.com/Nevery0506/Line1
AppUpdatesURL=https://github.com/Nevery0506/Line1/releases
VersionInfoVersion={#AppVersion}
; 관리자 권한 없이 사용자 폴더에 설치 → 자동 업데이트 때 UAC 창이 뜨지 않는다.
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\Line1
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
DisableDirPage=auto
OutputDir=..\dist
OutputBaseFilename=Line1_v{#AppVersion}_Setup
SetupIconFile=..\assets\icon\icon.ico
UninstallDisplayIcon={app}\icon.ico
UninstallDisplayName={#AppName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
ArchitecturesAllowed=x64compatible or arm64
ArchitecturesInstallIn64BitMode=x64compatible or arm64

[Languages]
#if FileExists(AddBackslash(CompilerPath) + "Languages\Korean.isl")
Name: "korean"; MessagesFile: "compiler:Languages\Korean.isl"
#else
Name: "english"; MessagesFile: "compiler:Default.isl"
#endif

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\build\windows\{#AppExeName}"; DestDir: "{app}"; Check: not IsArm64; Flags: ignoreversion
Source: "..\build\windows-arm64\{#AppExeName}"; DestDir: "{app}"; Check: IsArm64; Flags: ignoreversion
Source: "..\assets\icon\icon.ico"; DestDir: "{app}"; Flags: ignoreversion
; 설치판 표시 파일: 게임의 자동 업데이트 기능이 이 파일이 있을 때만 설치 프로그램을 내려받아 실행한다.
Source: "installed.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExeName}"; IconFilename: "{app}\icon.ico"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; IconFilename: "{app}\icon.ico"; Tasks: desktopicon

[Run]
; 일반 설치: 마지막 화면에 "실행" 체크박스. 자동 업데이트(/SILENT): 설치 후 바로 게임을 다시 실행.
Filename: "{app}\{#AppExeName}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall
