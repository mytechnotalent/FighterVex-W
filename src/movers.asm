;
; FILE: movers.asm
;
; DESCRIPTION:
; FighterVex Movers. Runs the lifts and doors of Ultimate Doom Builder: the
; standard line actions move the floor or the ceiling of the tagged sectors.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern EnemiesHead
extern EventSoundAt
extern EventUse
extern GridSector
extern Map_Line_Count
extern Map_Lines
extern Map_Sector_Count
extern Map_Sectors
extern MapFindSector
extern MapLineEnds
extern MapSideSector
extern MateNext
extern Net_Role
extern Player_Time
extern SwitchPress

MAX_MOVERS                    equ 256                           ; most sectors that move at once
KIND_LIFT                     equ 0                             ; floor goes down, waits and comes back
KIND_DOOR                     equ 1                             ; ceiling goes up, waits and comes back
KIND_OPEN                     equ 2                             ; ceiling goes up and stays
STATE_AWAY                    equ 0                             ; it leaves its home
STATE_WAIT                    equ 1                             ; it waits
STATE_BACK                    equ 2                             ; it goes home

; What a line action does (32 bytes)
struc Action
  .special:             resd 1                                  ; number of the action, 0 ends the table
  .walk:                resd 1                                  ; MOVER_USE or MOVER_WALK
  .once:                resd 1                                  ; 1 if it works only once
  .kind:                resd 1                                  ; KIND_ number
  .speed:               resd 1                                  ; units per second
  .near:                resd 1                                  ; 1 for the sector behind the line, 0 for the tag
  .card:                resd 1                                  ; key that it needs, or 0
  .pad:                 resd 1                                  ; keeps the size a power of 2
endstruc

; One sector that moves (48 bytes)
struc Mover
  .sector:              resq 1                                  ; the sector, 0 for a free place
  .height:              resq 1                                  ; address of the height that changes
  .goal:                resd 1                                  ; height far from home
  .home:                resd 1                                  ; height at home
  .speed:               resd 1                                  ; units per second
  .time:                resd 1                                  ; seconds left to wait
  .state:               resd 1                                  ; STATE_ number
  .kind:                resd 1                                  ; KIND_ number
  .pad:                 resq 1                                  ; keeps the size a multiple of 16
endstruc

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Finds out what a line does.
;
; @details Exits are not in this table.
;
; @param   ecx  number of the action
; @retval  rax  address of the action, or 0
;
Find_Action:
.Find_Action_Start:
  lea       rax, [Movers_Actions]                               ; load the first action
.Find_Action_Next:
  mov       edx, [rax+Action.special]                           ; load its number
  test      edx, edx                                            ; test for the end of the table
  jz        .Find_Action_None                                   ; branch if it ends
  cmp       edx, ecx                                            ; compare the numbers
  je        .Find_Action_Return                                 ; branch if it is found
  add       rax, Action_size                                    ; go to the next one
  jmp       .Find_Action_Next                                   ; repeat for the next one
.Find_Action_None:
  xor       eax, eax                                            ; load result, nothing found
.Find_Action_Return:
  ret                                                           ; return to caller

;
; @brief   Tests if a line is used by hand.
;
; @details Used by the search for the nearest switch.
;
; @param   rcx  line
; @retval  eax  1 if it is, else 0
;
global MoverHand
MoverHand:
.MoverHand_Start:
  sub       rsp, 40                                             ; reserve shadow space
  mov       ecx, [rcx+MapLine.special]                          ; load what it does
  call      Find_Action                                         ; find it
  test      rax, rax                                            ; test result
  jz        .MoverHand_Pop_Registers                            ; branch if it moves nothing
  cmp       dword [rax+Action.walk], MOVER_USE                  ; compare with use by hand
  sete      al                                                  ; set result if it is
  movzx     eax, al                                             ; keep the result byte only
.MoverHand_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Finds the key that a line needs.
;
; @details The numbers of the actions are the standard ones of Doom.
;
; @param   rcx  MapLine
; @retval  eax  CARD_ bit, or 0
;
global MoverCard
MoverCard:
.MoverCard_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  mov       ecx, [rcx+MapLine.special]                          ; load the action
  call      Find_Action                                         ; find it
  test      rax, rax                                            ; test result
  jz        .MoverCard_Pop_Registers                            ; branch if it moves nothing
  mov       eax, [rax+Action.card]                              ; load the key
