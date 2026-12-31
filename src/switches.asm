;
; FILE: switches.asm
;
; DESCRIPTION:
; FighterVex Switches. Changes the look of a switch that somebody uses. Which
; textures are switches comes from the WAD files, see looks.asm.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern EventSwitch
extern Looks
extern Map_Line_Count
extern Map_Lines
extern Map_Sides
extern MapLineEnds
extern Net_Role
extern Player_Time
extern SoundAt

MAX_SWITCHES                  equ 32                            ; most switches that come back at the same time

; Clock of a switch that comes back (16 bytes)
struc Clock
  .line:                resq 1                                  ; its line, or 0
  .time:                resd 1                                  ; seconds until it comes back
  .pad:                 resd 1                                  ; keeps the size a power of 2
endstruc

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Finds the switch on a side.
;
; @details Looks above the opening, in it and below it.
;
; @param   rcx  MapSide
; @retval  rax  address of the texture in it, or 0
;
Find_Part:
.Find_Part_Start:
  lea       r9, [Looks]                                         ; load address of the looks
  lea       rax, [rcx+MapSide.upper]                            ; load the upper part
  mov       edx, [rax]                                          ; load its texture
  shl       edx, 4                                              ; calculate place of the look
  cmp       dword [r9+rdx+Look.other], 0                        ; test for a switch
  jne       .Find_Part_Return                                   ; branch if it is one
  lea       rax, [rcx+MapSide.middle]                           ; load the middle part
  mov       edx, [rax]                                          ; load its texture
  shl       edx, 4                                              ; calculate place of the look
  cmp       dword [r9+rdx+Look.other], 0                        ; test for a switch
  jne       .Find_Part_Return                                   ; branch if it is one
  lea       rax, [rcx+MapSide.lower]                            ; load the lower part
  mov       edx, [rax]                                          ; load its texture
  shl       edx, 4                                              ; calculate place of the look
  cmp       dword [r9+rdx+Look.other], 0                        ; test for a switch
  jne       .Find_Part_Return                                   ; branch if it is one
  xor       eax, eax                                            ; there is no switch
.Find_Part_Return:
  ret                                                           ; return to caller

;
; @brief   Finds all switches of a new map.
;
; @details A switch is a line that does something and shows a texture of the list.
;
; @param   None
; @retval  None
;
global SwitchesLoad
SwitchesLoad:
.SwitchesLoad_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  lea       rax, [Switches]                                     ; load address of the clocks
  mov       ecx, MAX_SWITCHES                                   ; load number of clocks
.SwitchesLoad_Clear:
  mov       qword [rax+Clock.line], 0                           ; stop the clock
  add       rax, Clock_size                                     ; go to the next one
  dec       ecx                                                 ; count down
  jnz       .SwitchesLoad_Clear                                 ; repeat for the next clock
  mov       rbx, [Map_Lines]                                    ; load the first line
  mov       esi, [Map_Line_Count]                               ; load number of lines
.SwitchesLoad_Next:
  sub       esi, 1                                              ; count down
  js        .SwitchesLoad_Pop_Registers                         ; branch if all are tested
  mov       dword [rbx+MapLine.look], 0                         ; it is no switch yet
  cmp       dword [rbx+MapLine.special], 0                      ; test what it does
  je        .SwitchesLoad_Skip                                  ; branch if it does nothing
  mov       ecx, [rbx+MapLine.front]                            ; load the front side
  test      ecx, ecx                                            ; test for a side
  js        .SwitchesLoad_Skip                                  ; branch if there is none
  shl       rcx, 5                                              ; calculate its place
  add       rcx, [Map_Sides]                                    ; calculate its address
  call      Find_Part                                           ; look for a switch
  test      rax, rax                                            ; test result
  jz        .SwitchesLoad_Skip                                  ; branch if there is none
  mov       dword [rbx+MapLine.look], LOOK_SWITCH               ; remember it
.SwitchesLoad_Skip:
  add       rbx, MapLine_size                                   ; go to the next line
  jmp       .SwitchesLoad_Next                                  ; repeat for the next line
