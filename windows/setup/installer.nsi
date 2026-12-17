; Flarmony-Setup.exe: Flarmony on Windows in one run (NSIS 3, built on Linux with makensis; 64-bit, so System32 is the
; real one and wsl.exe is found). It asks the owner's name and AI tools, puts the setup scripts in place and starts
; setup\setup.ps1 (hidden console), whose window shows setup-work.ps1's steps: WSL 2, Ubuntu, the tools and their
; logins, Flarmony, the app. The installer closes itself once that window starts.
; Saved as UTF-8 with a BOM (makensis reads Turkish text right only with it).
Unicode true
Target amd64-unicode
!define VERSION "0.4.2"
!define UNINST "Software\Microsoft\Windows\CurrentVersion\Uninstall\Flarmony"
!define PS "$WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"

Name "Flarmony"
OutFile "Flarmony-Setup.exe"
InstallDir "$LOCALAPPDATA\Programs\Flarmony"
RequestExecutionLevel user
AutoCloseWindow true
SetCompressor /SOLID lzma
BrandingText "Flarmony ${VERSION}"
VIProductVersion "${VERSION}.0"
VIAddVersionKey /LANG=1033 "ProductName" "Flarmony"
VIAddVersionKey /LANG=1033 "FileDescription" "Flarmony setup"
VIAddVersionKey /LANG=1033 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=1033 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=1033 "LegalCopyright" "MIT"

!include "MUI2.nsh"
!include "nsDialogs.nsh"
!include "LogicLib.nsh"
!include "WordFunc.nsh"

!define MUI_ICON "flarmony.ico"
!define MUI_UNICON "flarmony.ico"
!define MUI_ABORTWARNING

Var Dlg
Var NameField
Var ClaudeBox
Var CodexBox
Var GitHubBox
Var GitHub
Var Owner
Var Tools
Var LangArg

!define MUI_WELCOMEPAGE_TITLE "$(WelcomeTitle)"
!define MUI_WELCOMEPAGE_TEXT "$(WelcomeText)"
!insertmacro MUI_PAGE_WELCOME
Page custom ChoicesShow ChoicesLeave
!insertmacro MUI_PAGE_INSTFILES
!define MUI_UNCONFIRMPAGE_TEXT_TOP "$(UnText)"
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "Turkish"
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_RESERVEFILE_LANGDLL

