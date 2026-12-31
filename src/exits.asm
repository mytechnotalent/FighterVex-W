;
; FILE: exits.asm
;
; DESCRIPTION:
; FighterVex Exits. Watches the exits that Ultimate Doom Builder put on the map,
; shows the result and goes to the next map.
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
extern DrawRectangle
extern Enemies_Killed
extern Enemies_Total
extern EventFinish
extern EventGo
extern Game_Options
extern Health_Dead
extern HealthStart
extern IsKeyPressed
extern KeysMay
extern Map_Line_Count
extern Map_Lines
extern MapEnter
extern Menu_Open
extern MoverHand
extern MoverTrigger
extern Net_Role
extern Player_Body
extern Player_Time
extern Player_View
extern SoundPlay
extern SwitchPress
extern TextFormat
extern Trace_From
extern Trace_Part
extern Trace_Way
extern TraceCross
extern View_Height
extern View_Width
extern WadFind
extern WadGetLump
extern WeaponStart

EXIT_USE                      equ 11                            ; line: use it to finish the map
EXIT_USE_SECRET               equ 51                            ; line: use it to go to the secret map
EXIT_WALK                     equ 52                            ; line: walk over it to finish the map
EXIT_WALK_SECRET              equ 124                           ; line: walk over it to go to the secret map
RIGHT                         equ 12                            ; place of the axis to the right behind the eye
SHADE                         equ 0xC0000000                    ; black, a little clear
COLUMN                        equ 4                             ; column of the result

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Finds the name of the next map.
;
; @details MAP01 to MAP32 and E1M1 to E4M9 follow the order of the old games.
;
; @param   rcx  packed name of the map
; @param   edx  1 for the secret exit, else 0
; @retval  rax  packed name of the next map, or 0 after the last one
;
global ExitNext
ExitNext:
.ExitNext_Start:
  mov       rax, rcx                                            ; copy the name
  and       eax, 0xFFFFFF                                       ; keep three letters
  cmp       eax, "MAP"                                          ; compare with the usual names
  jne       .ExitNext_Episode                                   ; branch if it has another one
.ExitNext_Number:
  shr       rcx, 24                                             ; keep both digits
  movzx     eax, cl                                             ; load the first digit
  sub       eax, '0'                                            ; make a number of it
  imul      eax, eax, 10                                        ; it counts ten times
  movzx     ecx, ch                                             ; load the second digit
  lea       eax, [rax+rcx-'0']                                  ; add it
  lea       ecx, [rax+1]                                        ; load number of the next map
  cmp       eax, 30                                             ; compare with the last map
  je        .ExitNext_None                                      ; branch if the game is over
  cmp       eax, 99                                             ; compare with the last name
  jae       .ExitNext_None                                      ; branch if there is no such name
  mov       r8d, 16                                             ; load the map behind both secret ones
  cmp       eax, 31                                             ; compare with the first secret map
  cmove     ecx, r8d                                            ; go back from there
  cmp       eax, 32                                             ; compare with the second secret map
  cmove     ecx, r8d                                            ; go back from there
  test      edx, edx                                            ; test for the secret exit
  jz        .ExitNext_Name                                      ; branch if it is the usual one
  mov       r8d, 31                                             ; load the first secret map
  cmp       eax, 15                                             ; compare with the map that leads there
  cmove     ecx, r8d                                            ; go there
  mov       r8d, 32                                             ; load the second secret map
  cmp       eax, 31                                             ; compare with the first secret map
  cmove     ecx, r8d                                            ; go there
.ExitNext_Name:
  mov       eax, ecx                                            ; load the number
  xor       edx, edx                                            ; clear the upper half
  mov       ecx, 10                                             ; load the number of digits
  div       ecx                                                 ; cut the number into digits
  shl       edx, 8                                              ; move the second digit behind the first one
  lea       eax, [rax+rdx+'00']                                 ; make letters of both
  shl       rax, 24                                             ; move them behind the name
  or        rax, "MAP"                                          ; add the name
  ret                                                           ; return to caller
