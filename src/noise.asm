;
; FILE: noise.asm
;
; DESCRIPTION:
; FighterVex Noise. Spreads the noise of a shot from room to room, so enemies wake up
; behind a corner. Closed doors stop it.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern EventShot
extern GridSector
extern Map_Sector_Count
extern Map_Sectors
extern MapFindSector
extern MapSideSector
extern MemAlloc
extern MemFree
extern Net_Role

NOISE_WEAK                    equ 2                             ; weakest noise that is heard

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Prepares the noise of a new map.
;
; @details One block holds a mark for each sector and the sectors that wait.
;
; @param   None
; @retval  None
;
global NoiseLoad
NoiseLoad:
.NoiseLoad_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  mov       rcx, [Noise_Marks]                                  ; load the old block
  call      MemFree                                             ; release it
  mov       ecx, [Map_Sector_Count]                             ; load number of sectors
  lea       ecx, [rcx*4+4]                                      ; one mark for each, and two waiting places
  imul      ecx, ecx, 3                                         ; every sector can wait twice
  call      MemAlloc                                            ; get memory, it is all zero
  mov       [Noise_Marks], rax                                  ; store address of the marks
.NoiseLoad_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Tests if a sector heard the last shot.
;
; @details Needs no stack.
;
; @param   rcx  the sector, or 0
; @retval  eax  not 0 if it did
;
global NoiseHeard
NoiseHeard:
.NoiseHeard_Start:
  xor       eax, eax                                            ; load result, nothing was heard
  test      rcx, rcx                                            ; test the sector
  jz        .NoiseHeard_Return                                  ; branch if there is none
  mov       rdx, [Noise_Marks]                                  ; load address of the marks
  test      rdx, rdx                                            ; test the memory
  jz        .NoiseHeard_Return                                  ; branch if there is none
  sub       rcx, [Map_Sectors]                                  ; calculate place of the sector
  shr       rcx, 5                                              ; divide by the size of a sector
  mov       eax, [rdx+rcx*4]                                    ; load its mark
.NoiseHeard_Return:
  ret                                                           ; return to caller

;
; @brief   Marks a sector and lets it wait.
;
; @details A mark of 1 is loud, 2 is behind one line that makes noise weaker. A
;          sector waits again only if it gets louder, so at most twice.
;
; @param   rcx  the sector
; @param   edx  the mark
; @retval  None
;
Mark_Noise:
.Mark_Noise_Start:
  sub       rcx, [Map_Sectors]                                  ; calculate place of the sector
  shr       rcx, 5                                              ; divide by the size of a sector
  mov       r8, [Noise_Marks]                                   ; load address of the marks
  mov       eax, [r8+rcx*4]                                     ; load the old mark
  test      eax, eax                                            ; test the mark
  jz        .Mark_Noise_Store                                   ; branch if it is new
  cmp       eax, edx                                            ; compare the marks
  jbe       .Mark_Noise_Return                                  ; branch if it is not louder now
.Mark_Noise_Store:
  mov       [r8+rcx*4], edx                                     ; store the mark
  mov       eax, [Map_Sector_Count]                             ; load number of sectors
  add       eax, [Noise_Last]                                   ; calculate the waiting place
  mov       [r8+rax*4], ecx                                     ; store the sector
  inc       dword [Noise_Last]                                  ; count it
.Mark_Noise_Return:
  ret                                                           ; return to caller

;
; @brief   Lets noise go through a line.
;
; @details None.
;
; @param   rcx  the line
; @param   rdx  sector that is loud
; @param   r8d  its mark
; @retval  None
;
Cross_Noise:
.Cross_Noise_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the line
  mov       rsi, rdx                                            ; keep the sector
  mov       edi, r8d                                            ; keep the mark
.Cross_Noise_Other:
  mov       ecx, [rbx+MapLine.back]                             ; load the back side
  call      MapSideSector                                       ; get its sector
  cmp       rax, rsi                                            ; compare with the loud sector
  jne       .Cross_Noise_Opening                                ; branch if it is the other one
  mov       ecx, [rbx+MapLine.front]                            ; load the front side
  call      MapSideSector                                       ; get its sector
