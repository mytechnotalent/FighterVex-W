;
; FILE: browser.asm
;
; DESCRIPTION:
; FighterVex Lump Browser. Shows the loaded WAD files and their lumps. It proves that
; the engine reads what the editors save, until the first map can be drawn.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"
%include "raylib.inc"

extern Game_Config
extern Game_Options
extern GetMouseWheelMove
extern GetRenderHeight
extern GetRenderWidth
extern glad_glGetString
extern IsKeyPressed
extern IsKeyPressedRepeat
extern Music_On
extern TextDraw
extern TextFormat
extern TextSetSize
extern Wad_File_Count
extern Wad_Lump_Count
extern WadFind
extern WadGetFile
extern WadGetLump

FIRST_ROW                     equ 7                             ; row of the first lump on the screen
ROWS                          equ 24                            ; rows on the screen
LIST_ROWS                     equ ROWS-FIRST_ROW-1              ; lumps on the screen

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Tests if a key goes down or repeats.
;
; @details Holding the key repeats it like in a text editor.
;
; @param   ecx  key
; @retval  eax  1 if the key counts now, else 0
;
Key_Hit:
.Key_Hit_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       ebx, ecx                                            ; keep the key
.Key_Hit_Test:
  call      IsKeyPressed                                        ; test for the first time
  movzx     esi, al                                             ; keep the result
  mov       ecx, ebx                                            ; load the key
  call      IsKeyPressedRepeat                                  ; test for a repeat
  movzx     eax, al                                             ; keep the result byte only
  or        eax, esi                                            ; join both results
.Key_Hit_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Moves the list.
;
; @details The arrow keys move by one row, the page keys by one page and the
;          mouse wheel by three rows. The list stops at both ends.
;
; @param   None
; @retval  None
;
global BrowserUpdate
BrowserUpdate:
.BrowserUpdate_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       ebx, [Browser_Top]                                  ; load the first row
  lea       rsi, [Browser_Keys]                                 ; load address of the keys
.BrowserUpdate_Key:
  mov       ecx, [rsi]                                          ; load the key
  test      ecx, ecx                                            ; test for the end of the table
  jz        .BrowserUpdate_Wheel                                ; branch if all keys are tested
  call      Key_Hit                                             ; test the key
  imul      eax, [rsi+4]                                        ; multiply by the rows of the key
  add       ebx, eax                                            ; move the list
  add       rsi, 8                                              ; go to the next key
  jmp       .BrowserUpdate_Key                                  ; repeat for the next key
.BrowserUpdate_Wheel:
  call      GetMouseWheelMove                                   ; get the way of the wheel
  mulss     xmm0, [Browser_Wheel]                               ; multiply by the rows for one step
  cvttss2si eax, xmm0                                           ; make a whole number of it
  sub       ebx, eax                                            ; move the list
.BrowserUpdate_Limit:
  mov       eax, [Wad_Lump_Count]                               ; load number of lumps
  sub       eax, LIST_ROWS                                      ; calculate the last first row
  cmp       ebx, eax                                            ; compare with the last one
  cmovg     ebx, eax                                            ; stop at the end
  xor       eax, eax                                            ; load zero
  test      ebx, ebx                                            ; test for a row in front of the list
  cmovs     ebx, eax                                            ; stop at the start
  mov       [Browser_Top], ebx                                  ; store the first row
.BrowserUpdate_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws a piece of text in a grid.
;
; @details The grid grows with the screen, so the text looks the same at every
;          resolution.
;
; @param   rcx  text
; @param   edx  column
; @param   r8d  row
; @param   r9d  color
; @retval  None
;
global BrowserCell
BrowserCell:
.BrowserCell_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the text
  mov       esi, edx                                            ; keep the column
  mov       edi, r8d                                            ; keep the row
  mov       r12d, r9d                                           ; keep the color
.BrowserCell_Place:
  call      GetRenderHeight                                     ; get the height of the screen
  xor       edx, edx                                            ; clear the upper half
  mov       ecx, ROWS                                           ; load number of rows
  div       ecx                                                 ; calculate the height of a row
  imul      esi, eax                                            ; calculate X
  imul      edi, eax                                            ; calculate Y
  lea       ecx, [rax+rax*2]                                    ; multiply the height by 3
  shr       ecx, 2                                              ; divide by 4 to leave a gap
  call      TextSetSize                                         ; make the letters in this size
