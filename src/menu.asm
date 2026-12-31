;
; FILE: menu.asm
;
; DESCRIPTION:
; FighterVex Menu. Opens with Escape and lets the player go on, change between window
; and full screen, play with others, or quit.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"
%include "raylib.inc"

extern BrowserCell
extern DisableCursor
extern DrawRectangle
extern EnableCursor
extern Game_Config
extern GetCharPressed
extern GetClipboardText
extern GetMouseDelta
extern GetMouseY
extern GetRenderHeight
extern GetRenderWidth
extern IsKeyDown
extern IsKeyPressed
extern IsMouseButtonReleased
extern Main_Playing
extern Net_Role
extern Net_Stopped
extern NetCount
extern NetHost
extern NetJoin
extern NetLeave
extern Player_Frames
extern TextFormat
extern ToggleBorderlessWindowed

ENTRY_SCREEN                  equ 1                             ; number of the entry for the full screen
ENTRY_HOST                    equ 2                             ; number of the entry for a game with others
ENTRIES                       equ 5                             ; number of entries
STILL_FRAMES                  equ 30                            ; frames without mouse after a change of the window
MENU_ROWS                     equ 24                            ; rows on the screen
MENU_COLUMN                   equ 4                             ; column of all lines
TITLE_ROW                     equ 7                             ; row of the title
FIRST_ENTRY                   equ 10                            ; row of the first entry
LAST_ROW                      equ 21                            ; row of the number of players
MENU_SHADE                    equ 0xB0000000                    ; black, shows a little of the map
MOST_LETTERS                  equ 60                            ; most letters of an address
LAST_LETTER                   equ 126                           ; last letter that an address can have

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Opens or closes the menu.
;
; @details The mouse belongs to the menu while it is open.
;
; @param   None
; @retval  None
;
Switch_Menu:
.Switch_Menu_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  mov       dword [Menu_Choice], 0                              ; choose the first entry
  mov       dword [Menu_Types], 0                               ; no address is typed
  xor       dword [Menu_Open], 1                                ; change it
  jz        .Switch_Menu_Close                                  ; branch if it is closed now
  call      EnableCursor                                        ; show the mouse
  jmp       .Switch_Menu_Pop_Registers                          ; branch to the end
.Switch_Menu_Close:
  cmp       dword [Main_Playing], 0                             ; test for a map
  je        .Switch_Menu_Pop_Registers                          ; branch if there is none
  call      DisableCursor                                       ; hide the mouse
  mov       dword [Player_Frames], 0                            ; ignore its first way
.Switch_Menu_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Closes the menu.
;
; @details First entry.
;
; @param   None
; @retval  None
;
Go_On:
.Go_On_Start:
  jmp       Switch_Menu                                         ; close it

;
; @brief   Changes between window and full screen.
;
; @details Second entry. The mouse seems to move then, so it is ignored for a while.
;
; @param   None
; @retval  None
;
Change_Screen:
.Change_Screen_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  mov       dword [Menu_Still], STILL_FRAMES                    ; ignore the mouse for a while
  call      ToggleBorderlessWindowed                            ; change the window
  xor       dword [Menu_Full], 1                                ; remember it
.Change_Screen_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Starts or ends a game for others.
;
; @details Third entry. A client leaves the game of the host.
;
; @param   None
; @retval  None
;
Change_Host:
.Change_Host_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  call      Switch_Menu                                         ; close the menu
  cmp       dword [Net_Role], ROLE_ALONE                        ; test for a game with others
  jne       .Change_Host_Leave                                  ; branch if there is one
  xor       ecx, ecx                                            ; everybody can come
  call      NetHost                                             ; start a game for others
  jmp       .Change_Host_Pop_Registers                          ; branch to the end
.Change_Host_Leave:
  lea       rcx, [Net_Stopped]                                  ; load the message
  call      NetLeave                                            ; play alone
.Change_Host_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Lets the player type the address of a host.
;
; @details Fourth entry.
;
; @param   None
; @retval  None
;
Ask_Address:
.Ask_Address_Start:
  mov       dword [Menu_Types], 1                               ; the next keys are letters
  ret                                                           ; return to caller

;
; @brief   Ends the program.
;
; @details Last entry.
;
; @param   None
; @retval  None
;
Quit:
.Quit_Start:
  mov       dword [Menu_Quit], 1                                ; the main loop sees it
  ret                                                           ; return to caller

