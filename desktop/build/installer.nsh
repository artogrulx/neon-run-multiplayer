; adds the welcome page with the City Run artwork before "choose where to install"
!macro customWelcomePage
  !define MUI_WELCOMEPAGE_TITLE "Welcome to City Run 3D"
  !define MUI_WELCOMEPAGE_TEXT "Setup will put City Run 3D on your computer.$\r$\n$\r$\nYou choose the folder on the next page. The game updates itself in the background after that.$\r$\n$\r$\nClick Next to continue."
  !insertmacro MUI_PAGE_WELCOME
!macroend