.BrowserCell_Draw:
  mov       rcx, rbx                                            ; load the text
  mov       edx, esi                                            ; load X
  mov       r8d, edi                                            ; load Y
  mov       r9d, r12d                                           ; load the color
  call      TextDraw                                            ; draw the text
.BrowserCell_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws the title and the graphics card.
;
; @details The resolution is the real number of pixels.
;
; @param   None
; @retval  None
;
Draw_Title:
.version                      equ 32                            ; place of argument 5
.Draw_Title_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 48                                             ; reserve space on the stack
.Draw_Title_Name:
  mov       rcx, [Game_Config+Config.title]                     ; load the name of the game
  lea       rax, [Browser_Title]                                ; load the name of the engine
  test      rcx, rcx                                            ; test for a name
  cmovz     rcx, rax                                            ; use the name of the engine if there is none
  mov       edx, 1                                              ; load the column
  mov       r8d, 1                                              ; load the row
  mov       r9d, GOLD                                           ; load the color
  call      BrowserCell                                         ; draw the name
.Draw_Title_Card:
  mov       ecx, GL_RENDERER                                    ; ask for the graphics card
  call      [glad_glGetString]                                  ; get its name
  mov       rbx, rax                                            ; keep the name
  mov       ecx, GL_VERSION                                     ; ask for the version of OpenGL
  call      [glad_glGetString]                                  ; get the version
  mov       rsi, rax                                            ; keep the version
  call      GetRenderWidth                                      ; get the width
  mov       edi, eax                                            ; keep the width
  call      GetRenderHeight                                     ; get the height
  lea       rcx, [Browser_Card_Format]                          ; load the format
  mov       edx, edi                                            ; load the width
  mov       r8d, eax                                            ; load the height
  mov       r9, rbx                                             ; load the graphics card
  mov       [rsp+.version], rsi                                 ; store the version as argument 5
  call      TextFormat                                          ; write the line
  mov       rcx, rax                                            ; load the line
  mov       edx, 1                                              ; load the column
  mov       r8d, 2                                              ; load the row
  mov       r9d, GRAY                                           ; load the color
  call      BrowserCell                                         ; draw the line
.Draw_Title_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws what is loaded and what was asked for.
;
; @details The map is red if no WAD has it.
;
; @param   None
; @retval  None
;
Draw_State:
.Draw_State_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Draw_State_Count:
  lea       rcx, [Browser_Count_Format]                         ; load the format
  mov       edx, [Wad_File_Count]                               ; load number of files
  mov       r8d, [Wad_Lump_Count]                               ; load number of lumps
  mov       r9d, [Music_On]                                     ; load state of the music
  call      TextFormat                                          ; write the line
  mov       rcx, rax                                            ; load the line
  mov       edx, 1                                              ; load the column
  mov       r8d, 3                                              ; load the row
  mov       r9d, WHITE                                          ; load the color
  call      BrowserCell                                         ; draw the line
.Draw_State_Map:
  lea       rcx, [Browser_Map_Format]                           ; load the format
  lea       rdx, [Game_Options+Options.map]                     ; load name of the map
  mov       r8d, [Game_Options+Options.skill]                   ; load the skill
  call      TextFormat                                          ; write the line
  mov       [rsp+32], rax                                       ; keep the line
  mov       rcx, [Game_Options+Options.map]                     ; load the packed name
  call      WadFind                                             ; look for the map
  mov       r9d, WHITE                                          ; load the color of a map that exists
  mov       edx, RED                                            ; load the color of a missing map
  test      eax, eax                                            ; test number of the lump
  cmovs     r9d, edx                                            ; use red if there is none
  mov       rcx, [rsp+32]                                       ; load the line
  mov       edx, 1                                              ; load the column
  mov       r8d, 4                                              ; load the row
  call      BrowserCell                                         ; draw the line
.Draw_State_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Draws one lump.
;
; @details Shows number, name, size and file in four columns.
;
; @param   ecx  number of the lump
; @param   edx  row
; @retval  eax  1 if the lump exists, else 0
;
Draw_Lump:
.Draw_Lump_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       esi, ecx                                            ; keep the number
  mov       edi, edx                                            ; keep the row
.Draw_Lump_Get:
  call      WadGetLump                                          ; get the lump
  test      rax, rax                                            ; test address of the lump
  jz        .Draw_Lump_Pop_Registers                            ; branch if there is none
  mov       rbx, rax                                            ; keep the lump