LangString WelcomeTitle ${LANG_TURKISH} "Flarmony kurulumu"
LangString WelcomeTitle ${LANG_ENGLISH} "Flarmony setup"
LangString WelcomeText ${LANG_TURKISH} "Bu kurulum Flarmony'yi bu bilgisayara kurar: WSL 2 ve Ubuntu (Windows'un içinde çalışan Linux; ayrıca açman gerekmez), seçtiğin yapay zekâ araçları, Flarmony ve uygulaması.$\r$\n$\r$\nSenden istenecekler: gerekirse bir yönetici onayı ve bir yeniden başlatma; tarayıcıda seçtiğin araçlara birer kez giriş (GitHub'ı bağlamayı seçersen ona da).$\r$\n$\r$\nSüre: internet hızına göre yaklaşık 10-30 dakika."
LangString WelcomeText ${LANG_ENGLISH} "This sets Flarmony up on this computer: WSL 2 and Ubuntu (the Linux that runs inside Windows; you never open it yourself), the AI tools you choose, Flarmony and its app.$\r$\n$\r$\nWhat it needs from you: an administrator approval and a restart if needed; one login each, in the browser, to the tools you choose (and to GitHub, if you choose to connect it).$\r$\n$\r$\nTime: about 10-30 minutes, depending on your connection."
LangString ChoicesTitle ${LANG_TURKISH} "Seçimlerin"
LangString ChoicesTitle ${LANG_ENGLISH} "Your choices"
LangString ChoicesSub ${LANG_TURKISH} "Adın ve kullanacağın yapay zekâ araçları"
LangString ChoicesSub ${LANG_ENGLISH} "Your name and the AI tools you will use"
LangString NameLabel ${LANG_TURKISH} "Adın (sorular sana bu adla gelir; tek kelime):"
LangString NameLabel ${LANG_ENGLISH} "Your name (questions reach you under it; one word):"
LangString ToolsLabel ${LANG_TURKISH} "Hangi yapay zekâ araçlarını kullanacaksın? En az biri. Her proje kendi aracını sonra Ayarlar'da seçer."
LangString ToolsLabel ${LANG_ENGLISH} "Which AI tools will you use? At least one. Each project picks its own later, in its Settings."
LangString ClaudeText ${LANG_TURKISH} "Claude Code (Claude hesabıyla giriş)"
LangString ClaudeText ${LANG_ENGLISH} "Claude Code (log in with your Claude account)"
LangString CodexText ${LANG_TURKISH} "Codex (ChatGPT hesabıyla giriş)"
LangString CodexText ${LANG_ENGLISH} "Codex (log in with your ChatGPT account)"
LangString NextText ${LANG_TURKISH} "Kur'a basınca kurulum penceresi açılır; adımlar, girişler ve sorular orada."
LangString GitHubText ${LANG_TURKISH} "GitHub hesabımı bağla (isteğe bağlı)"
LangString GitHubHint ${LANG_TURKISH} "Projelerini GitHub'a göndermek (push) ve CI için. Bağlamazsan Flarmony yine çalışır; sonra kurulumu yeniden çalıştırıp bağlayabilirsin."
LangString NextText ${LANG_ENGLISH} "When you press Install, the setup window opens; the steps, the logins and the questions are there."
LangString GitHubText ${LANG_ENGLISH} "Connect my GitHub account (optional)"
LangString GitHubHint ${LANG_ENGLISH} "To push your projects to GitHub and for CI. Without it Flarmony works all the same; you can run the setup again later to connect it."
LangString NeedTool ${LANG_TURKISH} "En az bir araç seç: Claude Code ya da Codex."
LangString NeedTool ${LANG_ENGLISH} "Choose at least one tool: Claude Code or Codex."
LangString NeedName ${LANG_TURKISH} "Adını yaz."
LangString NeedName ${LANG_ENGLISH} "Type your name."
LangString SetupLink ${LANG_TURKISH} "Flarmony kurulumu"
LangString SetupLink ${LANG_ENGLISH} "Flarmony setup"
LangString UnText ${LANG_TURKISH} "Flarmony uygulaması ve kurulum dosyaları kaldırılır. WSL, Ubuntu ve içindeki Flarmony (~/flarmony, projeler) olduğu gibi kalır."
LangString UnText ${LANG_ENGLISH} "The Flarmony app and the setup files are removed. WSL, Ubuntu and Flarmony inside it (~/flarmony, your projects) stay as they are."

Function .onInit
  !insertmacro MUI_LANGDLL_DISPLAY
FunctionEnd

Function un.onInit
  !insertmacro MUI_UNGETLANGUAGE
FunctionEnd

Function ChoicesShow
  !insertmacro MUI_HEADER_TEXT "$(ChoicesTitle)" "$(ChoicesSub)"
  nsDialogs::Create 1018
  Pop $Dlg
  ${If} $Dlg == error
    Abort
  ${EndIf}
  ${NSD_CreateLabel} 0 0 100% 12u "$(NameLabel)"
  Pop $0
  ${If} $Owner == ""
    ReadEnvStr $Owner USERNAME
  ${EndIf}
  ${NSD_CreateText} 0 13u 60% 12u "$Owner"
  Pop $NameField
  ${NSD_CreateLabel} 0 34u 100% 20u "$(ToolsLabel)"
  Pop $0
  ${NSD_CreateCheckbox} 0 56u 100% 12u "$(ClaudeText)"
  Pop $ClaudeBox
  ${NSD_Check} $ClaudeBox
  ${NSD_CreateCheckbox} 0 70u 100% 12u "$(CodexText)"
  Pop $CodexBox
  ${NSD_CreateCheckbox} 0 88u 100% 12u "$(GitHubText)"
  Pop $GitHubBox
  ${If} $GitHub == "1"
    ${NSD_Check} $GitHubBox
  ${EndIf}
  ${NSD_CreateLabel} 12u 101u 95% 18u "$(GitHubHint)"
  Pop $0
  ${NSD_CreateLabel} 0 122u 100% 16u "$(NextText)"
  Pop $0
  nsDialogs::Show