.ExitNext_Episode:
  mov       eax, ecx                                            ; load the name
  and       eax, 0x00FF00FF                                     ; keep two letters
  cmp       eax, 0x004D0045                                     ; compare with E and M
  jne       .ExitNext_None                                      ; branch if it has another form
  mov       rax, rcx                                            ; load the name
  shr       eax, 24                                             ; load number of the map
  mov       r8d, '9'                                            ; load the secret map
  test      edx, edx                                            ; test for the secret exit
  jnz       .ExitNext_Store                                     ; branch if it is used
  cmp       eax, '8'                                            ; compare with the last map
  je        .ExitNext_None                                      ; branch if the episode is over
  lea       r8d, [rax+1]                                        ; load the next map
  jb        .ExitNext_Store                                     ; branch if it is a usual map
  movzx     eax, ch                                             ; load number of the episode
  sub       eax, '1'                                            ; count from 0
  cmp       eax, 3                                              ; compare with the last episode
  ja        .ExitNext_None                                      ; branch if there is no such episode
  lea       r8, [Exit_Back]                                     ; load the way back from secret maps
  movzx     r8d, byte [r8+rax]                                  ; load the map
.ExitNext_Store:
  and       ecx, 0x00FFFFFF                                     ; remove the old map
  shl       r8d, 24                                             ; move the new one to its place
  mov       eax, ecx                                            ; load the name
  or        eax, r8d                                            ; add the new map
  ret                                                           ; return to caller
.ExitNext_None:
  xor       eax, eax                                            ; load result, no map
  ret                                                           ; return to caller

;
; @brief   Looks for a map in the WAD files of this game.
;
; @details Maps of the WAD with shared pictures do not belong to the game, so
;          the file must not be an earlier one than that of this map.
;
; @param   rcx  packed name, or 0
; @retval  eax  1 if the map is there, else 0
;
Find_Map:
.Find_Map_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  xor       eax, eax                                            ; load result, no map
  test      rcx, rcx                                            ; test the name
  jz        .Find_Map_Pop_Registers                             ; branch if there is none
  call      WadFind                                             ; find the lump
  mov       ecx, eax                                            ; load number of the lump
  call      WadGetLump                                          ; get the lump
  test      rax, rax                                            ; test the lump
  jz        .Find_Map_Pop_Registers                             ; branch if there is none
  mov       ebx, [rax+Lump.file]                                ; keep number of its file
  mov       rcx, [Game_Options+Options.map]                     ; load name of this map
  call      WadFind                                             ; find the lump
  mov       ecx, eax                                            ; load number of the lump
  call      WadGetLump                                          ; get the lump
  test      rax, rax                                            ; test the lump
  jz        .Find_Map_Pop_Registers                             ; branch if there is none
  xor       ecx, ecx                                            ; load result, no map
  cmp       ebx, [rax+Lump.file]                                ; compare both files
  setae     cl                                                  ; set result if it is not an earlier one
  mov       eax, ecx                                            ; load the result
.Find_Map_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finishes the map.
;
; @details Without a next map the game is over and starts again.
;
; @param   ecx  1 for the secret exit, else 0
; @retval  None
;
global ExitFinish
ExitFinish:
.ExitFinish_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  jne       .ExitFinish_Next                                    ; branch if nobody has to know
  mov       ebx, ecx                                            ; keep the exit
  call      EventFinish                                         ; tell the others
  mov       ecx, ebx                                            ; load the exit
.ExitFinish_Next:
  mov       edx, ecx                                            ; load the kind of exit
  mov       rcx, [Game_Options+Options.map]                     ; load name of the map
  call      ExitNext                                            ; get the next one
  mov       rbx, rax                                            ; keep it
  mov       rcx, rax                                            ; load the name
  call      Find_Map                                            ; look for it
  xor       ecx, ecx                                            ; load no map
  test      eax, eax                                            ; test result
  cmovz     rbx, rcx                                            ; there is none
  mov       [Exit_Map], rbx                                     ; store the next map
  mov       dword [Exit_Shown], 1                               ; show the result
  mov       rcx, "DSSWTCHX"                                     ; load sound of a switch
  call      SoundPlay                                           ; play it