;
; @brief   Does what the chosen entry says.
;
; @details Every entry has its function.
;
; @param   None
; @retval  None
;
Run_Choice:
.Run_Choice_Start:
  mov       eax, [Menu_Choice]                                  ; load the entry
  lea       rcx, [Menu_Runs]                                    ; load the functions
  jmp       [rcx+rax*8]                                         ; do it

;
; @brief   Chooses an entry with the arrow keys and Enter.
;
; @details Behind the last entry comes the first one.
;
; @param   None
; @retval  None
;
Read_Arrows:
.Read_Arrows_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       ecx, KEY_DOWN                                       ; load the key
  call      IsKeyPressed                                        ; test it
  movzx     ebx, al                                             ; keep the result
  mov       ecx, KEY_UP                                         ; load the other key
  call      IsKeyPressed                                        ; test it
  movzx     eax, al                                             ; extend the result
  sub       ebx, eax                                            ; calculate the direction
  add       ebx, [Menu_Choice]                                  ; add the old entry
  xor       eax, eax                                            ; load the first entry
  cmp       ebx, ENTRIES                                        ; compare with the end
  cmove     ebx, eax                                            ; go to the first one
  mov       eax, ENTRIES-1                                      ; load the last entry
  test      ebx, ebx                                            ; test the entry
  cmovs     ebx, eax                                            ; go to the last one
  mov       [Menu_Choice], ebx                                  ; store it
  mov       ecx, KEY_ENTER                                      ; load the key
  call      IsKeyPressed                                        ; test it
  test      al, al                                              ; test the result
  jz        .Read_Arrows_Pop_Registers                          ; branch if it is not pressed
  call      Run_Choice                                          ; do what it says
.Read_Arrows_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Chooses an entry with the mouse.
;
; @details A mouse that does not move leaves the choice to the arrow keys. It counts
;          down the frames in which the mouse is ignored.
;
; @param   None
; @retval  None
;
Read_Mouse:
.Read_Mouse_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  cmp       dword [Menu_Still], 1                               ; set carry if the count is 0
  adc       dword [Menu_Still], -1                              ; count down to 0
  call      GetRenderHeight                                     ; get height of the window
  mov       ebx, eax                                            ; keep it
  test      ebx, ebx                                            ; test it
  jz        .Read_Mouse_Pop_Registers                           ; branch if the window is hidden
  call      GetMouseY                                           ; get place of the mouse
  xor       edx, edx                                            ; load 0
  test      eax, eax                                            ; test the place
  cmovs     eax, edx                                            ; never above the window
  imul      eax, eax, MENU_ROWS                                 ; multiply by the rows
  div       ebx                                                 ; calculate the row
  sub       eax, FIRST_ENTRY                                    ; subtract the first one
  js        .Read_Mouse_Pop_Registers                           ; branch if it is above
  shr       eax, 1                                              ; every entry has two rows
  cmp       eax, ENTRIES                                        ; compare with the end
  jae       .Read_Mouse_Pop_Registers                           ; branch if it is below
  mov       ebx, eax                                            ; keep the entry
  call      GetMouseDelta                                       ; get way of the mouse
  cmp       dword [Menu_Still], 0                               ; test if it is ignored
  jne       .Read_Mouse_Click                                   ; branch if so
  test      rax, rax                                            ; test the way
  jz        .Read_Mouse_Click                                   ; branch if it did not move
  mov       [Menu_Choice], ebx                                  ; choose the entry
.Read_Mouse_Click:
  mov       ecx, MOUSE_LEFT                                     ; load the left button
  call      IsMouseButtonReleased                               ; test it
  test      al, al                                              ; test the result
  jz        .Read_Mouse_Pop_Registers                           ; branch if it is not released
  mov       [Menu_Choice], ebx                                  ; choose the entry
  call      Run_Choice                                          ; do what it says
.Read_Mouse_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Adds a letter to the address.
;
; @details Only letters that an address can have.
;
; @param   ecx  the letter
; @retval  None
;
Add_Letter:
.Add_Letter_Start:
  cmp       ecx, BLANK                                          ; compare with the blank
  jbe       .Add_Letter_Return                                  ; branch if it is no letter
  cmp       ecx, LAST_LETTER                                    ; compare with the last letter
  ja        .Add_Letter_Return                                  ; branch if it is another kind
  mov       eax, [Menu_Letters]                                 ; load number of letters
  cmp       eax, MOST_LETTERS                                   ; compare with the most
  jae       .Add_Letter_Return                                  ; branch if there is no room
  lea       rdx, [Menu_Address]                                 ; load the address
  mov       [rdx+rax], cl                                       ; store the letter
  mov       byte [rdx+rax+1], 0                                 ; end the text
  inc       dword [Menu_Letters]                                ; count it
