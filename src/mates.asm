;
; FILE: mates.asm
;
; DESCRIPTION:
; FighterVex Mates. The other players on the map: where they are, what they do and how
; they look. Enemies hunt them like the player at this computer.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern CopyMove
extern Enemies_Killed
extern EnemyDraw
extern EventReal
extern Health
extern Health_Dead
extern Mate_Die
extern Mate_Idle
extern Mate_Kind
extern Mate_Shoot
extern Mate_Walk
extern Net_Player
extern Net_Role
extern Net_Round
extern Player_Body
extern Player_Speed
extern Player_Turn
extern Weapon_Frame

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Gets another player.
;
; @details Every player has a place, the own one is never used.
;
; @param   ecx  number of the player
; @retval  rax  address, an Enemy
; @retval  rdx  address of the State
;
Get_Mate:
.Get_Mate_Start:
  mov       ecx, ecx                                            ; clear the upper half
  imul      rax, rcx, Enemy_size                                ; calculate the place
  lea       rdx, [Mates]                                        ; load the first one
  add       rax, rdx                                            ; calculate the address
  imul      rcx, rcx, State_size                                ; calculate place of the state
  lea       rdx, [Mates_States]                                 ; load the first one
  add       rdx, rcx                                            ; calculate the address
  ret                                                           ; return to caller

;
; @brief   Takes a player off the map.
;
; @details Enemies look for somebody else.
;
; @param   ecx  number of the player
; @retval  None
;
global MateHide
MateHide:
.MateHide_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  call      Get_Mate                                            ; get the player
  mov       qword [rax+Enemy.kind], 0                           ; nobody is there
  mov       dword [rax+Enemy.health], 0                         ; enemies do not see anybody
  mov       dword [rdx+State.health], -1                        ; the others hear the same
.MateHide_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Takes all players off the map.
;
; @details They come back with the first packet from the same map.
;
; @param   None
; @retval  None
;
global MatesHide
MatesHide:
.MatesHide_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       ebx, PLAYERS-1                                      ; start with the last player
.MatesHide_Next:
  mov       ecx, ebx                                            ; load the number
  call      MateHide                                            ; hide the player
  sub       ebx, 1                                              ; count down
  jns       .MatesHide_Next                                     ; branch until all are done
.MatesHide_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests if another player is on the map.
;
; @details Dead ones count too.
;
; @param   ecx  number of the player
; @retval  eax  1 if somebody is there, else 0
;
global MateThere
MateThere:
.MateThere_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  call      Get_Mate                                            ; get the player
  cmp       qword [rax+Enemy.kind], 0                           ; test if somebody is there
  setne     al                                                  ; set 1 if so
  movzx     eax, al                                             ; extend the sign
.MateThere_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Goes through all players who live.
;
; @details First the one at this computer, then the others. It changes only rax and r9.
;
; @param   r9   the last one, or 0 to start
; @retval  r9   address of the next body, or 0
;
global MateNext
MateNext:
.MateNext_Start:
  lea       rax, [Player_Body]                                  ; load this player
  test      r9, r9                                              ; test for the start
  jnz       .MateNext_Others                                    ; branch if it goes on
  mov       r9, rax                                             ; load result, this player
  cmp       dword [Health_Dead], 0                              ; test the player
  je        .MateNext_Return                                    ; branch if the player lives
.MateNext_Others:
  cmp       r9, rax                                             ; test for this player
  jne       .MateNext_Next                                      ; branch if it was another one
  lea       r9, [Mates-Enemy_size]                              ; load the place in front of the others
.MateNext_Next:
  add       r9, Enemy_size                                      ; go to the next one
  lea       rax, [Mates_End]                                    ; load the end
  cmp       r9, rax                                             ; compare with it
  jae       .MateNext_None                                      ; branch if there is no more
  cmp       dword [r9+Enemy.health], 0                          ; test if the player lives
  jle       .MateNext_Next                                      ; branch if not
  ret                                                           ; return to caller
.MateNext_None:
  xor       r9d, r9d                                            ; load result, no more
.MateNext_Return:
  ret                                                           ; return to caller