.MoverCard_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Finds the goal of a sector.
;
; @details A lift goes to the lowest floor around it, a door to 4 units below
;          the lowest ceiling around it.
;
; @param   rcx   sector
; @param   edx   KIND_ number
; @retval  xmm0  height
;
Find_Goal:
.Find_Goal_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  push      r13                                                 ; push r13 to the stack
  sub       rsp, 48                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the sector
  mov       r12d, edx                                           ; keep the kind
  movss     xmm0, [rbx+MapSector.floor]                         ; a lift starts with its own floor
  test      edx, edx                                            ; test for a lift
  jz        .Find_Goal_Lines                                    ; branch if it is one
  movss     xmm0, [Movers_High]                                 ; a door starts very high
.Find_Goal_Lines:
  movss     [rsp+32], xmm0                                      ; keep the height so far
  call      GridSector                                          ; get the lines of the sector
  mov       rsi, rax                                            ; keep the first one
  mov       edi, ecx                                            ; keep their number
.Find_Goal_Next:
  sub       edi, 1                                              ; count down
  js        .Find_Goal_Done                                     ; branch if all are done
  mov       r13, [rsi]                                          ; load the line
  add       rsi, 8                                              ; go to the next one
  mov       ecx, [r13+MapLine.front]                            ; load the right side
  call      MapSideSector                                       ; get its sector
  cmp       rax, rbx                                            ; compare with this sector
  jne       .Find_Goal_Compare                                  ; branch if it is another one
  mov       ecx, [r13+MapLine.back]                             ; load the left side
  call      MapSideSector                                       ; get its sector
.Find_Goal_Compare:
  test      rax, rax                                            ; test the sector
  jz        .Find_Goal_Next                                     ; branch if there is none
  movss     xmm0, [rax+MapSector.floor]                         ; load its floor
  test      r12d, r12d                                          ; test for a lift
  jz        .Find_Goal_Lower                                    ; branch if it is one
  movss     xmm0, [rax+MapSector.ceiling]                       ; load its ceiling
  subss     xmm0, [Movers_Gap]                                  ; leave a gap
.Find_Goal_Lower:
  minss     xmm0, [rsp+32]                                      ; take the lower one
  movss     [rsp+32], xmm0                                      ; keep it
  jmp       .Find_Goal_Next                                     ; repeat for the next line
.Find_Goal_Done:
  movss     xmm0, [rsp+32]                                      ; load the result
.Find_Goal_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       r13                                                 ; pop r13 from the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds a mover for a sector.
;
; @details If the sector already moves, a door that closes opens again.
;
; @param   rcx  sector
; @retval  rax  free place, or 0 if nothing has to be done
;
Find_Place:
.Find_Place_Start:
  xor       eax, eax                                            ; no free place is found yet
  lea       rdx, [Movers]                                       ; load the first mover
  mov       r8d, MAX_MOVERS                                     ; load number of places
.Find_Place_Next:
  cmp       [rdx+Mover.sector], rcx                             ; compare the sectors
  je        .Find_Place_Busy                                    ; branch if it already moves
  cmp       qword [rdx+Mover.sector], 0                         ; test for a free place
  cmove     rax, rdx                                            ; keep it
  add       rdx, Mover_size                                     ; go to the next one
  dec       r8d                                                 ; count down
  jnz       .Find_Place_Next                                    ; branch until all are done
  ret                                                           ; return to caller
.Find_Place_Busy:
  xor       eax, eax                                            ; load result, nothing to do
  cmp       dword [rdx+Mover.kind], KIND_LIFT                   ; test for a lift
  je        .Find_Place_Return                                  ; branch if it is one
  cmp       dword [rdx+Mover.state], STATE_BACK                 ; test if it closes
  jne       .Find_Place_Return                                  ; branch if it does not
  mov       dword [rdx+Mover.state], STATE_AWAY                 ; open it again
.Find_Place_Return:
  ret                                                           ; return to caller