.ExitFinish_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finishes the map for everybody.
;
; @details A client asks the host, because only one of two exits can count.
;
; @param   ecx  1 for the secret exit, else 0
; @retval  None
;
Ask_Finish:
.Ask_Finish_Start:
  cmp       dword [Net_Role], ROLE_CLIENT                       ; test for a client
  je        EventFinish                                         ; branch if the host has to do it
  jmp       ExitFinish                                          ; finish it here

;
; @brief   Tests if the player walked over an exit.
;
; @details Uses the way since the last frame, so no exit is too thin.
;
; @param   None
; @retval  None
;
Walk_Exits:
.Walk_Exits_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
.Walk_Exits_Way:
  movq      xmm0, [Exit_Old]                                    ; load the old place
  movq      xmm1, [Player_Body+Body.x]                          ; load the new place
  movq      [Exit_Old], xmm1                                    ; keep it for the next frame
  movq      [Trace_From], xmm0                                  ; start at the old place
  subps     xmm1, xmm0                                          ; calculate the way
  movq      [Trace_Way], xmm1                                   ; store it
  mov       eax, [Exit_One]                                     ; load the whole way
  mov       [Trace_Part], eax                                   ; use all of it
  mov       rbx, [Map_Lines]                                    ; load the first line
  mov       esi, [Map_Line_Count]                               ; load number of lines
.Walk_Exits_Next:
  sub       esi, 1                                              ; count down
  js        .Walk_Exits_Pop_Registers                           ; branch if all are tested
  mov       rcx, rbx                                            ; load the line
  add       rbx, MapLine_size                                   ; go to the next line
  cmp       dword [rcx+MapLine.special], 0                      ; test if it does anything
  je        .Walk_Exits_Next                                    ; branch if it does not
  call      TraceCross                                          ; test the way
  test      eax, eax                                            ; test result
  jz        .Walk_Exits_Next                                    ; branch if the player did not cross it
  lea       rcx, [rbx-MapLine_size]                             ; load the line
  xor       eax, eax                                            ; load the usual exit
  cmp       dword [rcx+MapLine.special], EXIT_WALK              ; compare with an exit
  je        .Walk_Exits_Finish                                  ; branch if it is one
  inc       eax                                                 ; load the secret exit
  cmp       dword [rcx+MapLine.special], EXIT_WALK_SECRET       ; compare with a secret exit
  je        .Walk_Exits_Finish                                  ; branch if it is one
  mov       edx, MOVER_WALK                                     ; it was walked over
  call      MoverTrigger                                        ; start lifts and doors
  jmp       .Walk_Exits_Next                                    ; repeat for the next line
.Walk_Exits_Finish:
  mov       ecx, eax                                            ; load the kind of exit
  call      Ask_Finish                                          ; finish the map
.Walk_Exits_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests if a line stops the hand of the player.
;
; @details Walls, exit switches, lifts and doors do.
;
; @param   rcx  line
; @retval  eax  0 if the hand goes through, else 1
;
Stops_Hand:
.Stops_Hand_Start:
  sub       rsp, 40                                             ; reserve shadow space
  mov       eax, 1                                              ; load result, it stops the hand
  cmp       dword [rcx+MapLine.back], -1                        ; test for a wall
  je        .Stops_Hand_Return                                  ; branch if it is one
  cmp       dword [rcx+MapLine.special], EXIT_USE               ; compare with an exit
  je        .Stops_Hand_Return                                  ; branch if it is one
  cmp       dword [rcx+MapLine.special], EXIT_USE_SECRET        ; compare with a secret exit
  je        .Stops_Hand_Return                                  ; branch if it is one
  call      MoverHand                                           ; test for a lift or a door