FunctionEnd

Function ChoicesLeave
  ${NSD_GetText} $NameField $Owner
  ${WordReplace} "$Owner" '"' "" "+" $Owner
  ${WordReplace} "$Owner" " " "" "+" $Owner
  ${If} $Owner == ""
    MessageBox MB_ICONEXCLAMATION "$(NeedName)"
    Abort
  ${EndIf}
  StrCpy $Tools ""
  ${NSD_GetState} $ClaudeBox $1
  ${If} $1 == ${BST_CHECKED}
    StrCpy $Tools "claude"
  ${EndIf}
  ${NSD_GetState} $CodexBox $2
  ${If} $2 == ${BST_CHECKED}
    ${If} $Tools == ""
      StrCpy $Tools "codex"
    ${Else}
      StrCpy $Tools "$Tools,codex"
    ${EndIf}
  ${EndIf}
  ${If} $Tools == ""
    MessageBox MB_ICONEXCLAMATION "$(NeedTool)"
    Abort
  ${EndIf}
  StrCpy $GitHub "0"
  ${NSD_GetState} $GitHubBox $3
  ${If} $3 == ${BST_CHECKED}
    StrCpy $GitHub "1"
  ${EndIf}
FunctionEnd

Section "Flarmony"
  SetOutPath "$INSTDIR\setup"
  File "setup.ps1"
  File "setup-work.ps1"
  File "setup-admin.ps1"
  File "setup-root.sh"
  File "setup-user.sh"
  ; the app comes with the setup (17 Dec, the owner: GitHub is not a must); built without it, the setup downloads it
  RMDir /r "$INSTDIR\setup\app"
!if /FileExists "app\flarmony_desktop.exe"
  SetOutPath "$INSTDIR\setup\app"
  File /r "app\*.*"
!endif
  SetOutPath "$INSTDIR"
  File "flarmony.ico"
  WriteUninstaller "$INSTDIR\uninstall.exe"
  WriteRegStr HKCU "${UNINST}" "DisplayName" "Flarmony"
  WriteRegStr HKCU "${UNINST}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegStr HKCU "${UNINST}" "DisplayIcon" "$INSTDIR\flarmony.ico"
  WriteRegStr HKCU "${UNINST}" "Publisher" "Flarmony"
  WriteRegStr HKCU "${UNINST}" "DisplayVersion" "${VERSION}"
  WriteRegDWORD HKCU "${UNINST}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINST}" "NoRepair" 1
  CreateShortCut "$SMPROGRAMS\$(SetupLink).lnk" "${PS}" '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "$INSTDIR\setup\setup.ps1" -Resume' "$INSTDIR\flarmony.ico"
  StrCpy $LangArg "en"
  ${If} $LANGUAGE == ${LANG_TURKISH}
    StrCpy $LangArg "tr"
  ${EndIf}
  Exec '"${PS}" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "$INSTDIR\setup\setup.ps1" -Lang $LangArg -Owner "$Owner" -Tools $Tools -GitHub $GitHub'
SectionEnd

Section "Uninstall"
  Delete "$SMPROGRAMS\Flarmony.lnk"
  Delete "$SMPROGRAMS\Flarmony kurulumu.lnk"
  Delete "$SMPROGRAMS\Flarmony setup.lnk"
  RMDir /r "$INSTDIR\app"
  RMDir /r "$INSTDIR\setup"
  Delete "$INSTDIR\flarmony.ico"
  Delete "$INSTDIR\uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${UNINST}"
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\RunOnce" "FlarmonySetup"
SectionEnd
