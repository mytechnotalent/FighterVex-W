;
; FILE: looks.asm
;
; DESCRIPTION:
; FighterVex Looks. Finds out which textures move and which ones belong to a
; switch. Both lists come from the WAD files, from the lumps ANIMATED and
; SWITCHES, so no name of a texture is written here.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern Player_Time
extern Tex_Count
extern Tex_Table
extern TexFind
extern TexName
extern TexPlace
extern WadFind
extern WadGetLump
extern WadPackName

MAX_RANGES                    equ 1024                          ; most animations
MAX_PICTURES                  equ 63                            ; most pictures of an animation behind the first one
ANIMATED_BYTES                equ 23                            ; size of an entry of ANIMATED
LAST_NAME                     equ 1                             ; place of the last name in it
FIRST_NAME                    equ 10                            ; place of the first name in it
STEP_TIME                     equ 19                            ; place of the time in it
LAST_ENTRY                    equ 255                           ; kind of the entry behind the last one
USUAL_TIME                    equ 8                             ; time of a picture if the entry is wrong
LONGEST_TIME                  equ 10000                         ; longest time of a picture
SWITCH_BYTES                  equ 20                            ; size of an entry of SWITCHES
NAME_BYTES                    equ 9                             ; size of a name in both lists

; Textures between two places that follow each other (16 bytes)
struc Range
  .kind:                resd 1                                  ; KIND_FLAT or 0 for a wall
  .first:               resd 1                                  ; place of the first one
  .last:                resd 1                                  ; place of the last one
  .time:                resd 1                                  ; how long each shows, in steps of 1/35 second
endstruc

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Reads one entry of ANIMATED.
;
; @details Keeps the places of its first and last texture. An entry without them is left out.
;
; @param   rbx  entry
; @retval  None
;
Add_Range:
.Add_Range_Push_Registers:
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  movzx     edi, byte [rbx]                                     ; load the kind
  not       edi                                                 ; an even number is a floor
  and       edi, KIND_FLAT                                      ; keep the lowest bit
  lea       rcx, [rbx+FIRST_NAME]                               ; load address of the first name
  call      WadPackName                                         ; get it
  mov       rcx, rax                                            ; load the name
  mov       edx, edi                                            ; load the kind
  call      TexPlace                                            ; find its place
  mov       esi, eax                                            ; keep it
  test      eax, eax                                            ; test the place
  js        .Add_Range_Pop_Registers                            ; branch if it is not there
  lea       rcx, [rbx+LAST_NAME]                                ; load address of the last name
  call      WadPackName                                         ; get it
  mov       rcx, rax                                            ; load the name
  mov       edx, edi                                            ; load the kind
  call      TexPlace                                            ; find its place
  mov       ecx, eax                                            ; load the place
  sub       ecx, esi                                            ; calculate the distance
  dec       ecx                                                 ; one picture alone does not move
  cmp       ecx, MAX_PICTURES                                   ; compare with the longest animation
  jae       .Add_Range_Pop_Registers                            ; branch if it is none
  mov       edx, [Looks_Count]                                  ; load number of animations
  cmp       edx, MAX_RANGES                                     ; compare with the room
  jae       .Add_Range_Pop_Registers                            ; branch if there is none
  inc       dword [Looks_Count]                                 ; count it
  shl       edx, 4                                              ; calculate its place
  lea       r8, [Looks_Ranges]                                  ; load address of the list
  add       r8, rdx                                             ; calculate address of the entry
  mov       [r8+Range.kind], edi                                ; store the kind
  mov       [r8+Range.first], esi                               ; store the first place
  mov       [r8+Range.last], eax                                ; store the last place
  mov       eax, [rbx+STEP_TIME]                                ; load the time
  mov       ecx, USUAL_TIME                                     ; load the usual time
  lea       edx, [rax-1]                                        ; test for less than 1 too
  cmp       edx, LONGEST_TIME                                   ; compare with the longest time
  cmovae    eax, ecx                                            ; use the usual one if it is wrong
  cvtsi2ss  xmm0, eax                                           ; convert it
  movss     [r8+Range.time], xmm0                               ; store it
.Add_Range_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  ret                                                           ; return to caller

;
; @brief   Reads the list of animations.
;
; @details Runs once, after all WAD files are there.
;
; @param   None
; @retval  None
;
global LooksInit
LooksInit:
.LooksInit_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  mov       dword [Looks_Done], TEXTURE_SKY+1                   ; begin behind the sky
  mov       rcx, "ANIMATED"                                     ; load name of the list
  call      WadFind                                             ; find it
  mov       ecx, eax                                            ; load its number
  call      WadGetLump                                          ; get it
  test      rax, rax                                            ; test address
  jz        .LooksInit_Pop_Registers                            ; branch if nothing moves
  mov       rbx, [rax+Lump.data]                                ; load the first entry
  mov       esi, [rax+Lump.size]                                ; load the size
