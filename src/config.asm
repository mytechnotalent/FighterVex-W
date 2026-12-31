;
; FILE: config.asm
;
; DESCRIPTION:
; FighterVex Configuration. Reads game.cfg next to the exe. It names the title, the
; WAD, the first map and the music, so a new game needs no new code. Each line
; is KEY = VALUE, and a line that starts with # is a note.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern FileExists
extern GetApplicationDirectory
extern LoadFileText
extern strcmp
extern TextFormat

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Gives the path of a file next to the exe.
;
; @details The working folder does not matter. The text is only valid for a
;          few more calls of TextFormat.
;
; @param   rcx  file name
; @retval  rax  whole path
;
global ConfigPath
ConfigPath:
.ConfigPath_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the file name
.ConfigPath_Join:
  call      GetApplicationDirectory                             ; get folder of the exe
  lea       rcx, [Config_Path_Format]                           ; load format of a path
  mov       rdx, rax                                            ; load the folder
  mov       r8, rbx                                             ; load the file name
  call      TextFormat                                          ; join both
.ConfigPath_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds a letter in a line.
;
; @details Stops at the end of the line or the text too.
;
; @param   rcx  start of the search
; @param   edx  letter
; @retval  rax  address of the letter or of the end
;
Find_Letter:
.Find_Letter_Start:
  mov       rax, rcx                                            ; start with the first letter
.Find_Letter_Next:
  movzx     r8d, byte [rax]                                     ; load the next letter
  test      r8d, r8d                                            ; test for the end of the text
  jz        .Find_Letter_Return                                 ; branch if the text ends
  cmp       r8d, LINE_FEED                                      ; compare with the end of the line
  je        .Find_Letter_Return                                 ; branch if the line ends
  cmp       r8d, edx                                            ; compare with the letter
  je        .Find_Letter_Return                                 ; branch if it is found
  inc       rax                                                 ; go to the next letter
  jmp       .Find_Letter_Next                                   ; repeat for the next letter
.Find_Letter_Return:
  ret                                                           ; return to caller

;
; @brief   Removes the blanks around a piece of text.
;
; @details Writes a zero behind the last letter.
;
; @param   rcx  start of the text
; @param   rdx  end of the text, it is replaced by zero
; @retval  rax  first letter that is not blank
;
Trim_Text:
.Trim_Text_Start:
  mov       byte [rdx], 0                                       ; end the text
.Trim_Text_Back:
  cmp       rdx, rcx                                            ; compare with the start
  jbe       .Trim_Text_Front                                    ; branch if nothing is left
  dec       rdx                                                 ; go to the letter in front
  cmp       byte [rdx], BLANK                                   ; compare with a blank
  ja        .Trim_Text_Front                                    ; branch if it is a letter
  mov       byte [rdx], 0                                       ; remove the blank
  jmp       .Trim_Text_Back                                     ; repeat for the letter in front
.Trim_Text_Front:
  mov       rax, rcx                                            ; start with the first letter
.Trim_Text_Skip:
  movzx     r8d, byte [rax]                                     ; load the letter
  dec       r8d                                                 ; make zero the largest number
  cmp       r8d, BLANK                                          ; compare with a blank
  jae       .Trim_Text_Return                                   ; branch if it is a letter or the end
  inc       rax                                                 ; skip the blank
  jmp       .Trim_Text_Skip                                     ; repeat for the next letter
.Trim_Text_Return:
  ret                                                           ; return to caller

;
; @brief   Stores one value.
;
; @details Unknown keys and empty values are ignored.
;
; @param   rcx  key
; @param   rdx  value
; @retval  None
;
Store_Value:
.Store_Value_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rsi, rcx                                            ; keep the key
  mov       rdi, rdx                                            ; keep the value
  lea       rbx, [Config_Table]                                 ; load address of the table
  cmp       byte [rdi], 0                                       ; test for an empty value
  je        .Store_Value_Pop_Registers                          ; branch if it is empty
.Store_Value_Next:
  mov       rdx, [rbx]                                          ; load name of the key
  test      rdx, rdx                                            ; test for the end of the table
  jz        .Store_Value_Pop_Registers                          ; branch if the key is unknown
  mov       rcx, rsi                                            ; load the key
  call      strcmp                                              ; compare the names
  add       rbx, 16                                             ; go to the next key
  test      eax, eax                                            ; test result
  jnz       .Store_Value_Next                                   ; branch if they differ
  mov       rax, [rbx-8]                                        ; load place of the value
  mov       [rax], rdi                                          ; store the value