.Stops_Hand_Return:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Uses the switch in front of the player.
;
; @details Only the nearest line counts, and only from its right side.
;
; @param   None
; @retval  None
;
Use_Exit:
.Use_Exit_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
.Use_Exit_Way:
  mov       rax, [Player_Body+Body.x]                           ; load place of the player
  mov       [Trace_From], rax                                   ; start there
  movss     xmm0, [Player_View+RIGHT+4]                         ; load minus X of forward
  mulss     xmm0, [Exit_Back_Reach]                             ; calculate the way along X
  movss     [Trace_Way], xmm0                                   ; store it
  movss     xmm0, [Player_View+RIGHT]                           ; load Y of forward
  mulss     xmm0, [Exit_Reach]                                  ; calculate the way along Y
  movss     [Trace_Way+4], xmm0                                 ; store it
  mov       eax, [Exit_One]                                     ; load the whole way
  mov       [Trace_Part], eax                                   ; use all of it
  xor       edi, edi                                            ; nothing is found yet
  mov       rbx, [Map_Lines]                                    ; load the first line
  mov       esi, [Map_Line_Count]                               ; load number of lines
.Use_Exit_Next:
  sub       esi, 1                                              ; count down
  js        .Use_Exit_Done                                      ; branch if all are tested
  mov       rcx, rbx                                            ; load the line
  add       rbx, MapLine_size                                   ; go to the next line
  call      Stops_Hand                                          ; test the line
  test      eax, eax                                            ; test result
  jz        .Use_Exit_Next                                      ; branch if the hand goes through
  lea       rcx, [rbx-MapLine_size]                             ; load the line
  call      TraceCross                                          ; test the way
  test      eax, eax                                            ; test result
  jz        .Use_Exit_Next                                      ; branch if it is not in front, or farther
  movss     [Trace_Part], xmm0                                  ; keep how far it is
  xor       edi, edi                                            ; forget the line from before
  cmp       eax, 1                                              ; compare with the right side
  jne       .Use_Exit_Next                                      ; branch if it is seen from behind
  lea       rdi, [rbx-MapLine_size]                             ; keep the line
  jmp       .Use_Exit_Next                                      ; repeat for the next line
.Use_Exit_Done:
  test      rdi, rdi                                            ; test for a line
  jz        .Use_Exit_Pop_Registers                             ; branch if there is none
  xor       ecx, ecx                                            ; load the usual exit
  cmp       dword [rdi+MapLine.special], EXIT_USE               ; compare with an exit
  je        .Use_Exit_Finish                                    ; branch if it is one
  inc       ecx                                                 ; load the secret exit
  cmp       dword [rdi+MapLine.special], EXIT_USE_SECRET        ; compare with a secret exit
  je        .Use_Exit_Finish                                    ; branch if it is one
  mov       rcx, rdi                                            ; load the line
  call      KeysMay                                             ; test for the right key
  test      eax, eax                                            ; test result
  jz        .Use_Exit_Pop_Registers                             ; branch if it is missing
  mov       rcx, rdi                                            ; load the line
  mov       edx, MOVER_USE                                      ; it was used by hand
  call      MoverTrigger                                        ; start lifts and doors
  jmp       .Use_Exit_Pop_Registers                             ; branch to the end
.Use_Exit_Finish:
  mov       ebx, ecx                                            ; keep the kind of exit
  mov       rcx, rdi                                            ; load the line
  mov       edx, SWITCH_SILENT                                  ; the exit has its own sound
  call      SwitchPress                                         ; change its look
  mov       ecx, ebx                                            ; load the kind of exit
  call      Ask_Finish                                          ; finish the map
.Use_Exit_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Starts the next walk where the player is.
;
; @details A new place is no walk over lines.
;
; @param   None
; @retval  None
;
global ExitWalk
ExitWalk:
.ExitWalk_Start:
  mov       rax, [Player_Body+Body.x]                           ; load the place
  mov       [Exit_Old], rax                                     ; store it
  ret                                                           ; return to caller

;
; @brief   Prepares the exits of a new map.
;
; @details Must run when the player is at the start.
;
; @param   None
; @retval  None
;
global ExitStart
ExitStart:
.ExitStart_Start:
  mov       rax, [Player_Body+Body.x]                           ; load place of the player
  mov       [Exit_Old], rax                                     ; it was there before too
  mov       dword [Exit_Time], 0                                ; the map starts now
  mov       dword [Exit_Shown], 0                               ; it is not finished
  cmp       qword [Exit_First], 0                               ; test if this is the first map
  jne       .ExitStart_Return                                   ; branch if it is not
  mov       rax, [Game_Options+Options.map]                     ; load name of the map
  mov       [Exit_First], rax                                   ; the game starts here again