.SwitchesLoad_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Gives the side of a line as it looks now.
;
; @details A pressed switch gets a copy with the other texture, because lines may share a side.
;
; @param   rcx  MapLine
; @param   rdx  MapSide
; @param   r8d  0 for the front side
; @retval  rax  MapSide to draw
;
global SwitchSide
SwitchSide:
.SwitchSide_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  mov       rax, rdx                                            ; load the side
  test      r8d, r8d                                            ; test for the front
  jnz       .SwitchSide_Pop_Registers                           ; branch if it is the back
  test      dword [rcx+MapLine.look], LOOK_PRESSED              ; test for a pressed switch
  jz        .SwitchSide_Pop_Registers                           ; branch if it is none
  movups    xmm0, [rdx]                                         ; load the first half
  movups    xmm1, [rdx+16]                                      ; load the second half
  lea       rcx, [Switch_Side]                                  ; load address of the copy
  movaps    [rcx], xmm0                                         ; store the first half
  movaps    [rcx+16], xmm1                                      ; store the second half
  call      Find_Part                                           ; find the switch
  test      rax, rax                                            ; test result
  jz        .SwitchSide_Copy                                    ; branch if there is none
  mov       edx, [rax]                                          ; load its texture
  shl       edx, 4                                              ; calculate place of the look
  lea       r8, [Looks]                                         ; load address of the looks
  mov       edx, [r8+rdx+Look.other]                            ; load the other texture
  mov       [rax], edx                                          ; store it
.SwitchSide_Copy:
  lea       rax, [Switch_Side]                                  ; load address of the copy
.SwitchSide_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Plays the sound of a switch.
;
; @details It comes from the start of the line.
;
; @param   rcx  MapLine
; @retval  None
;
Click:
.Click_Push_Registers:
  sub       rsp, 56                                             ; reserve space on the stack
  call      MapLineEnds                                         ; get the place
  movss     [rsp+32], xmm0                                      ; store X
  movss     [rsp+36], xmm1                                      ; store Y
  mov       rcx, "DSSWTCHN"                                     ; load sound of a switch
  lea       rdx, [rsp+32]                                       ; load address of the place
  call      SoundAt                                             ; play it
.Click_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Lets a switch come back after a second.
;
; @details Without a free clock the switch does not change.
;
; @param   rcx  MapLine
; @retval  eax  1 if a clock runs, else 0
;
Start_Clock:
.Start_Clock_Start:
  lea       rdx, [Switches]                                     ; load address of the clocks
  mov       r8d, MAX_SWITCHES                                   ; load number of clocks
  xor       eax, eax                                            ; there is none yet
.Start_Clock_Next:
  cmp       qword [rdx+Clock.line], 0                           ; test the clock
  je        .Start_Clock_Found                                  ; branch if it is free
  add       rdx, Clock_size                                     ; go to the next one
  dec       r8d                                                 ; count down
  jnz       .Start_Clock_Next                                   ; repeat for the next clock
  ret                                                           ; return to caller
.Start_Clock_Found:
  mov       [rdx+Clock.line], rcx                               ; store the line
  mov       eax, [Switches_Wait]                                ; load the time
  mov       [rdx+Clock.time], eax                               ; store it
  mov       eax, 1                                              ; the clock runs
  ret                                                           ; return to caller

;
; @brief   Presses a switch.
;
; @details The host tells the others. A line without a switch stays as it is.
;
; @param   rcx  MapLine
; @param   edx  SWITCH_ number
; @retval  None
;
global SwitchPress
SwitchPress:
.SwitchPress_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; load the line
  mov       esi, edx                                            ; load how it works
  mov       eax, [rbx+MapLine.look]                             ; load its look
  cmp       eax, LOOK_SWITCH                                    ; test for a switch that is not pressed
  jne       .SwitchPress_Pop_Registers                          ; branch if it is none
  or        eax, LOOK_PRESSED|LOOK_STAYS                        ; press it for ever
  test      esi, esi                                            ; test how it works
  jnz       .SwitchPress_Store                                  ; branch if it works one time
  call      Start_Clock                                         ; let it come back
  test      eax, eax                                            ; test result
  jz        .SwitchPress_Pop_Registers                          ; branch if it can not come back
  mov       eax, LOOK_SWITCH|LOOK_PRESSED                       ; press it for a while