.Add_Letter_Return:
  ret                                                           ; return to caller

;
; @brief   Adds the text of the clipboard to the address.
;
; @details Works with Ctrl and V.
;
; @param   None
; @retval  None
;
Paste:
.Paste_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       ecx, KEY_LEFT_CONTROL                               ; load the key
  call      IsKeyDown                                           ; test it
  test      al, al                                              ; test the result
  jz        .Paste_Pop_Registers                                ; branch if it is not held
  mov       ecx, KEY_V                                          ; load the other key
  call      IsKeyPressed                                        ; test it
  test      al, al                                              ; test the result
  jz        .Paste_Pop_Registers                                ; branch if it is not pressed
  call      GetClipboardText                                    ; get the text
  mov       rbx, rax                                            ; keep it
  test      rbx, rbx                                            ; test it
  jz        .Paste_Pop_Registers                                ; branch if there is none
.Paste_Next:
  movzx     ecx, byte [rbx]                                     ; load a letter
  inc       rbx                                                 ; go to the next one
  test      ecx, ecx                                            ; test for the end
  jz        .Paste_Pop_Registers                                ; branch if the text ends
  call      Add_Letter                                          ; add it
  cmp       dword [Menu_Letters], MOST_LETTERS                  ; compare with the most
  jb        .Paste_Next                                         ; repeat for the next one
.Paste_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads the keys while an address is typed.
;
; @details Backspace removes a letter, Enter goes to the host.
;
; @param   None
; @retval  None
;
Read_Letters:
.Read_Letters_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
.Read_Letters_Next:
  call      GetCharPressed                                      ; get a letter
  test      eax, eax                                            ; test it
  jz        .Read_Letters_Paste                                 ; branch if there is no more
  mov       ecx, eax                                            ; load it
  call      Add_Letter                                          ; add it
  jmp       .Read_Letters_Next                                  ; repeat for the next one
.Read_Letters_Paste:
  call      Paste                                               ; test for a pasted text
  mov       ecx, KEY_BACKSPACE                                  ; load the key
  call      IsKeyPressed                                        ; test it
  movzx     eax, al                                             ; extend the result
  mov       ecx, [Menu_Letters]                                 ; load number of letters
  sub       ecx, eax                                            ; remove one
  js        .Read_Letters_Enter                                 ; branch if there is none
  mov       [Menu_Letters], ecx                                 ; store the number
  lea       rdx, [Menu_Address]                                 ; load the address
  mov       byte [rdx+rcx], 0                                   ; end the text
.Read_Letters_Enter:
  mov       ecx, KEY_ENTER                                      ; load the key
  call      IsKeyPressed                                        ; test it
  test      al, al                                              ; test the result
  jz        .Read_Letters_Pop_Registers                         ; branch if it is not pressed
  cmp       dword [Menu_Letters], 0                             ; test the address
  je        .Read_Letters_Pop_Registers                         ; branch if it is empty
  call      Switch_Menu                                         ; close the menu
  lea       rcx, [Menu_Address]                                 ; load the address
  call      NetJoin                                             ; go to the host
.Read_Letters_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Opens and closes the menu with Escape.
;
; @details While an address is typed it goes back to the entries.
;
; @param   None
; @retval  None
;
Read_Escape:
.Read_Escape_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  mov       ecx, KEY_ESCAPE                                     ; load the key
  call      IsKeyPressed                                        ; test it
  test      al, al                                              ; test the result
  jz        .Read_Escape_Pop_Registers                          ; branch if it is not pressed
  cmp       dword [Menu_Types], 0                               ; test for an address
  je        .Read_Escape_Switch                                 ; branch if none is typed
  mov       dword [Menu_Types], 0                               ; go back to the entries
  jmp       .Read_Escape_Pop_Registers                          ; branch to the end
.Read_Escape_Switch:
  call      Switch_Menu                                         ; open or close it
.Read_Escape_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Runs the menu for one frame.
;
; @details Has to run in every frame, also while the menu is closed.
;
; @param   None
; @retval  eax  1 if the menu is open, else 0
;
global MenuUpdate
MenuUpdate:
.MenuUpdate_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  call      Read_Escape                                         ; open or close it
  cmp       dword [Menu_Open], 0                                ; test the menu
  je        .MenuUpdate_Done                                    ; branch if it is closed
  cmp       dword [Menu_Types], 0                               ; test for an address
  je        .MenuUpdate_Entries                                 ; branch if none is typed
  call      Read_Letters                                        ; read the address
  jmp       .MenuUpdate_Done                                    ; branch to the end
