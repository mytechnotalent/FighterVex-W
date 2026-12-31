;
; FILE: options.asm
;
; DESCRIPTION:
; FighterVex Command Line. Reads the options that Ultimate Doom Builder passes when
; you press Test: -iwad, -file, -warp, +map and -skill. Every word that is no
; option is a WAD file, so files can also be dropped on the exe.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern atof
extern strcmp
extern TextFormat
extern WadPackName

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Reads a word as a number.
;
; @details The whole word must be digits. A file such as 2.wad is no number.
;
; @param   rcx  address of the next word
; @param   rdx  end of the words
; @retval  eax  number from 0 to 999, or -1 if it is none
;
Read_Number:
.Read_Number_Start:
  cmp       rcx, rdx                                            ; compare with the end
  jae       .Read_Number_None                                   ; branch if no word is left
  mov       rcx, [rcx]                                          ; load address of the word
  cmp       byte [rcx], 0                                       ; test for an empty word
  je        .Read_Number_None                                   ; branch if it is empty
  xor       eax, eax                                            ; start with zero
.Read_Number_Digit:
  movzx     r8d, byte [rcx]                                     ; load the next letter
  test      r8d, r8d                                            ; test for the end
  jz        .Read_Number_Return                                 ; branch if the word ends
  sub       r8d, '0'                                            ; make a digit of it
  cmp       r8d, 9                                              ; compare with the largest digit
  ja        .Read_Number_None                                   ; branch if it is no digit
  imul      eax, 10                                             ; move the number to the left
  add       eax, r8d                                            ; add the digit
  cmp       eax, 999                                            ; compare with the largest number
  ja        .Read_Number_None                                   ; branch if it is too large
  inc       rcx                                                 ; go to the next letter
  jmp       .Read_Number_Digit                                  ; repeat for the next letter
.Read_Number_None:
  mov       eax, -1                                             ; load result, no number
.Read_Number_Return:
  ret                                                           ; return to caller

;
; @brief   Reads -iwad PATH.
;
; @details An empty path counts as none.
;
; @param   rcx  address of the next word
; @param   rdx  end of the words
; @retval  rax  address of the word after the option
;
Read_Iwad:
.Read_Iwad_Start:
  mov       rax, rcx                                            ; load address of the next word
  cmp       rcx, rdx                                            ; compare with the end
  jae       .Read_Iwad_Return                                   ; branch if the path is missing
  add       rax, 8                                              ; go behind the path
  mov       r8, [rcx]                                           ; load the path
  cmp       byte [r8], 0                                        ; test for an empty path
  je        .Read_Iwad_Return                                   ; branch if it is empty
  mov       [Game_Options+Options.iwad], r8                     ; store the path
.Read_Iwad_Return:
  ret                                                           ; return to caller

;
; @brief   Reads -shot PATH.
;
; @details The engine saves one picture and quits. Tests use this.
;
; @param   rcx  address of the next word
; @param   rdx  end of the words
; @retval  rax  address of the word after the option
;
Read_Shot:
.Read_Shot_Start:
  mov       rax, rcx                                            ; load address of the next word
  cmp       rcx, rdx                                            ; compare with the end
  jae       .Read_Shot_Return                                   ; branch if the path is missing
  mov       r8, [rcx]                                           ; load the path
  mov       [Game_Options+Options.shot], r8                     ; store the path
  add       rax, 8                                              ; go behind the path
.Read_Shot_Return:
  ret                                                           ; return to caller



;
; @brief   Reads -host ADDRESS.
;
; @details Starts a game for others, which this address of the computer can reach.
;
; @param   rcx  address of the next word
; @param   rdx  end of the words
; @retval  rax  address of the word after the option
;
Read_Host:
.Read_Host_Start:
  mov       rax, rcx                                            ; load result, nothing read
  cmp       rcx, rdx                                            ; test for the end of the words
  jae       .Read_Host_Return                                   ; branch if there is no word
  mov       r8, [rcx]                                           ; load the address
  mov       [Game_Options+Options.host], r8                     ; store it
  add       rax, 8                                              ; go to the next word
.Read_Host_Return:
  ret                                                           ; return to caller

;
; @brief   Reads -join ADDRESS.
;
; @details Goes to the game of a host.
;
; @param   rcx  address of the next word
; @param   rdx  end of the words
; @retval  rax  address of the word after the option
;
Read_Join:
.Read_Join_Start:
  mov       rax, rcx                                            ; load result, nothing read
  cmp       rcx, rdx                                            ; test for the end of the words
  jae       .Read_Join_Return                                   ; branch if there is no word
  mov       r8, [rcx]                                           ; load the address
  mov       [Game_Options+Options.join], r8                     ; store it
  add       rax, 8                                              ; go to the next word