.ExitStart_Return:
  ret                                                           ; return to caller

;
; @brief   Looks for an exit in every frame.
;
; @details E or the space bar uses a switch.
;
; @param   None
; @retval  None
;
global ExitUpdate
ExitUpdate:
.ExitUpdate_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.ExitUpdate_Time:
  movss     xmm0, [Exit_Time]                                   ; load time on this map
  addss     xmm0, [Player_Time]                                 ; add the time of the frame
  movss     [Exit_Time], xmm0                                   ; store it
  call      Walk_Exits                                          ; test the way of the player
  cmp       dword [Exit_Shown], 0                               ; test if the map is finished
  jne       .ExitUpdate_Pop_Registers                           ; branch if it is
  cmp       dword [Menu_Open], 0                                ; test for the menu
  jne       .ExitUpdate_Pop_Registers                           ; branch if the keys belong to it
  mov       ecx, KEY_E                                          ; load the E key
  call      IsKeyPressed                                        ; test it
  test      al, al                                              ; test result
  jnz       .ExitUpdate_Use                                     ; branch if it is pressed
  mov       ecx, KEY_SPACE                                      ; load the other key
  call      IsKeyPressed                                        ; test it
  test      al, al                                              ; test result
  jz        .ExitUpdate_Pop_Registers                           ; branch if it is not pressed
.ExitUpdate_Use:
  call      Use_Exit                                            ; use what is in front
.ExitUpdate_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Goes to the next map.
;
; @details After the last one, the game starts again with the first weapons.
;
; @param   None
; @retval  None
;
global ExitGo
ExitGo:
.ExitGo_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.ExitGo_Choose:
  mov       dword [Game_Options+Options.at], 0                  ; use the start on the map from now on
  mov       rax, [Exit_Map]                                     ; load the next map
  test      rax, rax                                            ; test for the end of the game
  jz        .ExitGo_Fresh                                       ; branch if it was the last one
  cmp       dword [Health_Dead], 0                              ; test the player
  je        .ExitGo_Enter                                       ; branch if the player lives
.ExitGo_Fresh:
  call      WeaponStart                                         ; give the first weapons
  call      HealthStart                                         ; give new health
  mov       rax, [Exit_Map]                                     ; load the next map
  test      rax, rax                                            ; test it
  cmovz     rax, [Exit_First]                                   ; start with the first one behind the last one
.ExitGo_Enter:
  mov       [Game_Options+Options.map], rax                     ; store the map
  call      MapEnter                                            ; start it
.ExitGo_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Tests if the player wants to go on.
;
; @details E, space bar or enter.
;
; @param   None
; @retval  eax  1 if a key is pressed, else 0
;
global ExitWants
ExitWants:
.ExitWants_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       ecx, KEY_E                                          ; load the first key
  call      IsKeyPressed                                        ; test it
  movzx     ebx, al                                             ; keep the result
  mov       ecx, KEY_SPACE                                      ; load the second key
  call      IsKeyPressed                                        ; test it
  or        bl, al                                              ; add the result
  mov       ecx, KEY_ENTER                                      ; load the third key
  call      IsKeyPressed                                        ; test it
  or        bl, al                                              ; add the result
  mov       eax, ebx                                            ; load the result
  xor       ecx, ecx                                            ; load 0
  cmp       [Menu_Open], ecx                                    ; test for the menu
  cmovne    eax, ecx                                            ; the keys belong to it
.ExitWants_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws the result of the map and waits for a key.
;
; @details Must run after the view.
;
; @param   None
; @retval  None
;
global ExitDraw
ExitDraw:
.color                        equ 32                            ; place of argument 5
.ExitDraw_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
.ExitDraw_Shade:
  xor       ecx, ecx                                            ; start at the left edge
  xor       edx, edx                                            ; start at the top edge
  mov       r8d, [View_Width]                                   ; load width of the screen
  mov       r9d, [View_Height]                                  ; load height of the screen
  mov       dword [rsp+.color], SHADE                           ; store the color as argument 5
  call      DrawRectangle                                       ; make the view dark