.MenuUpdate_Entries:
  call      Read_Arrows                                         ; read the keys
  cmp       dword [Menu_Open], 0                                ; test the menu
  je        .MenuUpdate_Done                                    ; branch if it is closed now
  call      Read_Mouse                                          ; read the mouse
.MenuUpdate_Done:
  mov       eax, [Menu_Open]                                    ; load the result
.MenuUpdate_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Draws one line of the menu.
;
; @details The chosen one is gold.
;
; @param   ecx  number of the entry
; @param   rdx  text
; @retval  None
;
Draw_Entry:
.Draw_Entry_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  mov       r9d, WHITE                                          ; load the usual color
  mov       eax, GOLD                                           ; load color of the chosen one
  cmp       ecx, [Menu_Choice]                                  ; compare with the choice
  cmove     r9d, eax                                            ; use it for the chosen one
  lea       r8d, [rcx*2+FIRST_ENTRY]                            ; calculate the row
  mov       rcx, rdx                                            ; load the text
  mov       edx, MENU_COLUMN                                    ; load the column
  call      BrowserCell                                         ; write it
.Draw_Entry_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Finds the text of an entry.
;
; @details Full screen and the game for others change their text.
;
; @param   ecx  number of the entry
; @retval  rdx  text
;
Name_Entry:
.Name_Entry_Start:
  lea       rax, [Menu_Names]                                   ; load all texts
  mov       rdx, [rax+rcx*8]                                    ; load the right one
  cmp       ecx, ENTRY_HOST                                     ; test for the game with others
  je        .Name_Entry_Host                                    ; branch if it is
  cmp       ecx, ENTRY_SCREEN                                   ; test for the full screen
  jne       .Name_Entry_Return                                  ; branch if it is something else
  lea       rax, [Menu_Screen]                                  ; load the second text
  cmp       dword [Menu_Full], 0                                ; test the screen
  cmovne    rdx, rax                                            ; use it on the full screen
  ret                                                           ; return to caller
.Name_Entry_Host:
  lea       rax, [Menu_Leave]                                   ; load the second text
  cmp       dword [Net_Role], ROLE_ALONE                        ; test for a game with others
  cmovne    rdx, rax                                            ; use it if there is one
.Name_Entry_Return:
  ret                                                           ; return to caller

;
; @brief   Draws all entries.
;
; @details With others the last line counts the players.
;
; @param   None
; @retval  None
;
Draw_Entries:
.Draw_Entries_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  xor       ebx, ebx                                            ; start with the first entry
.Draw_Entries_Next:
  mov       ecx, ebx                                            ; load the number
  call      Name_Entry                                          ; find its text
  mov       ecx, ebx                                            ; load the number
  call      Draw_Entry                                          ; draw it
  inc       ebx                                                 ; go to the next one
  cmp       ebx, ENTRIES                                        ; compare with the end
  jb        .Draw_Entries_Next                                  ; branch if there are more
  cmp       dword [Net_Role], ROLE_HOST                         ; test for a game with others
  jb        .Draw_Entries_Pop_Registers                         ; branch if there is none
  call      NetCount                                            ; count the players
  lea       rcx, [Menu_Players]                                 ; load the text
  mov       edx, eax                                            ; load the number
  mov       r8d, PLAYERS                                        ; load the most
  call      TextFormat                                          ; write the number into it
  mov       rcx, rax                                            ; load the result
  mov       edx, MENU_COLUMN                                    ; load the column
  mov       r8d, LAST_ROW                                       ; load the row
  mov       r9d, GRAY                                           ; load the color
  call      BrowserCell                                         ; write it
