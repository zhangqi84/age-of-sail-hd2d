; 大航海时代Ⅱ RE Windows 安装程序（Inno Setup 7.1 起，线 7，2026-12-09 方案）。
; 由 tools/release/make_installers.py 在 Windows 服务器上调用 ISCC 编译，参数都用 /D 传入：
;   /DAppVer=0.9.0-rc30  显示版本（卸载登记、欢迎页、文件属性的产品版本文字）
;   /DNumVer=0.9.0.30    四段数字版本（setup.exe 文件版本；RC 第四段是 RC 号，正式版 0.9.0.0）
;   /DSrc=<dist\windows> 线 6 make_dist.py 产出的发布目录，只读
;   /DIcon=<app_icon.ico> /DOutDir=<输出目录> /DOutBase=<输出文件名，不带 .exe>
; 本文件要保存为带 BOM 的 UTF-8，否则中文会乱码。
; 存档在 %APPDATA%\Godot\app_userdata\NewKoukai2，不在安装目录下，卸载不删（只在完成后提示位置）。

#ifndef AppVer
  #define AppVer "0.0.0-dev"
#endif
#ifndef NumVer
  #define NumVer "0.0.0.0"
#endif
#ifndef Src
  #define Src "dist\windows"
#endif
#ifndef Icon
  #define Icon "app_icon.ico"
#endif
#ifndef OutDir
  #define OutDir "."
#endif
#ifndef OutBase
  #define OutBase "newkoukai2-" + AppVer + "-windows-setup"
#endif

[Setup]
; AppId 以后各版共用，不能改：新版靠它覆盖安装旧版。
AppId={{C7D0B795-29F6-49B1-A847-D6B023D31D50}
AppName=大航海时代Ⅱ RE
AppVersion={#AppVer}
AppVerName=大航海时代Ⅱ RE {#AppVer}
AppPublisher=NewKoukai2
VersionInfoVersion={#NumVer}
VersionInfoProductVersion={#NumVer}
VersionInfoProductTextVersion={#AppVer}
VersionInfoProductName=大航海时代Ⅱ RE
VersionInfoDescription=大航海时代Ⅱ RE 安装程序
SetupArchitecture=x64
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
; 默认只装给当前用户（%LOCALAPPDATA%\Programs\NewKoukai2），不弹 UAC；第一页可改为所有用户（Program Files）。
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
DefaultDirName={autopf}\NewKoukai2
UsePreviousAppDir=yes
DefaultGroupName={cm:AppTitle}
DisableProgramGroupPage=yes
SetupIconFile={#Icon}
UninstallDisplayIcon={app}\NewKoukai2.exe
UninstallDisplayName={cm:AppTitle}
OutputDir={#OutDir}
OutputBaseFilename={#OutBase}
; art.pck 是 webp、ogv 等已压缩内容，原样存放（见 [Files]）；其余文件 LZMA2。不开固实，安装时不必整块解压。
Compression=lzma2/max
SolidCompression=no
; 压缩后超过 4,200,000,000 字节才必须分卷；2.4 GB 用单个 setup.exe。
DiskSpanning=no
ShowLanguageDialog=auto
LanguageDetectionMethod=uilanguage
WizardStyle=modern
CloseApplications=yes

[Languages]
; 简体、繁体是 Inno Setup 7 自带的官方译本；英文兜底。
Name: "zh_hans"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
Name: "zh_hant"; MessagesFile: "compiler:Languages\ChineseTraditional.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
zh_hans.AppTitle=大航海时代Ⅱ RE
zh_hant.AppTitle=大航海時代Ⅱ RE
en.AppTitle=大航海时代Ⅱ RE
zh_hans.ReadMe=说明
zh_hant.ReadMe=說明
en.ReadMe=说明 README
zh_hans.ReadMeFile=README.txt
zh_hant.ReadMeFile=README.zh_hant.txt
en.ReadMeFile=README.txt
zh_hans.KnownIssues=已知问题
zh_hant.KnownIssues=已知問題
en.KnownIssues=已知问题 Known issues
zh_hans.KnownIssuesFile=known-issues.txt
zh_hant.KnownIssuesFile=known-issues.zh_hant.txt
en.KnownIssuesFile=known-issues.txt
zh_hans.OpenNote=打开说明
zh_hant.OpenNote=開啟說明
en.OpenNote=打开说明 How to open
zh_hans.SavesKept=游戏已卸载。存档没有删除，仍在：%n%n%1%n%n以后重新安装可以接着玩；不再需要时可手动删除这个文件夹。
zh_hant.SavesKept=遊戲已解除安裝。存檔沒有刪除，仍在：%n%n%1%n%n日後重新安裝可以接著玩；不再需要時可手動刪除這個資料夾。
en.SavesKept=The game has been uninstalled. Your saves were kept in:%n%n%1%n%nDelete that folder manually if you no longer need them.

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#Src}\NewKoukai2.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Src}\NewKoukai2.pck"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Src}\art.pck"; DestDir: "{app}"; Flags: ignoreversion nocompression
Source: "{#Src}\audio.pck"; DestDir: "{app}"; Flags: ignoreversion nocompression
Source: "{#Src}\README.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Src}\README.zh_hant.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Src}\known-issues.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Src}\known-issues.zh_hant.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Src}\MANIFEST.txt"; DestDir: "{app}"; Flags: ignoreversion
; README 的未签名放行一节写着“见 how-to-open.txt”，显卡与存档位置也在里面，安装版同样带上（主导 12-09）。
Source: "{#Src}\how-to-open.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Src}\licenses\*"; DestDir: "{app}\licenses"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{cm:AppTitle}"; Filename: "{app}\NewKoukai2.exe"
Name: "{group}\{cm:ReadMe}"; Filename: "{app}\{cm:ReadMeFile}"
Name: "{group}\{cm:KnownIssues}"; Filename: "{app}\{cm:KnownIssuesFile}"
Name: "{group}\{cm:OpenNote}"; Filename: "{app}\how-to-open.txt"
Name: "{group}\{cm:UninstallProgram,{cm:AppTitle}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{cm:AppTitle}"; Filename: "{app}\NewKoukai2.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\NewKoukai2.exe"; Description: "{cm:LaunchProgram,{cm:AppTitle}}"; Flags: nowait postinstall skipifsilent
Filename: "{app}\{cm:ReadMeFile}"; Description: "{cm:ReadMe}"; Flags: postinstall shellexec skipifsilent unchecked

[Code]
// 卸载完成后提示存档位置（存档不在 {app} 下，Inno 本来就不会删它）。
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  SavePath: String;
begin
  if (CurUninstallStep = usPostUninstall) and (not UninstallSilent) then
  begin
    // 注意：Inno 把以“[”开头的行当成节标题，[Code] 里也一样，数组不能另起一行。
    SavePath := ExpandConstant('{userappdata}\Godot\app_userdata\NewKoukai2');
    MsgBox(FmtMessage(CustomMessage('SavesKept'), [SavePath]), mbInformation, MB_OK);
  end;
end;