.Read_Join_Return:
  ret                                                           ; return to caller

;
; @brief   Reads -at X Y ANGLE.
;
; @details Starts the player at a place of the map. Tests use this.
;
; @param   rcx  address of the next word
; @param   rdx  end of the words
; @retval  rax  address of the word after the option
;
Read_Place:
.Read_Place_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep address of the next word
  lea       rax, [rcx+24]                                       ; calculate the end of three numbers
  cmp       rax, rdx                                            ; compare with the end of the words
  ja        .Read_Place_Pop_Registers                           ; branch if a number is missing
  xor       esi, esi                                            ; start with X
  lea       rdi, [Game_Options+Options.place]                   ; load address of the place
.Read_Place_Number:
  mov       rcx, [rbx]                                          ; load the word
  call      atof                                                ; read the number
  cvtsd2ss  xmm0, xmm0                                          ; make a short float of it
  movss     [rdi+rsi*4], xmm0                                   ; store the number
  add       rbx, 8                                              ; go to the next word
  inc       esi                                                 ; go to the next number
  cmp       esi, 3                                              ; compare with the number of numbers
  jb        .Read_Place_Number                                  ; branch until all are read
  mov       dword [Game_Options+Options.at], 1                  ; remember that a place is given
.Read_Place_Pop_Registers:
  mov       rax, rbx                                            ; load address of the word after the option
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads -skill NUMBER.
;
; @details A word that is no number is left for the next option.
;
; @param   rcx  address of the next word
; @param   rdx  end of the words
; @retval  rax  address of the word after the option
;
Read_Skill:
.Read_Skill_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep address of the next word
.Read_Skill_Number:
  call      Read_Number                                         ; read the skill
  test      eax, eax                                            ; test for a missing number
  js        .Read_Skill_Pop_Registers                           ; branch if there is none
  mov       [Game_Options+Options.skill], eax                   ; store the skill
  add       rbx, 8                                              ; go behind the number
.Read_Skill_Pop_Registers:
  mov       rax, rbx                                            ; load address of the word after the option
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads +map NAME.
;
; @details Any lump name can be a map.
;
; @param   rcx  address of the next word
; @param   rdx  end of the words
; @retval  rax  address of the word after the option
;
Read_Map:
.Read_Map_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep address of the next word
.Read_Map_Name:
  cmp       rcx, rdx                                            ; compare with the end
  jae       .Read_Map_Pop_Registers                             ; branch if the name is missing
  mov       rcx, [rcx]                                          ; load the name
  call      WadPackName                                         ; pack the name
  mov       [Game_Options+Options.map], rax                     ; store the map
  add       rbx, 8                                              ; go behind the name
.Read_Map_Pop_Registers:
  mov       rax, rbx                                            ; load address of the word after the option
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads -warp MAP or -warp EPISODE MAP.
;
; @details One number means a map such as MAP07, two mean one such as E1M7.
;
; @param   rcx  address of the next word
; @param   rdx  end of the words
; @retval  rax  address of the word after the option
;
Read_Warp:
.Read_Warp_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep address of the next word
  mov       rsi, rdx                                            ; keep the end
.Read_Warp_First:
  call      Read_Number                                         ; read the first number
  test      eax, eax                                            ; test for a missing number
  js        .Read_Warp_Pop_Registers                            ; branch if there is none
  mov       edi, eax                                            ; keep the first number
  add       rbx, 8                                              ; go behind the first number
  mov       rcx, rbx                                            ; load address of the next word
  mov       rdx, rsi                                            ; load the end
  call      Read_Number                                         ; read the second number
  mov       edx, edi                                            ; load the first number
  lea       rcx, [Options_Map_Format]                           ; load format for one number
  test      eax, eax                                            ; test for a missing number
  js        .Read_Warp_Name                                     ; branch if there is only one
  add       rbx, 8                                              ; go behind the second number
  mov       r8d, eax                                            ; load the second number
  lea       rcx, [Options_Episode_Format]                       ; load format for two numbers
.Read_Warp_Name:
  call      TextFormat                                          ; write the name of the map
  mov       rcx, rax                                            ; load the name
  call      WadPackName                                         ; pack the name
  mov       [Game_Options+Options.map], rax                     ; store the map
.Read_Warp_Pop_Registers:
  mov       rax, rbx                                            ; load address of the word after the option
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds the function that reads an option.
;
; @details The table ends with a zero.
;
; @param   rcx  word of the command line
; @retval  rax  address of the function, or 0 if there is none
;
Find_Reader:
.Find_Reader_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rsi, rcx                                            ; keep the word
  lea       rbx, [Options_Table]                                ; load address of the table