.Store_Value_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads one line.
;
; @details The line is cut into pieces where it lies.
;
; @param   rcx  start of the line
; @retval  rax  start of the next line, or 0 after the last one
;
Read_Line:
.Read_Line_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the start of the line
.Read_Line_Find:
  mov       edx, LINE_FEED                                      ; load the end of a line
  call      Find_Letter                                         ; find the end of the line
  mov       rsi, rax                                            ; keep the end of the line
  movzx     r12d, byte [rax]                                    ; keep the letter there, zero after the last line
  mov       rcx, rbx                                            ; load the start of the line
  mov       edx, '='                                            ; load the letter behind the key
  call      Find_Letter                                         ; find the end of the key
  mov       rdi, rax                                            ; keep the end of the key
  cmp       rdi, rsi                                            ; compare with the end of the line
  je        .Read_Line_Next                                     ; branch if the line has no value
.Read_Line_Split:
  lea       rcx, [rdi+1]                                        ; load the start of the value
  mov       rdx, rsi                                            ; load the end of the value
  call      Trim_Text                                           ; remove blanks around the value
  mov       rdx, rdi                                            ; load the end of the key
  mov       rdi, rax                                            ; keep the value
  mov       rcx, rbx                                            ; load the start of the key
  call      Trim_Text                                           ; remove blanks around the key
  cmp       byte [rax], '#'                                     ; compare with the start of a note
  je        .Read_Line_Next                                     ; branch if the line is a note
  mov       rcx, rax                                            ; load the key
  mov       rdx, rdi                                            ; load the value
  call      Store_Value                                         ; store the value
.Read_Line_Next:
  lea       rax, [rsi+1]                                        ; load the start of the next line
  test      r12d, r12d                                          ; test for the last line
  jnz       .Read_Line_Pop_Registers                            ; branch if more lines follow
  xor       eax, eax                                            ; load result, this was the last line
.Read_Line_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads game.cfg.
;
; @details Without the file everything stays empty. The text stays in memory,
;          because the values point into it. Notepad can put three bytes in
;          front of a text, and they are skipped.
;
; @param   None
; @retval  None
;
global ConfigLoad
ConfigLoad:
.ConfigLoad_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
.ConfigLoad_Read:
  lea       rcx, [Config_File]                                  ; load the file name
  call      ConfigPath                                          ; get the whole path
  mov       rbx, rax                                            ; keep the path
  mov       rcx, rax                                            ; load the path
  call      FileExists                                          ; look for the file
  test      al, al                                              ; test result
  jz        .ConfigLoad_Pop_Registers                           ; branch if there is none
  mov       rcx, rbx                                            ; load the path
  call      LoadFileText                                        ; read the file
  test      rax, rax                                            ; test address of the text
  jz        .ConfigLoad_Pop_Registers                           ; branch if it cannot be read
  mov       ecx, [rax]                                          ; load the first four bytes
  and       ecx, 0xFFFFFF                                       ; keep three of them
  cmp       ecx, 0xBFBBEF                                       ; compare with the mark of Notepad
  jne       .ConfigLoad_Line                                    ; branch if there is no mark
  add       rax, 3                                              ; skip the mark
.ConfigLoad_Line:
  mov       rcx, rax                                            ; load the start of the line
  call      Read_Line                                           ; read the line
  test      rax, rax                                            ; test for the last line
  jnz       .ConfigLoad_Line                                    ; branch if more lines follow
.ConfigLoad_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

  align     8                                                   ; addresses need multiples of 8
Config_Table:
  dq        Config_Title, Game_Config+Config.title              ; name of the game
  dq        Config_Base, Game_Config+Config.base                ; shared pictures
  dq        Config_Scale, Game_Config+Config.scale              ; pixels per monitor pixel
  dq        Config_Wad, Game_Config+Config.wad                  ; WAD of the game
  dq        Config_Map, Game_Config+Config.map                  ; first map
  dq        Config_Music, Game_Config+Config.music              ; music that repeats
  dq        Config_Pack, Game_Config+Config.pack                ; textures
  dq        Config_Port, Game_Config+Config.port                ; port for games with others
  dq        0                                                   ; end of the table
Config_Title:
  db        "title", 0                                          ; key for the name of the game
Config_Base:
  db        "base", 0                                           ; key for the WAD with shared pictures
Config_Scale:
  db        "scale", 0                                          ; key for the resolution
Config_Wad:
  db        "wad", 0                                            ; key for the WAD
Config_Map:
  db        "map", 0                                            ; key for the first map
Config_Music:
  db        "music", 0                                          ; key for the music
Config_Pack:
  db        "pack", 0                                           ; key for the WAD with textures
Config_Port:
  db        "port", 0                                           ; key for the port
Config_File:
  db        "game.cfg", 0                                       ; name of the file
Config_Path_Format:
  db        "%s%s", 0                                           ; folder and file name

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global Game_Config
  alignb    8                                                   ; addresses need multiples of 8
Game_Config:
  resb      Config_size                                         ; what game.cfg says