;
; @brief   Finds the nearest player who lives.
;
; @details For an enemy who lost its target.
;
; @param   rcx  Body
; @retval  r9   address of the body, or 0
;
global MateNear
MateNear:
.MateNear_Start:
  sub       rsp, 40                                             ; reserve shadow space
  xor       r8d, r8d                                            ; nobody is found
  xor       r9d, r9d                                            ; start with the first player
  movss     xmm3, [Mates_Far]                                   ; load a very long way
.MateNear_Next:
  call      MateNext                                            ; get a player
  test      r9, r9                                              ; test it
  jz        .MateNear_Return                                    ; branch if all are done
  movss     xmm0, [r9+Body.x]                                   ; load X
  subss     xmm0, [rcx+Body.x]                                  ; calculate the way along X
  mulss     xmm0, xmm0                                          ; calculate the square
  movss     xmm1, [r9+Body.y]                                   ; load Y
  subss     xmm1, [rcx+Body.y]                                  ; calculate the way along Y
  mulss     xmm1, xmm1                                          ; calculate the square
  addss     xmm0, xmm1                                          ; calculate square of the distance
  comiss    xmm0, xmm3                                          ; compare with the nearest one
  jae       .MateNear_Next                                      ; branch if it is not nearer
  movss     xmm3, xmm0                                          ; keep the distance
  mov       r8, r9                                              ; keep the player
  jmp       .MateNear_Next                                      ; repeat for the next one
.MateNear_Return:
  mov       r9, r8                                              ; load the result
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Writes what the others see of this player.
;
; @details A player who is slow stands still in their eyes.
;
; @param   rdx  State
; @retval  None
;
Write_Self:
.Write_Self_Start:
  mov       rax, [Player_Body+Body.x]                           ; load X and Y
  mov       [rdx+State.x], rax                                  ; store them
  mov       eax, [Player_Body+Body.z]                           ; load the height
  mov       [rdx+State.z], eax                                  ; store it
  mov       eax, [Player_Turn]                                  ; load the angle
  mov       [rdx+State.turn], eax                               ; store it
  mov       eax, [Health]                                       ; load the health
  mov       [rdx+State.health], eax                             ; store it
  mov       eax, STATE_DEAD                                     ; load a dead body
  cmp       dword [Health_Dead], 0                              ; test the player
  jne       .Write_Self_Store                                   ; branch if the player is dead
  mov       eax, STATE_ATTACK                                   ; load a shot
  cmp       qword [Weapon_Frame], 0                             ; test the weapon
  jne       .Write_Self_Store                                   ; branch if it is in use
  movsd     xmm0, [Player_Speed]                                ; load the speed
  mulps     xmm0, xmm0                                          ; calculate the squares
  movaps    xmm1, xmm0                                          ; copy them
  shufps    xmm1, xmm1, 1                                       ; get the second one
  addss     xmm0, xmm1                                          ; calculate square of the speed
  xor       eax, eax                                            ; load a waiting body
  comiss    xmm0, [Mates_Slow]                                  ; compare with a slow walk
  seta      al                                                  ; set STATE_CHASE for a walk
.Write_Self_Store:
  mov       [rdx+State.pose], eax                               ; store what the body does
  ret                                                           ; return to caller

;
; @brief   Writes the players into a packet.
;
; @details A client tells only about itself, the host about everybody.
;
; @param   rcx  place in the packet
; @retval  eax  size of the packet with its start
;
global MatesWrite
MatesWrite:
.MatesWrite_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       rdi, rcx                                            ; keep the place
  mov       ecx, [Net_Player]                                   ; load the own number
  call      Get_Mate                                            ; get the own state
  mov       rsi, rdx                                            ; keep it
  call      Write_Self                                          ; write it
  mov       ecx, State_size/4                                   ; load size of one player
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  jne       .MatesWrite_Copy                                    ; branch if it is a client
  lea       rsi, [Mates_States]                                 ; load all players
  mov       ecx, PLAYERS*State_size/4                           ; load their size
.MatesWrite_Copy:
  lea       ebx, [rcx*4+Packet_size]                            ; calculate the size
  rep       movsd                                               ; copy them
  mov       eax, ebx                                            ; load the result