;
; @brief   Starts to move a sector.
;
; @details Does nothing if it already moves.
;
; @param   rcx  sector
; @param   rdx  action
; @retval  None
;
Start_Mover:
.Start_Mover_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rsi, rcx                                            ; keep the sector
  mov       rdi, rdx                                            ; keep the action
  call      Find_Place                                          ; find a free place
  test      rax, rax                                            ; test it
  jz        .Start_Mover_Pop_Registers                          ; branch if there is nothing to do
  mov       rbx, rax                                            ; load the mover
  inc       dword [Movers_Started]                              ; count it
  mov       rcx, rsi                                            ; load the sector
  mov       edx, [rdi+Action.kind]                              ; load the kind
  call      Find_Goal                                           ; find the goal
  movss     [rbx+Mover.goal], xmm0                              ; store it
  mov       [rbx+Mover.sector], rsi                             ; store the sector
  mov       eax, [rdi+Action.kind]                              ; load the kind
  mov       [rbx+Mover.kind], eax                               ; store it
  mov       ecx, [rdi+Action.speed]                             ; load the speed
  mov       [rbx+Mover.speed], ecx                              ; store it
  mov       dword [rbx+Mover.state], STATE_AWAY                 ; it leaves its home
  mov       ecx, [rsi+MapSector.floor]                          ; home of a lift is its floor, a door closes there
  mov       [rbx+Mover.home], ecx                               ; store it
  lea       rdx, [rsi+MapSector.floor]                          ; a lift moves its floor
  lea       r8, [rsi+MapSector.ceiling]                         ; a door moves its ceiling
  test      eax, eax                                            ; test the kind
  cmovnz    rdx, r8                                             ; choose the height
  mov       [rbx+Mover.height], rdx                             ; store its address
  mov       rcx, "DSPSTART"                                     ; load sound of a lift
  mov       rdx, "DSDOROPN"                                     ; load sound of a door
  test      eax, eax                                            ; test the kind
  cmovnz    rcx, rdx                                            ; choose the sound
  mov       rdx, rsi                                            ; load the sector
  call      Play_There                                          ; play it
.Start_Mover_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Calls a function for all sectors that a line moves.
;
; @details Either the sector behind the line, or all with its tag.
;
; @param   rcx  line
; @param   rdx  action
; @param   r8   function that gets the sector and the action
; @retval  None
;
Each_Sector:
.Each_Sector_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  push      r13                                                 ; push r13 to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rdi, rdx                                            ; keep the action
  mov       r13, r8                                             ; keep the function
  mov       r12d, [rcx+MapLine.tag]                             ; keep the tag
  cmp       dword [rdi+Action.near], 0                          ; test for the sector behind the line
  je        .Each_Sector_Tag                                    ; branch if the tag counts
  mov       ecx, [rcx+MapLine.back]                             ; load the left side
  call      MapSideSector                                       ; get its sector
  test      rax, rax                                            ; test the sector
  jz        .Each_Sector_Pop_Registers                          ; branch if there is none
  mov       rcx, rax                                            ; load the sector
  mov       rdx, rdi                                            ; load the action
  call      r13                                                 ; call the function
  jmp       .Each_Sector_Pop_Registers                          ; branch to the end
.Each_Sector_Tag:
  test      r12d, r12d                                          ; test for no tag
  jz        .Each_Sector_Pop_Registers                          ; branch if there is none
  mov       rbx, [Map_Sectors]                                  ; load the first sector
  mov       esi, [Map_Sector_Count]                             ; load number of sectors
.Each_Sector_Next:
  sub       esi, 1                                              ; count down
  js        .Each_Sector_Pop_Registers                          ; branch if all are done
  mov       rcx, rbx                                            ; load the sector
  add       rbx, MapSector_size                                 ; go to the next one
  cmp       [rcx+MapSector.tag], r12d                           ; compare the tags
  jne       .Each_Sector_Next                                   ; branch if they differ
  mov       rdx, rdi                                            ; load the action
  call      r13                                                 ; call the function
  jmp       .Each_Sector_Next                                   ; repeat for the next sector
