; ملف تثبيت NASR MARKET PRO لـ Windows (Inno Setup 6).
; البناء: tool\build_release.ps1 (بيبني البرنامج وبيجهز ملفات Windows الناقصة وبيعمل الـ Setup).
#define AppName "NASR MARKET PRO"
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\builds"
#endif

[Setup]
; المعرّف ده لازم يفضل ثابت عشان التحديثات تتسطب فوق النسخة القديمة
AppId={{2D28D104-5367-47FB-95BF-2D40F8A470CB}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=NASR MARKET PRO
DefaultDirName={autopf}\NASR MARKET PRO
DefaultGroupName=NASR MARKET PRO
DisableProgramGroupPage=yes
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputDir={#OutputDir}
OutputBaseFilename=NASR-MARKET-PRO-Setup-{#AppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\nasr_market_pro.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=force
RestartApplications=no

[Languages]
Name: "arabic"; MessagesFile: "compiler:Languages\Arabic.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
arabic.DesktopIcon=أيقونة على سطح المكتب
arabic.AutoStart=تشغيل NASR MARKET PRO تلقائياً عند بدء تشغيل Windows (موصى به إذا كان هذا الجهاز خادم المحل)
arabic.LaunchApp=تشغيل NASR MARKET PRO الآن
english.DesktopIcon=Create a desktop shortcut
english.AutoStart=Start NASR MARKET PRO automatically with Windows (recommended for the shop server)
english.LaunchApp=Launch NASR MARKET PRO now

[Tasks]
Name: "desktopicon"; Description: "{cm:DesktopIcon}"
Name: "autostart"; Description: "{cm:AutoStart}"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\NASR MARKET PRO"; Filename: "{app}\nasr_market_pro.exe"
Name: "{autodesktop}\NASR MARKET PRO"; Filename: "{app}\nasr_market_pro.exe"; Tasks: desktopicon
Name: "{commonstartup}\NASR MARKET PRO"; Filename: "{app}\nasr_market_pro.exe"; Tasks: autostart

[Run]
; Install the Microsoft Visual C++ x64 runtime before launching the app.
Filename: "{app}\vc_redist.x64.exe"; Parameters: "/install /quiet /norestart"; StatusMsg: "Installing Microsoft Visual C++ Runtime..."; Flags: runhidden waituntilterminated
; الـ Firewall: بنسمح للبرنامج بس (مش بورتات مفتوحة لأي حاجة) عشان الموبايلات تتصل بالسيرفر.
; profile=any لأن شبكة الواي فاي في محلات كتير Windows بيعتبرها "عامة".
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""NASR MARKET PRO"""; Flags: runhidden waituntilterminated
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""NASR MARKET PRO"" dir=in action=allow program=""{app}\nasr_market_pro.exe"" enable=yes profile=any remoteip=localsubnet"; Flags: runhidden waituntilterminated
Filename: "{app}\nasr_market_pro.exe"; Description: "{cm:LaunchApp}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""NASR MARKET PRO"""; Flags: runhidden waituntilterminated; RunOnceId: "RemoveFirewallRule"

; بيانات المحل (في AppData) مش بتتمسح مع إلغاء التثبيت، عشان مايضيعش حاجة بالغلط.