.LooksInit_Next:
  sub       esi, ANIMATED_BYTES                                 ; count down
  js        .LooksInit_Pop_Registers                            ; branch if all are read
  cmp       byte [rbx], LAST_ENTRY                              ; test for the end
  je        .LooksInit_Pop_Registers                            ; branch if it is there
  call      Add_Range                                           ; read the entry
  add       rbx, ANIMATED_BYTES                                 ; go to the next one
  jmp       .LooksInit_Next                                     ; repeat for the next entry
.LooksInit_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds out if a texture moves.
;
; @details Loads the texture that follows. That one is new and gets its own next one, so all of them are there in the end.
;
; @param   rsi  texture
; @param   rdi  its look
; @retval  None
;
Find_Animation:
.Find_Animation_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       rcx, [rsi+Texture.name]                             ; load the name
  mov       edx, [rsi+Texture.kind]                             ; load the kind
  call      TexPlace                                            ; find its place
  test      eax, eax                                            ; test the place
  js        .Find_Animation_Pop_Registers                       ; branch if it is not there
  lea       rbx, [Looks_Ranges]                                 ; load the first animation
  mov       edx, [Looks_Count]                                  ; load number of animations
.Find_Animation_Next:
  sub       edx, 1                                              ; count down
  js        .Find_Animation_Pop_Registers                       ; branch if it stands still
  mov       ecx, [rsi+Texture.kind]                             ; load the kind
  cmp       ecx, [rbx+Range.kind]                               ; compare with the animation
  jne       .Find_Animation_Skip                                ; branch if it is another kind
  cmp       eax, [rbx+Range.first]                              ; compare with the first place
  jb        .Find_Animation_Skip                                ; branch if it is before
  cmp       eax, [rbx+Range.last]                               ; compare with the last place
  jbe       .Find_Animation_Found                               ; branch if it belongs to it
.Find_Animation_Skip:
  add       rbx, Range_size                                     ; go to the next animation
  jmp       .Find_Animation_Next                                ; repeat for the next animation
.Find_Animation_Found:
  lea       ecx, [rax+1]                                        ; load the next place
  cmp       eax, [rbx+Range.last]                               ; test for the last one
  cmove     ecx, [rbx+Range.first]                              ; begin again behind it
  mov       edx, [rsi+Texture.kind]                             ; load the kind
  call      TexName                                             ; get the name
  mov       [Looks_Name], rax                                   ; store it
  lea       rcx, [Looks_Name]                                   ; load address of the name
  mov       edx, [rsi+Texture.kind]                             ; load the kind
  call      TexFind                                             ; load the texture
  test      eax, eax                                            ; test the texture
  jz        .Find_Animation_Pop_Registers                       ; branch if there is none
  mov       [rdi+Look.next], eax                                ; store it
  mov       eax, [rbx+Range.last]                               ; load the last place
  sub       eax, [rbx+Range.first]                              ; subtract the first one
  inc       eax                                                 ; calculate number of pictures
  mov       [rdi+Look.count], eax                               ; store it
  mov       eax, [rbx+Range.time]                               ; load the time
  mov       [rdi+Look.time], eax                                ; store it
.Find_Animation_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds out if a texture is a switch.
;
; @details An entry of SWITCHES holds two names. Each one becomes the other one.
;
; @param   rsi  texture
; @param   rdi  its look
; @retval  None
;
Find_Other:
.Find_Other_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      r12                                                 ; push r12 to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  mov       rcx, "SWITCHES"                                     ; load name of the list
  call      WadFind                                             ; find it
  mov       ecx, eax                                            ; load its number
  call      WadGetLump                                          ; get it
  test      rax, rax                                            ; test address
  jz        .Find_Other_Pop_Registers                           ; branch if there are no switches
  mov       rbx, [rax+Lump.data]                                ; load the first entry
  mov       r12d, [rax+Lump.size]                               ; load the size
.Find_Other_Next:
  sub       r12d, SWITCH_BYTES                                  ; count down
  js        .Find_Other_Pop_Registers                           ; branch if it is no switch
  cmp       word [rbx+2*NAME_BYTES], 0                          ; test for the end
  je        .Find_Other_Pop_Registers                           ; branch if it is no switch
  mov       rcx, rbx                                            ; load the first name
  call      WadPackName                                         ; get it
  lea       rcx, [rbx+NAME_BYTES]                               ; load the second name
  cmp       rax, [rsi+Texture.name]                             ; compare with the texture
  je        .Find_Other_Found                                   ; branch if it is the first one
  call      WadPackName                                         ; get the second name
  mov       rcx, rbx                                            ; load the first name
  cmp       rax, [rsi+Texture.name]                             ; compare with the texture
  je        .Find_Other_Found                                   ; branch if it is the second one
  add       rbx, SWITCH_BYTES                                   ; go to the next entry
  jmp       .Find_Other_Next                                    ; repeat for the next entry
