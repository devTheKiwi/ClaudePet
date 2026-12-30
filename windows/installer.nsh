; 설치하거나 지우기 전에, 켜져 있는 펫을 먼저 끈다. (끌 때 따로 저장할 것은 없다)
;
; electron-builder 24.13.3 의 기본 방식은 명령 속 %SYSTEMROOT% 를 풀지 못해 펫을 찾지도 끄지도 못한다.
; 그래서 펫이 켜진 채 업데이트하면 옛 파일을 못 지우고 멈췄다. (25 버전부터는 고쳐져 있다)
!macro customCheckAppRunning
  nsExec::Exec `"$SYSDIR\taskkill.exe" /f /im "${APP_EXECUTABLE_FILENAME}"`
  Pop $R0
  ${if} $R0 == 0
    Sleep 1000   ; 쓰던 파일이 풀릴 때까지
  ${endif}
!macroend