.Draw_Entries_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws the address while it is typed.
;
; @details A line at the end shows where the next letter goes.
;
; @param   None
; @retval  None
;
Draw_Address:
.Draw_Address_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  lea       rcx, [Menu_Question]                                ; load the question
  mov       edx, MENU_COLUMN                                    ; load the column
  mov       r8d, FIRST_ENTRY                                    ; load the row
  mov       r9d, WHITE                                          ; load the color
  call      BrowserCell                                         ; write it
  lea       rcx, [Menu_Answer]                                  ; load the form of the answer
  lea       rdx, [Menu_Address]                                 ; load the address
  call      TextFormat                                          ; write it into the text
  mov       rcx, rax                                            ; load the result
  mov       edx, MENU_COLUMN                                    ; load the column
  mov       r8d, FIRST_ENTRY+2                                  ; load the row
  mov       r9d, GOLD                                           ; load the color
  call      BrowserCell                                         ; write it
  lea       rcx, [Menu_Help]                                    ; load the help
  mov       edx, MENU_COLUMN                                    ; load the column
  mov       r8d, FIRST_ENTRY+4                                  ; load the row
  mov       r9d, GRAY                                           ; load the color
  call      BrowserCell                                         ; write it
.Draw_Address_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Draws the menu over the picture.
;
; @details The map stays visible behind it.
;
; @param   None
; @retval  None
;
global MenuDraw
MenuDraw:
.color                        equ 32                            ; place of argument 5, the color
.MenuDraw_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 48                                             ; reserve space on the stack
  call      GetRenderWidth                                      ; get width of the window
  mov       ebx, eax                                            ; keep it
  call      GetRenderHeight                                     ; get height of the window
  mov       r9d, eax                                            ; load it
  mov       r8d, ebx                                            ; load the width
  xor       ecx, ecx                                            ; start at the left
  xor       edx, edx                                            ; start at the top
  mov       dword [rsp+.color], MENU_SHADE                      ; store the color
  call      DrawRectangle                                       ; make the map darker
.MenuDraw_Title:
  mov       rcx, [Game_Config+Config.title]                     ; load name of the game
  lea       rax, [Menu_Title]                                   ; load name of the engine
  test      rcx, rcx                                            ; test the name
  cmovz     rcx, rax                                            ; use the engine if there is none
  mov       edx, MENU_COLUMN                                    ; load the column
  mov       r8d, TITLE_ROW                                      ; load the row
  mov       r9d, GOLD                                           ; load the color
  call      BrowserCell                                         ; write it
  cmp       dword [Menu_Types], 0                               ; test for an address
  jne       .MenuDraw_Address                                   ; branch if one is typed
  call      Draw_Entries                                        ; draw the entries
  jmp       .MenuDraw_Pop_Registers                             ; branch to the end
.MenuDraw_Address:
  call      Draw_Address                                        ; draw the address
.MenuDraw_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

  align     8                                                   ; addresses need multiples of 8
Menu_Runs:
  dq        Go_On, Change_Screen, Change_Host                   ; function of each entry
  dq        Ask_Address, Quit                                   ; function of the last entries
Menu_Names:
  dq        Menu_Go, Menu_Window, Menu_Host                     ; text of each entry
  dq        Menu_Join, Menu_End                                 ; text of the last entries
Menu_Title:
  db        "FighterVex", 0                                     ; name of the engine
Menu_Go:
  db        "Continue", 0                                       ; first entry
Menu_Window:
  db        "Full screen: off", 0                               ; second entry in a window
Menu_Screen:
  db        "Full screen: on", 0                                ; second entry on the full screen
Menu_Host:
  db        "Host a game", 0                                    ; third entry
Menu_Leave:
  db        "Play alone again", 0                               ; third entry with others
Menu_Join:
  db        "Join a game", 0                                    ; fourth entry
Menu_End:
  db        "Quit", 0                                           ; last entry
Menu_Players:
  db        "%d of %d players", 0                               ; last line with others
Menu_Question:
  db        "Address of the host", 0                            ; first line for the address
Menu_Answer:
  db        "%s_", 0                                            ; second line for the address
Menu_Help:
  db        "Enter joins, Esc goes back, Ctrl V pastes", 0      ; third line for the address

;
; Variables.
; The .bss section is used for data that starts as zero.
;
section .bss                                                    ; section of variables

global Menu_Open                                                ; accessible to other modules
global Menu_Quit                                                ; accessible to other modules

Menu_Open:
  resd      1                                                   ; 1 while the menu is open
Menu_Choice:
  resd      1                                                   ; number of the chosen entry
Menu_Full:
  resd      1                                                   ; 1 on the full screen
Menu_Quit:
  resd      1                                                   ; 1 if the player wants to quit
Menu_Still:
  resd      1                                                   ; frames in which the mouse is ignored
Menu_Types:
  resd      1                                                   ; 1 while an address is typed
Menu_Letters:
  resd      1                                                   ; number of letters in the address
Menu_Address:
  resb      MOST_LETTERS+1                                      ; address of a host