.Draw_Lump_Columns:
  lea       rcx, [Browser_Number_Format]                        ; load the format of a number
  mov       edx, esi                                            ; load the number
  call      TextFormat                                          ; write the number
  mov       rcx, rax                                            ; load the text
  mov       edx, 1                                              ; load the column
  mov       r8d, edi                                            ; load the row
  mov       r9d, GRAY                                           ; load the color
  call      BrowserCell                                         ; draw the number
  lea       rcx, [Browser_Name_Format]                          ; load the format of a name
  lea       rdx, [rbx+Lump.name]                                ; load the name
  call      TextFormat                                          ; write the name
  mov       rcx, rax                                            ; load the text
  mov       edx, 6                                              ; load the column
  mov       r8d, edi                                            ; load the row
  mov       r9d, WHITE                                          ; load the color
  call      BrowserCell                                         ; draw the name
  lea       rcx, [Browser_Number_Format]                        ; load the format of a number
  mov       edx, [rbx+Lump.size]                                ; load the size
  call      TextFormat                                          ; write the size
  mov       rcx, rax                                            ; load the text
  mov       edx, 14                                             ; load the column
  mov       r8d, edi                                            ; load the row
  mov       r9d, GRAY                                           ; load the color
  call      BrowserCell                                         ; draw the size
  mov       ecx, [rbx+Lump.file]                                ; load number of the file
  call      WadGetFile                                          ; get the file
  lea       rcx, [rax+WadFile.name]                             ; load name of the file
  mov       edx, 22                                             ; load the column
  mov       r8d, edi                                            ; load the row
  mov       r9d, GRAY                                           ; load the color
  call      BrowserCell                                         ; draw the file name
  mov       eax, 1                                              ; load result, the lump exists
.Draw_Lump_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws the whole browser.
;
; @details Without any lump it says how to load a WAD.
;
; @param   None
; @retval  None
;
global BrowserDraw
BrowserDraw:
.BrowserDraw_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
.BrowserDraw_Head:
  call      Draw_Title                                          ; draw title and graphics card
  call      Draw_State                                          ; draw what is loaded
  xor       ebx, ebx                                            ; start with the first row
  cmp       dword [Wad_Lump_Count], 0                           ; test for lumps
  jne       .BrowserDraw_Row                                    ; branch if there are some
  lea       rcx, [Browser_Help]                                 ; load the help
  mov       edx, 1                                              ; load the column
  mov       r8d, FIRST_ROW                                      ; load the row
  mov       r9d, RED                                            ; load the color
  call      BrowserCell                                         ; draw the help
  jmp       .BrowserDraw_Pop_Registers                          ; branch to the end
.BrowserDraw_Row:
  mov       ecx, [Browser_Top]                                  ; load the first lump
  add       ecx, ebx                                            ; add the row
  lea       edx, [rbx+FIRST_ROW]                                ; calculate the row on the screen
  call      Draw_Lump                                           ; draw the lump
  test      eax, eax                                            ; test result
  jz        .BrowserDraw_Pop_Registers                          ; branch after the last lump
  inc       ebx                                                 ; go to the next row
  cmp       ebx, LIST_ROWS                                      ; compare with the rows on the screen
  jb        .BrowserDraw_Row                                    ; branch until the screen is full
.BrowserDraw_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

  align     4                                                   ; numbers need multiples of 4
Browser_Keys:
  dd        KEY_UP, -1                                          ; one row up
  dd        KEY_DOWN, 1                                         ; one row down
  dd        KEY_PAGE_UP, -LIST_ROWS                             ; one page up
  dd        KEY_PAGE_DOWN, LIST_ROWS                            ; one page down
  dd        0                                                   ; end of the table
Browser_Wheel:
  dd        3.0                                                 ; rows for one step of the wheel
Browser_Title:
  db        "FighterVex", 0                                     ; name of the engine
Browser_Card_Format:
  db        "%d x %d   %s   OpenGL %s", 0                       ; resolution and graphics card
Browser_Count_Format:
  db        "%d WAD files   %d lumps   music %d", 0             ; what is loaded
Browser_Map_Format:
  db        "map %.8s   skill %d", 0                            ; what was asked for
Browser_Number_Format:
  db        "%d", 0                                             ; a number
Browser_Name_Format:
  db        "%.8s", 0                                           ; a name of up to eight letters
Browser_Help:
  db        "No WAD loaded. Name one in game.cfg, "             ; help
  db        "or drop it on FighterVex.", 0                      ; other way to do it

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

Browser_Top:
  resd      1                                                   ; first lump on the screen