.Each_Sector_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       r13                                                 ; pop r13 from the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Starts what a line moves.
;
; @details A line that works only once forgets its action.
;
; @param   rcx  line
; @param   edx  MOVER_USE or MOVER_WALK
; @retval  None
;
global MoverTrigger
MoverTrigger:
.MoverTrigger_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the line
  mov       esi, edx                                            ; keep how it is used
  mov       ecx, [rbx+MapLine.special]                          ; load what it does
  call      Find_Action                                         ; find it
  test      rax, rax                                            ; test result
  jz        .MoverTrigger_Pop_Registers                         ; branch if it moves nothing
  cmp       [rax+Action.walk], esi                              ; compare how it is used
  jne       .MoverTrigger_Pop_Registers                         ; branch if it needs the other way
  mov       rsi, rax                                            ; keep the action
  cmp       dword [Net_Role], ROLE_CLIENT                       ; test for a client
  jne       .MoverTrigger_Move                                  ; branch if lifts and doors move here
  mov       rcx, rbx                                            ; load the line
  mov       edx, [rsi+Action.walk]                              ; load the way
  call      EventUse                                            ; ask the host
  jmp       .MoverTrigger_Pop_Registers                         ; branch to the end
.MoverTrigger_Move:
  mov       rax, rsi                                            ; load the action
  mov       rcx, rbx                                            ; load the line
  mov       rdx, rax                                            ; load the action
  lea       r8, [Start_Mover]                                   ; load the function
  mov       dword [Movers_Started], 0                           ; nothing is started yet
  call      Each_Sector                                         ; start all sectors
  cmp       dword [Movers_Started], 0                           ; test if something started
  je        .MoverTrigger_Pop_Registers                         ; branch if nothing did
  cmp       dword [rsi+Action.walk], MOVER_USE                  ; test for a hand
  jne       .MoverTrigger_Once                                  ; branch if somebody walked over it
  cmp       dword [rsi+Action.near], 0                          ; test for a door
  jne       .MoverTrigger_Once                                  ; branch if it is no switch
  mov       rcx, rbx                                            ; load the line
  mov       edx, [rsi+Action.once]                              ; load how often it works
  call      SwitchPress                                         ; change its look
.MoverTrigger_Once:
  cmp       dword [rsi+Action.once], 0                          ; test if it works only once
  je        .MoverTrigger_Pop_Registers                         ; branch if it does not
  mov       dword [rbx+MapLine.special], 0                      ; forget the action
.MoverTrigger_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Remembers that a sector can move.
;
; @details Its surfaces go into the list that changes.
;
; @param   rcx  sector
; @retval  None
;
Mark_Sector:
.Mark_Sector_Start:
  mov       dword [rcx+MapSector.moves], 1                      ; remember it
  ret                                                           ; return to caller

;
; @brief   Prepares all lifts and doors of a new map.
;
; @details Must run before the surfaces are made.
;
; @param   None
; @retval  None
;
global MoversLoad
MoversLoad:
.MoversLoad_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  lea       rax, [Movers]                                       ; load the first mover
  mov       ecx, MAX_MOVERS                                     ; load number of places
.MoversLoad_Clear:
  mov       qword [rax+Mover.sector], 0                         ; free the place
  add       rax, Mover_size                                     ; go to the next one
  dec       ecx                                                 ; count down
  jnz       .MoversLoad_Clear                                   ; branch until all are free
  mov       rbx, [Map_Lines]                                    ; load the first line
  mov       esi, [Map_Line_Count]                               ; load number of lines
.MoversLoad_Next:
  sub       esi, 1                                              ; count down
  js        .MoversLoad_Pop_Registers                           ; branch if all are done
  mov       ecx, [rbx+MapLine.special]                          ; load what the line does
  call      Find_Action                                         ; find it
  test      rax, rax                                            ; test result
  jz        .MoversLoad_Skip                                    ; branch if it moves nothing
  mov       rcx, rbx                                            ; load the line
  mov       rdx, rax                                            ; load the action
  lea       r8, [Mark_Sector]                                   ; load the function
  call      Each_Sector                                         ; mark all sectors
.MoversLoad_Skip:
  add       rbx, MapLine_size                                   ; go to the next line
  jmp       .MoversLoad_Next                                    ; repeat for the next line