.MatesWrite_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Puts a player on the map.
;
; @details The body stands at its place at once.
;
; @param   rcx  Enemy
; @param   rdx  State
; @retval  None
;
Start_Mate:
.Start_Mate_Start:
  lea       rax, [Mate_Kind]                                    ; load the kind
  mov       [rcx+Enemy.kind], rax                               ; store it
  mov       rax, [rdx+State.x]                                  ; load X and Y
  mov       [rcx+Body.x], rax                                   ; store them
  mov       eax, [rdx+State.z]                                  ; load the height
  mov       [rcx+Body.z], eax                                   ; store it
  mov       [rcx+Body.ground], eax                              ; the ground is there too
  mov       dword [rcx+Body.kind], BODY_PLAYER                  ; it is a player
  mov       eax, [Player_Body+Body.radius]                      ; load the radius
  mov       [rcx+Body.radius], eax                              ; store it
  mov       eax, [Player_Body+Body.height]                      ; load the height
  mov       [rcx+Body.height], eax                              ; store it
  mov       dword [rcx+Enemy.state], STATE_GONE                 ; the first picture is a new one
  lea       rax, [Mate_Idle]                                    ; load the pictures of a player who waits
  mov       [rcx+Enemy.frame], rax                              ; store the first one
  mov       dword [rcx+Enemy.time], 0                           ; the next frame changes it
  ret                                                           ; return to caller

;
; @brief   Starts the pictures of what a player does.
;
; @details Nothing changes while the player does the same.
;
; @param   rcx  Enemy
; @param   edx  STATE_ number
; @retval  None
;
Set_Pose:
.Set_Pose_Start:
  cmp       [rcx+Enemy.state], edx                              ; compare with the old one
  je        .Set_Pose_Return                                    ; branch if it is the same
  lea       rax, [Mates_Lists]                                  ; load the lists
  mov       rax, [rax+rdx*8]                                    ; load the right one
  test      rax, rax                                            ; test it
  jz        .Set_Pose_Return                                    ; branch if there is none
  sub       rax, EnemyFrame_size                                ; the next picture is the first one
  mov       [rcx+Enemy.frame], rax                              ; store it
  mov       [rcx+Enemy.state], edx                              ; store what the player does
  mov       dword [rcx+Enemy.time], 0                           ; the next frame shows it
.Set_Pose_Return:
  ret                                                           ; return to caller

;
; @brief   Reads the state of another player.
;
; @details A state with broken numbers is ignored.
;
; @param   ecx  number of the player
; @param   rdx  State
; @retval  None
;
Read_State:
.Read_State_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       ebx, ecx                                            ; keep the number
  mov       rsi, rdx                                            ; keep the state
  cmp       dword [rsi+State.health], 0                         ; test if somebody is there
  jl        .Read_State_Hide                                    ; branch if nobody is there
  cmp       dword [rsi+State.pose], STATE_DEAD                  ; compare with the last one
  ja        .Read_State_Pop_Registers                           ; branch if it is false
  mov       rcx, rsi                                            ; load the state
  mov       edx, 4                                              ; load how many numbers
  call      EventReal                                           ; test them
  test      eax, eax                                            ; test the result
  jz        .Read_State_Pop_Registers                           ; branch if they are broken
  mov       ecx, ebx                                            ; load the number
  call      Get_Mate                                            ; get the player
  mov       rdi, rax                                            ; keep it
  movups    xmm0, [rsi]                                         ; load the first half
  movups    [rdx], xmm0                                         ; store it
  mov       rax, [rsi+State.health]                             ; load the second half
  mov       [rdx+State.health], rax                             ; store it
  cmp       qword [rdi+Enemy.kind], 0                           ; test if the player was there
  jne       .Read_State_Goal                                    ; branch if so
  mov       rcx, rdi                                            ; load the player
  mov       rdx, rsi                                            ; load the state
  call      Start_Mate                                          ; put the player there