.Find_Other_Found:
  xor       edx, edx                                            ; it is a wall
  call      TexFind                                             ; load the other texture
  mov       [rdi+Look.other], eax                               ; store it
.Find_Other_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds out how all new textures of a map change.
;
; @details Textures that it loads itself are tested too, until nothing new comes.
;
; @param   None
; @retval  None
;
global LooksLoad
LooksLoad:
.LooksLoad_Push_Registers:
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 40                                             ; reserve space on the stack
.LooksLoad_Next:
  mov       eax, [Looks_Done]                                   ; load number of tested textures
  cmp       eax, [Tex_Count]                                    ; compare with all textures
  jae       .LooksLoad_Pop_Registers                            ; branch if all are tested
  inc       dword [Looks_Done]                                  ; count it
  shl       eax, 4                                              ; calculate place of the look
  lea       rdi, [Looks]                                        ; load address of the looks
  add       rdi, rax                                            ; calculate address of the look
  lea       rsi, [Tex_Table]                                    ; load address of the textures
  lea       rsi, [rsi+rax*2]                                    ; calculate address of the texture
  cmp       dword [rsi+Texture.kind], KIND_SPRITE               ; test for a sprite
  je        .LooksLoad_Next                                     ; branch if it is one
  call      Find_Animation                                      ; test for an animation
  cmp       dword [rsi+Texture.kind], 0                         ; test for a wall
  jne       .LooksLoad_Next                                     ; branch if it is a floor
  call      Find_Other                                          ; test for a switch
  jmp       .LooksLoad_Next                                     ; repeat for the next texture
.LooksLoad_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  ret                                                           ; return to caller

;
; @brief   Moves the clock of the animations.
;
; @details It stands still with the game.
;
; @param   None
; @retval  None
;
global LooksUpdate
LooksUpdate:
.LooksUpdate_Start:
  movss     xmm0, [Looks_Time]                                  ; load the time
  addss     xmm0, [Player_Time]                                 ; add time of a frame
  movss     [Looks_Time], xmm0                                  ; store the time
  ret                                                           ; return to caller

;
; @brief   Finds the texture that shows now.
;
; @details Follows an animation as many steps as its time says.
;
; @param   ecx  texture
; @retval  eax  texture that shows
;
global LookShown
LookShown:
.LookShown_Start:
  lea       r8, [Looks]                                         ; load address of the looks
  mov       eax, ecx                                            ; load the texture
  mov       r9d, ecx                                            ; load the texture
  shl       r9d, 4                                              ; calculate place of the look
  mov       ecx, [r8+r9+Look.count]                             ; load number of pictures
  test      ecx, ecx                                            ; test it
  jz        .LookShown_Return                                   ; branch if it stands still
  movss     xmm0, [Looks_Time]                                  ; load the time
  mulss     xmm0, [Looks_Steps]                                 ; calculate steps of 1/35 second
  divss     xmm0, [r8+r9+Look.time]                             ; calculate number of pictures
  mov       r10d, eax                                           ; keep the texture
  cvttss2si eax, xmm0                                           ; convert the number
  xor       edx, edx                                            ; clear the upper half
  div       ecx                                                 ; leave out whole rounds
  mov       eax, r10d                                           ; load the texture
.LookShown_Next:
  sub       edx, 1                                              ; count down
  js        .LookShown_Return                                   ; branch if it is the right one
  shl       eax, 4                                              ; calculate place of the look
  mov       eax, [r8+rax+Look.next]                             ; go to the next picture
  jmp       .LookShown_Next                                     ; repeat for the next picture
.LookShown_Return:
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Looks_Steps:
  dd        35.0                                                ; steps of one second

;
; Variables.
; The .bss section is used for data that starts as zero.
;
section .bss                                                    ; section of variables

global Looks
Looks:
  resb      Look_size*MAX_TEXTURES                              ; how every texture changes
Looks_Ranges:
  resb      Range_size*MAX_RANGES                               ; all animations
Looks_Name:
  resq      1                                                   ; name of a texture
Looks_Count:
  resd      1                                                   ; number of animations
Looks_Done:
  resd      1                                                   ; number of tested textures
Looks_Time:
  resd      1                                                   ; clock of the animations