.MoversLoad_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests if a door hits a head.
;
; @details It opens again, so nobody is stuck.
;
; @param   rcx  Mover
; @retval  eax  1 if it hits a player or an enemy, else 0
;
Hits_Head:
.Hits_Head_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  mov       rbx, [rcx+Mover.sector]                             ; keep the sector
  xor       esi, esi                                            ; start with the first player
.Hits_Head_Next:
  mov       r9, rsi                                             ; load the last player
  call      MateNext                                            ; get the next one who lives
  mov       rsi, r9                                             ; keep the player
  test      rsi, rsi                                            ; test the player
  jz        .Hits_Head_Enemies                                  ; branch if all are tested
  movss     xmm0, [rsi+Body.x]                                  ; load X
  movss     xmm1, [rsi+Body.y]                                  ; load Y
  call      MapFindSector                                       ; find the sector
  cmp       rax, rbx                                            ; compare it with the door
  jne       .Hits_Head_Next                                     ; branch if the player stands somewhere else
  movss     xmm0, [rbx+MapSector.ceiling]                       ; load the ceiling
  subss     xmm0, [rsi+Body.z]                                  ; calculate the room above the feet
  mov       eax, 1                                              ; load result, hit
  comiss    xmm0, [rsi+Body.height]                             ; compare with the height
  jb        .Hits_Head_Pop_Registers                            ; branch if there is no room
  jmp       .Hits_Head_Next                                     ; repeat for the next player
.Hits_Head_Enemies:
  mov       rcx, rbx                                            ; load the sector
  call      EnemiesHead                                         ; test the enemies
.Hits_Head_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Plays a sound at a sector.
;
; @details The first line of the sector is the place.
;
; @param   rcx  packed name of the sound
; @param   rdx  the sector
; @retval  None
;
Play_There:
.place                        equ 32                            ; place of the sound
.Play_There_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 48                                             ; reserve space for the place
  mov       rbx, rcx                                            ; keep the name
  mov       rcx, rdx                                            ; load the sector
  call      GridSector                                          ; get its lines
  test      ecx, ecx                                            ; test the number
  jz        .Play_There_Pop_Registers                           ; branch if there are none
  mov       rcx, [rax]                                          ; load the first line
  call      MapLineEnds                                         ; get its ends
  movss     [rsp+.place], xmm0                                  ; store X
  movss     [rsp+.place+4], xmm1                                ; store Y
  mov       rcx, rbx                                            ; load the name
  lea       rdx, [rsp+.place]                                   ; load the place
  call      EventSoundAt                                        ; play it for everybody
.Play_There_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Moves a height toward its goal.
;
; @details Never goes past it.
;
; @param   rcx   mover
; @param   xmm0  goal
; @retval  eax   1 if it is there, else 0
;
Move_Toward:
.Move_Toward_Start:
  mov       rdx, [rcx+Mover.height]                             ; load address of the height
  movss     xmm1, [rdx]                                         ; load the height
  movss     xmm2, [rcx+Mover.speed]                             ; load the speed
  mulss     xmm2, [Player_Time]                                 ; calculate the way of this frame
  xor       eax, eax                                            ; load result, not there yet
  comiss    xmm1, xmm0                                          ; compare height and goal
  ja        .Move_Toward_Down                                   ; branch if it is above
  addss     xmm1, xmm2                                          ; go up
  comiss    xmm1, xmm0                                          ; compare with the goal
  jb        .Move_Toward_Store                                  ; branch if it is not there
  jmp       .Move_Toward_There                                  ; branch if it is
.Move_Toward_Down:
  subss     xmm1, xmm2                                          ; go down
  comiss    xmm1, xmm0                                          ; compare with the goal
  ja        .Move_Toward_Store                                  ; branch if it is not there
.Move_Toward_There:
  movss     xmm1, xmm0                                          ; take the goal exactly
  mov       eax, 1                                              ; load result, it is there
.Move_Toward_Store:
  movss     [rdx], xmm1                                         ; store the height
  ret                                                           ; return to caller

;
; @brief   Moves one sector for one frame.
;
; @details A door that hits the player opens again.
;
; @param   rcx  mover
; @retval  eax  1 if the height changed, else 0
;
Update_Mover:
.Update_Mover_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the mover
  cmp       dword [rbx+Mover.state], STATE_WAIT                 ; compare the state
  jb        .Update_Mover_Away                                  ; branch if it leaves its home
  ja        .Update_Mover_Back                                  ; branch if it goes home