.Cross_Noise_Opening:
  test      rax, rax                                            ; test the sector
  jz        .Cross_Noise_Pop_Registers                          ; branch if there is only a wall
  movss     xmm0, [rax+MapSector.floor]                         ; load its floor
  maxss     xmm0, [rsi+MapSector.floor]                         ; take the higher floor
  movss     xmm1, [rax+MapSector.ceiling]                       ; load its ceiling
  minss     xmm1, [rsi+MapSector.ceiling]                       ; take the lower ceiling
  comiss    xmm0, xmm1                                          ; compare them
  jae       .Cross_Noise_Pop_Registers                          ; branch if the way is closed
  test      dword [rbx+MapLine.flags], LINE_SOFTENS             ; test if the line makes noise weaker
  jz        .Cross_Noise_Mark                                   ; branch if it does not
  inc       edi                                                 ; make it weaker
  cmp       edi, NOISE_WEAK                                     ; compare with the weakest noise
  ja        .Cross_Noise_Pop_Registers                          ; branch if nothing is left
.Cross_Noise_Mark:
  mov       rcx, rax                                            ; load the sector
  mov       edx, edi                                            ; load the mark
  call      Mark_Noise                                          ; mark it
.Cross_Noise_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Lets noise go out of one sector.
;
; @details None.
;
; @param   ecx  number of the sector
; @retval  None
;
Leave_Sector:
.Leave_Sector_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rax, [Noise_Marks]                                  ; load address of the marks
  mov       r12d, [rax+rcx*4]                                   ; load mark of the sector
  mov       edi, ecx                                            ; load the number
  shl       rdi, 5                                              ; multiply by the size of a sector
  add       rdi, [Map_Sectors]                                  ; calculate address of the sector
  mov       rcx, rdi                                            ; load the sector
  call      GridSector                                          ; get its lines
  mov       rbx, rax                                            ; keep the lines
  mov       esi, ecx                                            ; keep the number
.Leave_Sector_Next:
  sub       esi, 1                                              ; count down
  js        .Leave_Sector_Pop_Registers                         ; branch if all lines are done
  mov       rcx, [rbx]                                          ; load the line
  add       rbx, 8                                              ; go to the next one
  mov       rdx, rdi                                            ; load the sector
  mov       r8d, r12d                                           ; load its mark
  call      Cross_Noise                                         ; go through the line
  jmp       .Leave_Sector_Next                                  ; repeat for the next line
.Leave_Sector_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Makes noise at a body.
;
; @details None.
;
; @param   rcx  the body
; @retval  None
;
global NoiseMake
NoiseMake:
.NoiseMake_Start:
  cmp       dword [Net_Role], ROLE_CLIENT                       ; test for a client
  je        EventShot                                           ; branch if so, the enemies listen at the host
.NoiseMake_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, [Noise_Marks]                                  ; load address of the marks
  test      rbx, rbx                                            ; test the memory
  jz        .NoiseMake_Pop_Registers                            ; branch if there is none
  movss     xmm0, [rcx+Body.x]                                  ; load X
  movss     xmm1, [rcx+Body.y]                                  ; load Y
  call      MapFindSector                                       ; find the sector
  test      rax, rax                                            ; test the sector
  jz        .NoiseMake_Pop_Registers                            ; branch if there is none
  mov       ecx, [Map_Sector_Count]                             ; load number of sectors
.NoiseMake_Clear:
  mov       dword [rbx+rcx*4-4], 0                              ; forget the last noise
  dec       ecx                                                 ; go to the sector in front
  jnz       .NoiseMake_Clear                                    ; branch until all are quiet
  mov       dword [Noise_Last], 0                               ; nobody waits
  mov       rcx, rax                                            ; load the sector
  mov       edx, 1                                              ; load the loudest mark
  call      Mark_Noise                                          ; mark it
  xor       ebx, ebx                                            ; start with the first sector that waits
.NoiseMake_Next:
  cmp       ebx, [Noise_Last]                                   ; compare with the last one
  jae       .NoiseMake_Pop_Registers                            ; branch if nobody waits
  mov       eax, [Map_Sector_Count]                             ; load number of sectors
  add       eax, ebx                                            ; calculate the waiting place
  mov       rcx, [Noise_Marks]                                  ; load address of the marks
  mov       ecx, [rcx+rax*4]                                    ; load the sector
  call      Leave_Sector                                        ; go to its neighbors
  inc       ebx                                                 ; go to the next one
  jmp       .NoiseMake_Next                                     ; repeat for the next one
.NoiseMake_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Variables.
; The .bss section is used for data that starts as zero.
;
section .bss                                                    ; section of variables

  alignb    8                                                   ; addresses need multiples of 8
Noise_Marks:
  resq      1                                                   ; marks of all sectors, then the ones that wait
Noise_Last:
  resd      1                                                   ; number of sectors that waited