.Find_Reader_Next:
  mov       rdx, [rbx]                                          ; load name of the option
  xor       eax, eax                                            ; load result, no function
  test      rdx, rdx                                            ; test for the end of the table
  jz        .Find_Reader_Pop_Registers                          ; branch if no option is left
  mov       rcx, rsi                                            ; load the word
  call      strcmp                                              ; compare the names
  add       rbx, 16                                             ; go to the next option
  test      eax, eax                                            ; test result
  jnz       .Find_Reader_Next                                   ; branch if they differ
  mov       rax, [rbx-8]                                        ; load the function
.Find_Reader_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Adds a WAD file to the options.
;
; @details Unknown options and empty words are ignored. Files above the limit
;          are ignored too.
;
; @param   rcx  word of the command line
; @retval  None
;
Add_File:
.Add_File_Start:
  movzx     eax, byte [rcx]                                     ; load the first letter
  test      eax, eax                                            ; test for an empty word
  jz        .Add_File_Return                                    ; branch if it is empty
  cmp       eax, '-'                                            ; compare with the start of an option
  je        .Add_File_Return                                    ; branch if it is an unknown option
  cmp       eax, '+'                                            ; compare with the start of a command
  je        .Add_File_Return                                    ; branch if it is an unknown command
  mov       eax, [Game_Options+Options.file_count]              ; load number of files
  cmp       eax, MAX_WADS                                       ; compare with the most files
  jae       .Add_File_Return                                    ; branch if there are too many
  lea       rdx, [Game_Options+Options.files]                   ; load address of the list
  mov       [rdx+rax*8], rcx                                    ; store the path
  inc       dword [Game_Options+Options.file_count]             ; count the file
.Add_File_Return:
  ret                                                           ; return to caller

;
; @brief   Reads the whole command line.
;
; @details The words stay where they are, only their addresses are kept.
;
; @param   ecx  number of words with the program itself
; @param   rdx  address of the list of words
; @retval  None
;
global OptionsRead
OptionsRead:
.OptionsRead_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       ecx, ecx                                            ; clear the upper half
  lea       rdi, [rdx+rcx*8]                                    ; calculate the end of the list
  lea       rbx, [rdx+8]                                        ; skip the program itself
.OptionsRead_Next:
  cmp       rbx, rdi                                            ; compare with the end
  jae       .OptionsRead_Pop_Registers                          ; branch if no word is left
  mov       rsi, [rbx]                                          ; load the word
  add       rbx, 8                                              ; go to the next word
  mov       rcx, rsi                                            ; load the word
  call      Find_Reader                                         ; find its function
  test      rax, rax                                            ; test address of the function
  jz        .OptionsRead_File                                   ; branch if it is no option
  mov       rcx, rbx                                            ; load address of the next word
  mov       rdx, rdi                                            ; load the end
  call      rax                                                 ; read the option
  mov       rbx, rax                                            ; go behind the option
  jmp       .OptionsRead_Next                                   ; repeat for the next word
.OptionsRead_File:
  mov       rcx, rsi                                            ; load the word
  call      Add_File                                            ; add it as a file
  jmp       .OptionsRead_Next                                   ; repeat for the next word
.OptionsRead_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

  align     8                                                   ; addresses need multiples of 8
Options_Table:
  dq        Options_Iwad, Read_Iwad                             ; main WAD
  dq        Options_Warp, Read_Warp                             ; map by number
  dq        Options_Map, Read_Map                               ; map by name
  dq        Options_Skill, Read_Skill                           ; skill
  dq        Options_At, Read_Place                              ; start place for tests
  dq        Options_Shot, Read_Shot                             ; picture for tests
  dq        Options_Host, Read_Host                             ; game for others
  dq        Options_Join, Read_Join                             ; game of a host
  dq        0                                                   ; end of the table
Options_Iwad:
  db        "-iwad", 0                                          ; option for the main WAD
Options_Warp:
  db        "-warp", 0                                          ; option for a map by number
Options_Map:
  db        "+map", 0                                           ; option for a map by name
Options_Skill:
  db        "-skill", 0                                         ; option for the skill
Options_At:
  db        "-at", 0                                            ; option for a start place
Options_Shot:
  db        "-shot", 0                                          ; option for a picture
Options_Host:
  db        "-host", 0                                          ; option for a game for others
Options_Join:
  db        "-join", 0                                          ; option for the game of a host
Options_Map_Format:
  db        "MAP%02d", 0                                        ; name of a map by one number
Options_Episode_Format:
  db        "E%dM%d", 0                                         ; name of a map by two numbers

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global Game_Options
  alignb    8                                                   ; addresses need multiples of 8
Game_Options:
  resb      Options_size                                        ; what the command line asks for