.Update_Mover_Wait:
  xor       eax, eax                                            ; load result, nothing moved
  movss     xmm0, [rbx+Mover.time]                              ; load the time
  subss     xmm0, [Player_Time]                                 ; subtract the time of the frame
  movss     [rbx+Mover.time], xmm0                              ; store it
  xorps     xmm1, xmm1                                          ; load zero
  comiss    xmm0, xmm1                                          ; compare with it
  ja        .Update_Mover_Pop_Registers                         ; branch if it still waits
  mov       dword [rbx+Mover.state], STATE_BACK                 ; go home
  mov       rcx, "DSPSTART"                                     ; load sound of a lift
  mov       rdx, "DSDORCLS"                                     ; load sound of a door
  cmp       dword [rbx+Mover.kind], KIND_LIFT                   ; compare the kind
  cmovne    rcx, rdx                                            ; choose the sound
  mov       rdx, [rbx+Mover.sector]                             ; load the sector
  call      Play_There                                          ; play it
  xor       eax, eax                                            ; load result, nothing moved
  jmp       .Update_Mover_Pop_Registers                         ; branch to the end
.Update_Mover_Away:
  movss     xmm0, [rbx+Mover.goal]                              ; load the goal
  call      Move_Toward                                         ; move, the mover is still in rcx
  test      eax, eax                                            ; test if it is there
  jz        .Update_Mover_Moved                                 ; branch if it is not
  mov       dword [rbx+Mover.state], STATE_WAIT                 ; wait there
  mov       eax, [Movers_Wait]                                  ; load the time
  mov       [rbx+Mover.time], eax                               ; store it
  cmp       dword [rbx+Mover.kind], KIND_OPEN                   ; test if it stays
  jne       .Update_Mover_Moved                                 ; branch if it comes back
  mov       qword [rbx+Mover.sector], 0                         ; it is done
  jmp       .Update_Mover_Moved                                 ; branch to the end
.Update_Mover_Back:
  movss     xmm0, [rbx+Mover.home]                              ; load the home
  call      Move_Toward                                         ; move, the mover is still in rcx
  test      eax, eax                                            ; test if it is there
  jz        .Update_Mover_Head                                  ; branch if it is not
  mov       rcx, "DSPSTOP"                                      ; load the sound of the end
  mov       rdx, [rbx+Mover.sector]                             ; load the sector
  mov       qword [rbx+Mover.sector], 0                         ; the place is free
  call      Play_There                                          ; play it
  jmp       .Update_Mover_Moved                                 ; branch to the end
.Update_Mover_Head:
  cmp       dword [rbx+Mover.kind], KIND_LIFT                   ; compare the kind
  je        .Update_Mover_Moved                                 ; branch if it is a lift
  mov       rcx, rbx                                            ; load the mover
  call      Hits_Head                                           ; test the player
  test      eax, eax                                            ; test result
  jz        .Update_Mover_Moved                                 ; branch if nobody is in the way
  mov       dword [rbx+Mover.state], STATE_AWAY                 ; open again
.Update_Mover_Moved:
  mov       eax, 1                                              ; load result, it moved
.Update_Mover_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests if a sector moves now.
;
; @details A sector that waits for its way back counts too.
;
; @param   rcx  MapSector
; @retval  eax  1 if it moves, else 0
;
global MoverBusy
MoverBusy:
.MoverBusy_Start:
  lea       rdx, [Movers]                                       ; load the first mover
  mov       r8d, MAX_MOVERS                                     ; load number of movers
  mov       eax, 1                                              ; load result, it moves
.MoverBusy_Next:
  cmp       [rdx+Mover.sector], rcx                             ; compare the sector
  je        .MoverBusy_Return                                   ; branch if it is found
  add       rdx, Mover_size                                     ; go to the next mover
  dec       r8d                                                 ; count down
  jnz       .MoverBusy_Next                                     ; repeat for the next one
  xor       eax, eax                                            ; load result, it stands still
.MoverBusy_Return:
  ret                                                           ; return to caller