.Read_State_Goal:
  mov       rax, [rsi+State.x]                                  ; load X and Y
  mov       [rdi+Enemy.push], rax                               ; store the goal
  mov       eax, [rsi+State.z]                                  ; load the height
  mov       [rdi+Enemy.fall], eax                               ; store the goal
  mov       eax, [rsi+State.turn]                               ; load the angle
  mov       [rdi+Enemy.turn], eax                               ; store it
  mov       edx, [rsi+State.pose]                               ; load what the player does
  mov       eax, [rsi+State.health]                             ; load the health
  xor       ecx, ecx                                            ; load 0
  cmp       edx, STATE_DEAD                                     ; test if the player is dead
  cmove     eax, ecx                                            ; no health is left
  mov       [rdi+Enemy.health], eax                             ; store it
  mov       rcx, rdi                                            ; load the player
  call      Set_Pose                                            ; show it
  jmp       .Read_State_Pop_Registers                           ; branch to the end
.Read_State_Hide:
  mov       ecx, ebx                                            ; load the number
  call      MateHide                                            ; nobody is there
.Read_State_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads the players in a packet.
;
; @details Players on another map are not shown.
;
; @param   ecx  number of the player who sent it
; @param   edx  number of the map
; @param   r8   first State
; @retval  None
;
global MatesRead
MatesRead:
.MatesRead_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  mov       ebx, ecx                                            ; keep the player
  mov       rsi, r8                                             ; keep the states
  cmp       edx, [Net_Round]                                    ; compare the maps
  jne       .MatesRead_Other                                    ; branch if it is another one
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  je        .MatesRead_One                                      ; branch if there is only one state
  mov       eax, [rsi-Packet_size+Packet.value]                 ; load number of killed enemies
  mov       [Enemies_Killed], eax                               ; store it
  xor       ebx, ebx                                            ; start with the first player
.MatesRead_Next:
  cmp       ebx, [Net_Player]                                   ; compare with the own number
  je        .MatesRead_Skip                                     ; branch if it is this player
  mov       ecx, ebx                                            ; load the number
  mov       rdx, rsi                                            ; load the state
  call      Read_State                                          ; read it
.MatesRead_Skip:
  add       rsi, State_size                                     ; go to the next state
  inc       ebx                                                 ; go to the next player
  cmp       ebx, PLAYERS                                        ; compare with the end
  jb        .MatesRead_Next                                     ; branch if there are more
  jmp       .MatesRead_Pop_Registers                            ; branch to the end
.MatesRead_Other:
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  jne       .MatesRead_Pop_Registers                            ; branch if it is a client
  mov       ecx, ebx                                            ; load the number
  call      MateHide                                            ; the player is not here yet
  jmp       .MatesRead_Pop_Registers                            ; branch to the end
.MatesRead_One:
  mov       ecx, ebx                                            ; load the number
  mov       rdx, rsi                                            ; load the state
  call      Read_State                                          ; read it
.MatesRead_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Moves and draws the other players.
;
; @details They use the pictures of the player in Freedoom.
;
; @param   None
; @retval  None
;
global MatesUpdate
MatesUpdate:
.MatesUpdate_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  lea       rbx, [Mates]                                        ; load the first player
  mov       esi, PLAYERS                                        ; load number of players
.MatesUpdate_Next:
  cmp       qword [rbx+Enemy.kind], 0                           ; test if somebody is there
  je        .MatesUpdate_Skip                                   ; branch if nobody is there
  mov       rcx, rbx                                            ; load the player
  call      CopyMove                                            ; move the player
  mov       rcx, rbx                                            ; load the player
  call      EnemyDraw                                           ; draw the player
.MatesUpdate_Skip:
  add       rbx, Enemy_size                                     ; go to the next player
  dec       esi                                                 ; count down
  jnz       .MatesUpdate_Next                                   ; repeat for the next one
.MatesUpdate_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

  align     8                                                   ; addresses need multiples of 8
Mates_Lists:
  dq        Mate_Idle, Mate_Walk, Mate_Shoot, 0, 0, Mate_Die    ; pictures for each STATE_ number
Mates_Far:
  dd        1.0e12                                              ; square of a very long way
Mates_Slow:
  dd        900.0                                               ; square of the slowest walk

;
; Variables.
; The .bss section is used for data that starts as zero.
;
section .bss                                                    ; section of variables

global Mates                                                    ; accessible to other modules

  alignb    8                                                   ; numbers need multiples of 8
Mates:
  resb      PLAYERS*Enemy_size                                  ; other players, each like an enemy
Mates_End:
  resb      8                                                   ; end of the list
Mates_States:
  resb      PLAYERS*State_size                                  ; last news of each player
