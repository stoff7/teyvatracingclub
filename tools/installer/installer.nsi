; Teyvat Racing Club — NSIS Modern UI 2 Installer Script
; Per-user installation (no UAC/admin prompt required).

Unicode True
SetCompressor /SOLID lzma

!include "MUI2.nsh"

Name "Teyvat Racing Club"
Caption "Установка Teyvat Racing Club"
OutFile "../../build/TeyvatRacingClub-Setup.exe"
InstallDir "$LOCALAPPDATA\Teyvat Racing Club"
InstallDirRegKey HKCU "Software\TeyvatRacingClub" "InstallDir"
RequestExecutionLevel user

; --- MUI2 Visuals & Copy ---
!define MUI_ABORTWARNING
!define MUI_ICON "trc_installer.ico"
!define MUI_UNICON "trc_installer.ico"

!define MUI_WELCOMEFINISHPAGE_BITMAP "welcome_sidebar.bmp"
!define MUI_UNWELCOMEFINISHPAGE_BITMAP "welcome_sidebar.bmp"

!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_RIGHT
!define MUI_HEADERIMAGE_BITMAP "header_banner.bmp"
!define MUI_HEADERIMAGE_UNBITMAP "header_banner.bmp"

!define MUI_WELCOMEPAGE_TITLE "Добро пожаловать в Teyvat Racing Club"
!define MUI_WELCOMEPAGE_TEXT "Мастер установит игру Teyvat Racing Club на ваш компьютер.$\r$\n$\r$\nПодарок от Тайного Санты на Новый год: сюжетная визуальная новелла и 3D-гонки Формулы-1 по 9 нациям Тейвата.$\r$\n$\r$\nНажмите «Далее», чтобы продолжить."

!define MUI_FINISHPAGE_RUN "$INSTDIR\TeyvatRacingClub.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Запустить Teyvat Racing Club"

; --- Wizard Pages ---
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

; --- Language (must precede VIAddVersionKey using ${LANG_RUSSIAN}) ---
!insertmacro MUI_LANGUAGE "Russian"

; --- PE Version Info ---
VIProductVersion "1.4.0.0"
VIAddVersionKey /LANG=${LANG_RUSSIAN} "ProductName" "Teyvat Racing Club"
VIAddVersionKey /LANG=${LANG_RUSSIAN} "FileDescription" "Установщик Teyvat Racing Club"
VIAddVersionKey /LANG=${LANG_RUSSIAN} "CompanyName" "Teyvat Racing Club"
VIAddVersionKey /LANG=${LANG_RUSSIAN} "LegalCopyright" "Подарок от Тайного Санты на Новый год"
VIAddVersionKey /LANG=${LANG_RUSSIAN} "FileVersion" "1.4.0.0"
VIAddVersionKey /LANG=${LANG_RUSSIAN} "ProductVersion" "1.4.0.0"

; --- Sections ---
Section "Teyvat Racing Club (обязательно)" SecMain
    SectionIn RO
    SetOutPath "$INSTDIR"
    File "../../build/windows/TeyvatRacingClub.exe"
    File /nonfatal "../../build/windows/*.dll"
    File /oname=TeyvatRacingClub.ico "trc_installer.ico"

    WriteUninstaller "$INSTDIR\Uninstall.exe"

    WriteRegStr HKCU "Software\TeyvatRacingClub" "InstallDir" "$INSTDIR"

    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\TeyvatRacingClub" "DisplayName" "Teyvat Racing Club"
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\TeyvatRacingClub" "DisplayVersion" "1.4.0"
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\TeyvatRacingClub" "Publisher" "Teyvat Racing Club"
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\TeyvatRacingClub" "DisplayIcon" "$INSTDIR\TeyvatRacingClub.ico"
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\TeyvatRacingClub" "InstallLocation" "$INSTDIR"
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\TeyvatRacingClub" "UninstallString" "$\"$INSTDIR\Uninstall.exe$\""
    WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\TeyvatRacingClub" "NoModify" 1
    WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\TeyvatRacingClub" "NoRepair" 1
SectionEnd

Section "Ярлык на рабочем столе" SecDesktop
    CreateShortCut "$DESKTOP\Teyvat Racing Club.lnk" "$INSTDIR\TeyvatRacingClub.exe" "" "$INSTDIR\TeyvatRacingClub.ico" 0
SectionEnd

Section "Ярлык в меню «Пуск»" SecStartMenu
    CreateDirectory "$SMPROGRAMS\Teyvat Racing Club"
    CreateShortCut "$SMPROGRAMS\Teyvat Racing Club\Teyvat Racing Club.lnk" "$INSTDIR\TeyvatRacingClub.exe" "" "$INSTDIR\TeyvatRacingClub.ico" 0
    CreateShortCut "$SMPROGRAMS\Teyvat Racing Club\Удалить Teyvat Racing Club.lnk" "$INSTDIR\Uninstall.exe" "" "$INSTDIR\TeyvatRacingClub.ico" 0
SectionEnd

Section -Post
    SectionGetSize ${SecMain} $0
    WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\TeyvatRacingClub" "EstimatedSize" $0
SectionEnd

; --- Section Descriptions ---
!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
    !insertmacro MUI_DESCRIPTION_TEXT ${SecMain} "Основные файлы игры Teyvat Racing Club."
    !insertmacro MUI_DESCRIPTION_TEXT ${SecDesktop} "Создать ярлык игры на рабочем столе."
    !insertmacro MUI_DESCRIPTION_TEXT ${SecStartMenu} "Создать папку с ярлыком игры и деинсталлятором в меню «Пуск»."
!insertmacro MUI_FUNCTION_DESCRIPTION_END

; --- Uninstaller (preserves player saves in %APPDATA%\Godot\app_userdata\Teyvat Racing Club) ---
Section "Uninstall"
    Delete "$INSTDIR\TeyvatRacingClub.exe"
    Delete "$INSTDIR\libEGL.dll"
    Delete "$INSTDIR\libGLESv2.dll"
    Delete "$INSTDIR\d3dcompiler_47.dll"
    Delete "$INSTDIR\TeyvatRacingClub.ico"
    Delete "$INSTDIR\Uninstall.exe"
    RMDir "$INSTDIR"

    Delete "$DESKTOP\Teyvat Racing Club.lnk"
    Delete "$SMPROGRAMS\Teyvat Racing Club\Teyvat Racing Club.lnk"
    Delete "$SMPROGRAMS\Teyvat Racing Club\Удалить Teyvat Racing Club.lnk"
    RMDir "$SMPROGRAMS\Teyvat Racing Club"

    DeleteRegKey HKCU "Software\TeyvatRacingClub"
    DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\TeyvatRacingClub"
SectionEnd