;
; @brief   Moves a height softly to where it is at the host.
;
; @details It arrives a little after the next news, so the way has no stops.
;
; @param   rcx  MapSector
; @param   rdx  address of its floor or ceiling
; @param   xmm2 new height
; @retval  None
;
global MoverAim
MoverAim:
.MoverAim_Start:
  movss     xmm0, xmm2                                          ; load the new height
  subss     xmm0, [rdx]                                         ; calculate the way
  movd      eax, xmm0                                           ; load it
  and       eax, 0x7FFFFFFF                                     ; remove the sign
  movd      xmm0, eax                                           ; load the length
  comiss    xmm0, [Movers_Least]                                ; compare with nothing
  jb        .MoverAim_Return                                    ; branch if it is there
  xor       eax, eax                                            ; no free place is found
  lea       r8, [Movers]                                        ; load the first mover
  mov       r9d, MAX_MOVERS                                     ; load number of movers
.MoverAim_Next:
  cmp       [r8+Mover.height], rdx                              ; compare the height
  jne       .MoverAim_Free                                      ; branch if it is another one
  cmp       [r8+Mover.sector], rcx                              ; test if it moves already
  je        .MoverAim_Found                                     ; branch if it does
.MoverAim_Free:
  cmp       qword [r8+Mover.sector], 0                          ; test if the place is free
  cmove     rax, r8                                             ; keep it if it is
  add       r8, Mover_size                                      ; go to the next mover
  dec       r9d                                                 ; count down
  jnz       .MoverAim_Next                                      ; repeat for the next one
  test      rax, rax                                            ; test the free place
  jz        .MoverAim_Return                                    ; branch if there is none
  mov       r8, rax                                             ; use it
  mov       [r8+Mover.sector], rcx                              ; store the sector
  mov       [r8+Mover.height], rdx                              ; store the height
.MoverAim_Found:
  movss     [r8+Mover.goal], xmm2                               ; store the goal
  mulss     xmm0, [Movers_Follow]                               ; calculate the speed
  movss     [r8+Mover.speed], xmm0                              ; store it
  mov       dword [r8+Mover.state], STATE_AWAY                  ; it moves to the goal
  mov       dword [r8+Mover.kind], KIND_OPEN                    ; and stays there
.MoverAim_Return:
  ret                                                           ; return to caller

;
; @brief   Moves all lifts and doors for one frame.
;
; @details The caller has to make the surfaces new if something moved.
;
; @param   None
; @retval  eax  1 if something moved, else 0
;
global MoversUpdate
MoversUpdate:
.MoversUpdate_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  lea       rbx, [Movers]                                       ; load the first mover
  mov       esi, MAX_MOVERS                                     ; load number of places
  xor       edi, edi                                            ; nothing moved yet
.MoversUpdate_Next:
  cmp       qword [rbx+Mover.sector], 0                         ; test for a free place
  je        .MoversUpdate_Skip                                  ; branch if it is free
  mov       rcx, rbx                                            ; load the mover
  call      Update_Mover                                        ; move it
  or        edi, eax                                            ; remember if it moved
.MoversUpdate_Skip:
  add       rbx, Mover_size                                     ; go to the next one
  dec       esi                                                 ; count down
  jnz       .MoversUpdate_Next                                  ; branch until all are done
  mov       eax, edi                                            ; load the result
  mov       [Movers_Moved], eax                                 ; store it for the enemies
.MoversUpdate_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

; Writes one action: number, use or walk, once, kind, speed, sector behind the line, key
%macro action 6-7 0
  dd        %1, %2, %3, %4                                      ; number, way of use, once, kind
  dd        %5, %6                                              ; speed and which sector
  dd        %7, 0                                               ; key, nothing
%endmacro

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Movers_High:
  dd        1.0e6                                               ; higher than any ceiling
Movers_Gap:
  dd        4.0                                                 ; gap above an open door
Movers_Wait:
  dd        3.0                                                 ; seconds of waiting
Movers_Least:
  dd        0.01                                                ; shortest way that counts
Movers_Follow:
  dd        25.0                                                ; part of the way for each second
  align     8                                                   ; addresses need multiples of 8