.ExitDraw_Title:
  lea       rcx, [Exit_Title]                                   ; load the format
  lea       rdx, [Game_Options+Options.map]                     ; load name of the map
  call      TextFormat                                          ; write the line
  mov       rcx, rax                                            ; load the line
  mov       edx, COLUMN                                         ; load the column
  mov       r8d, 8                                              ; load the row
  mov       r9d, GOLD                                           ; load the color
  call      BrowserCell                                         ; draw the line
.ExitDraw_Time:
  cvttss2si eax, [Exit_Time]                                    ; load whole seconds
  xor       edx, edx                                            ; clear the upper half
  mov       ecx, 60                                             ; load seconds of a minute
  div       ecx                                                 ; cut into minutes and seconds
  mov       r8d, edx                                            ; load the seconds
  mov       edx, eax                                            ; load the minutes
  lea       rcx, [Exit_Time_Format]                             ; load the format
  call      TextFormat                                          ; write the line
  mov       rcx, rax                                            ; load the line
  mov       edx, COLUMN                                         ; load the column
  mov       r8d, 10                                             ; load the row
  mov       r9d, WHITE                                          ; load the color
  call      BrowserCell                                         ; draw the line
.ExitDraw_Enemies:
  lea       rcx, [Exit_Enemies_Format]                          ; load the format
  mov       edx, [Enemies_Killed]                               ; load the number of killed enemies
  mov       r8d, [Enemies_Total]                                ; load the number of all enemies
  call      TextFormat                                          ; write the text
  mov       rcx, rax                                            ; load the text
  mov       edx, COLUMN                                         ; load the column
  mov       r8d, 11                                             ; load the row
  mov       r9d, WHITE                                          ; load the color
  call      BrowserCell                                         ; draw it
.ExitDraw_Next:
  lea       rcx, [Exit_More]                                    ; load the usual line
  lea       rax, [Exit_End]                                     ; load the line for the end of the game
  cmp       qword [Exit_Map], 0                                 ; test for a next map
  cmove     rcx, rax                                            ; use it if there is none
  mov       edx, COLUMN                                         ; load the column
  mov       r8d, 13                                             ; load the row
  mov       r9d, WHITE                                          ; load the color
  call      BrowserCell                                         ; draw the line
  call      ExitWants                                           ; test the keys
  test      eax, eax                                            ; test result
  jz        .ExitDraw_Pop_Registers                             ; branch if the player waits
  cmp       dword [Net_Role], ROLE_CLIENT                       ; test for a client
  je        .ExitDraw_Ask                                       ; branch if the host has to do it
  call      ExitGo                                              ; go to the next map
  jmp       .ExitDraw_Pop_Registers                             ; branch to the end
.ExitDraw_Ask:
  call      EventGo                                             ; ask the host
.ExitDraw_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Exit_Title:
  db        "%.8s FINISHED", 0                                  ; first line
Exit_Time_Format:
  db        "Time %d:%02d", 0                                   ; second line
Exit_Enemies_Format:
  db        "Enemies %d / %d", 0                                ; third line
Exit_More:
  db        "Press E for the next level", 0                     ; last line
Exit_End:
  db        "You finished the game. Press E to start again", 0  ; last line of the last map
Exit_Back:
  db        "4674"                                              ; map behind the secret one of each episode
  align     4                                                   ; floats need multiples of 4
Exit_One:
  dd        1.0                                                 ; the whole way
Exit_Reach:
  dd        64.0                                                ; length of the arm
Exit_Back_Reach:
  dd        -64.0                                               ; length of the arm, to the other side

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global Exit_Shown
global Exit_First                                               ; accessible to other modules
global Exit_Map                                                 ; accessible to other modules
  alignb    8                                                   ; addresses need multiples of 8
Exit_Map:
  resq      1                                                   ; next map, or 0
Exit_First:
  resq      1                                                   ; first map of the game
Exit_Old:
  resd      2                                                   ; place of the player in the last frame
Exit_Time:
  resd      1                                                   ; seconds on this map
Exit_Shown:
  resd      1                                                   ; 1 if the map is finished