.SwitchPress_Store:
  mov       [rbx+MapLine.look], eax                             ; store its look
  mov       dword [Switches_Moved], 1                           ; the picture has to change
  cmp       dword [Net_Role], ROLE_HOST                         ; test for a host
  jne       .SwitchPress_Sound                                  ; branch if this is none
  mov       rcx, rbx                                            ; load the line
  mov       edx, esi                                            ; load how it works
  mov       r8d, ALL_PLAYERS                                    ; tell it everybody
  call      EventSwitch                                         ; tell the others
.SwitchPress_Sound:
  cmp       esi, SWITCH_SILENT                                  ; test for a sound
  je        .SwitchPress_Pop_Registers                          ; branch if there is none
  mov       rcx, rbx                                            ; load the line
  call      Click                                               ; play the sound
.SwitchPress_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tells a new player which switches are pressed.
;
; @details Those that come back do it on their own.
;
; @param   ecx  bits of the players
; @retval  None
;
global SwitchesSend
SwitchesSend:
.SwitchesSend_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       edi, ecx                                            ; load the players
  mov       rbx, [Map_Lines]                                    ; load the first line
  mov       esi, [Map_Line_Count]                               ; load number of lines
.SwitchesSend_Next:
  sub       esi, 1                                              ; count down
  js        .SwitchesSend_Pop_Registers                         ; branch if all are told
  mov       rcx, rbx                                            ; load the line
  add       rbx, MapLine_size                                   ; go to the next one
  test      dword [rcx+MapLine.look], LOOK_STAYS                ; test for a pressed switch
  jz        .SwitchesSend_Next                                  ; branch if it is none
  mov       edx, SWITCH_SILENT                                  ; it was pressed long ago
  mov       r8d, edi                                            ; load the players
  call      EventSwitch                                         ; tell them
  jmp       .SwitchesSend_Next                                  ; repeat for the next line
.SwitchesSend_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Lets switches come back.
;
; @details Runs once per frame.
;
; @param   None
; @retval  eax  1 if a switch changed since the last call, else 0
;
global SwitchesUpdate
SwitchesUpdate:
.SwitchesUpdate_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  lea       rbx, [Switches]                                     ; load address of the clocks
  mov       esi, MAX_SWITCHES                                   ; load number of clocks
.SwitchesUpdate_Next:
  mov       rcx, [rbx+Clock.line]                               ; load the line
  test      rcx, rcx                                            ; test the clock
  jz        .SwitchesUpdate_Skip                                ; branch if it stands
  movss     xmm0, [rbx+Clock.time]                              ; load the time
  subss     xmm0, [Player_Time]                                 ; subtract time of a frame
  movss     [rbx+Clock.time], xmm0                              ; store the time
  xorps     xmm1, xmm1                                          ; load 0
  comiss    xmm0, xmm1                                          ; test the time
  ja        .SwitchesUpdate_Skip                                ; branch if it waits
  mov       qword [rbx+Clock.line], 0                           ; stop the clock
  mov       dword [rcx+MapLine.look], LOOK_SWITCH               ; release the switch
  mov       dword [Switches_Moved], 1                           ; the picture has to change
  call      Click                                               ; play the sound
.SwitchesUpdate_Skip:
  add       rbx, Clock_size                                     ; go to the next clock
  dec       esi                                                 ; count down
  jnz       .SwitchesUpdate_Next                                ; repeat for the next clock
  xor       eax, eax                                            ; load 0
  xchg      eax, [Switches_Moved]                               ; load and clear the result
.SwitchesUpdate_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Switches_Wait:
  dd        1.0                                                 ; seconds until a switch comes back

;
; Variables.
; The .bss section is used for data that starts as zero.
;
section .bss                                                    ; section of variables

  alignb    16                                                  ; address for copies of 16 bytes
Switch_Side:
  resb      MapSide_size                                        ; copy of a side with a pressed switch
Switches:
  resb      Clock_size*MAX_SWITCHES                             ; clocks of all switches that come back
Switches_Moved:
  resd      1                                                   ; 1 if a switch changed