Movers_Actions:                                                 ; actions of Ultimate Doom Builder
  action    62, MOVER_USE, 0, KIND_LIFT, 140.0, 0               ; lift by switch
  action    21, MOVER_USE, 1, KIND_LIFT, 140.0, 0               ; lift by switch, once
  action    123, MOVER_USE, 0, KIND_LIFT, 280.0, 0              ; fast lift by switch
  action    122, MOVER_USE, 1, KIND_LIFT, 280.0, 0              ; fast lift by switch, once
  action    88, MOVER_WALK, 0, KIND_LIFT, 140.0, 0              ; lift by walking
  action    10, MOVER_WALK, 1, KIND_LIFT, 140.0, 0              ; lift by walking, once
  action    120, MOVER_WALK, 0, KIND_LIFT, 280.0, 0             ; fast lift by walking
  action    121, MOVER_WALK, 1, KIND_LIFT, 280.0, 0             ; fast lift by walking, once
  action    1, MOVER_USE, 0, KIND_DOOR, 70.0, 1                 ; door
  action    31, MOVER_USE, 1, KIND_OPEN, 70.0, 1                ; door that stays open
  action    117, MOVER_USE, 0, KIND_DOOR, 280.0, 1              ; fast door
  action    118, MOVER_USE, 1, KIND_OPEN, 280.0, 1              ; fast door that stays open
  action    63, MOVER_USE, 0, KIND_DOOR, 70.0, 0                ; door by switch
  action    29, MOVER_USE, 1, KIND_DOOR, 70.0, 0                ; door by switch, once
  action    61, MOVER_USE, 0, KIND_OPEN, 70.0, 0                ; door by switch, stays open
  action    103, MOVER_USE, 1, KIND_OPEN, 70.0, 0               ; door by switch, once, stays open
  action    90, MOVER_WALK, 0, KIND_DOOR, 70.0, 0               ; door by walking
  action    4, MOVER_WALK, 1, KIND_DOOR, 70.0, 0                ; door by walking, once
  action    86, MOVER_WALK, 0, KIND_OPEN, 70.0, 0               ; door by walking, stays open
  action    2, MOVER_WALK, 1, KIND_OPEN, 70.0, 0                ; door by walking, once, stays open
  action    26, MOVER_USE, 0, KIND_DOOR, 70.0, 1, CARD_BLUE     ; door with a blue key
  action    27, MOVER_USE, 0, KIND_DOOR, 70.0, 1, CARD_YELLOW   ; door with a yellow key
  action    28, MOVER_USE, 0, KIND_DOOR, 70.0, 1, CARD_RED      ; door with a red key
  action    32, MOVER_USE, 1, KIND_OPEN, 70.0, 1, CARD_BLUE     ; door with a blue key, stays open
  action    33, MOVER_USE, 1, KIND_OPEN, 70.0, 1, CARD_RED      ; door with a red key, stays open
  action    34, MOVER_USE, 1, KIND_OPEN, 70.0, 1, CARD_YELLOW   ; door with a yellow key, stays open
  action    99, MOVER_USE, 0, KIND_OPEN, 280.0, 0, CARD_BLUE    ; switch with a blue key
  action    133, MOVER_USE, 1, KIND_OPEN, 280.0, 0, CARD_BLUE   ; switch with a blue key, once
  action    134, MOVER_USE, 0, KIND_OPEN, 280.0, 0, CARD_RED    ; switch with a red key
  action    135, MOVER_USE, 1, KIND_OPEN, 280.0, 0, CARD_RED    ; switch with a red key, once
  action    136, MOVER_USE, 0, KIND_OPEN, 280.0, 0, CARD_YELLOW ; switch with a yellow key
  action    137, MOVER_USE, 1, KIND_OPEN, 280.0, 0, CARD_YELLOW ; switch with a yellow key, once
  times     4 dq 0                                              ; end of the table

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global Movers_Moved                                             ; accessible to other modules
  alignb    8                                                   ; addresses need multiples of 8
Movers:
  resb      Mover_size*MAX_MOVERS                               ; all sectors that move
Movers_Moved:
  resd      1                                                   ; 1 if something moved in this frame
Movers_Started:
  resd      1                                                   ; number of sectors that a line started
