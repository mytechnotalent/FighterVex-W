;
; FILE: copies.asm
;
; DESCRIPTION:
; FighterVex Copies. The enemies, lifts and doors of the host appear at all clients.
; The host sends what it sees, the clients move their copies softly.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern Enemies
extern Enemies_Count
extern Enemy_Frame_Count
extern Enemy_Frames
extern EnemyLight
extern EventReal
extern Map_Sector_Count
extern Map_Sectors
extern MoverAim
extern MoverBusy
extern Net_Out
extern Net_Role
extern Net_Tick
extern NetPacket
extern Player_Time

SLOW_PAUSE                    equ 32                            ; packets between news of a quiet enemy, a power of 2
FAST_PAUSE                    equ 8                             ; packets between news of a quiet door, a power of 2

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Tests if a client needs news of an enemy now.
;
; @details Enemies that do something are sent every time, the others once per second.
;          The pictures of a body that lies still last for ever.
;
; @param   rcx  Enemy
; @param   edx  its number
; @retval  eax  not 0 if it has to be sent
;
Wants_Copy:
.Wants_Copy_Start:
  mov       eax, [Net_Tick]                                     ; load the count of packets
  add       eax, edx                                            ; every enemy has its own turn
  and       eax, SLOW_PAUSE-1                                   ; calculate the rest
  cmp       eax, 1                                              ; compare with the turn
  setb      al                                                  ; set 1 if it is the turn of this one
  movzx     eax, al                                             ; extend the sign
  cmp       dword [rcx+Enemy.state], STATE_IDLE                 ; test if it waits
  je        .Wants_Copy_Return                                  ; branch if it does
  movss     xmm0, [Copies_Still]                                ; load a long time
  comiss    xmm0, [rcx+Enemy.time]                              ; compare the picture
  jb        .Wants_Copy_Return                                  ; branch if it lies still
  mov       eax, 1                                              ; load result, send it
.Wants_Copy_Return:
  ret                                                           ; return to caller

;
; @brief   Writes what a client needs to know about an enemy.
;
; @details Whole units are fine enough, because the client moves it softly.
;
; @param   rcx  Enemy
; @param   edx  its number
; @param   r8   EnemyCopy
; @retval  None
;
Write_Enemy:
.Write_Enemy_Start:
  mov       [r8+EnemyCopy.number], dx                           ; store the number
  cvtss2si  eax, [rcx+Body.x]                                   ; load X
  mov       [r8+EnemyCopy.x], ax                                ; store it
  cvtss2si  eax, [rcx+Body.y]                                   ; load Y
  mov       [r8+EnemyCopy.y], ax                                ; store it
  cvtss2si  eax, [rcx+Body.z]                                   ; load the height
  mov       [r8+EnemyCopy.z], ax                                ; store it
  movss     xmm0, [rcx+Enemy.turn]                              ; load the angle
  mulss     xmm0, [Copies_To_Byte]                              ; change it to 256 parts
  cvtss2si  eax, xmm0                                           ; make it whole
  mov       [r8+EnemyCopy.turn], al                             ; store it
  mov       byte [r8+EnemyCopy.state], STATE_GONE               ; it left nothing behind
  cmp       qword [rcx+Enemy.kind], 0                           ; test the kind
  je        .Write_Enemy_Return                                 ; branch if that is right
  mov       eax, [rcx+Enemy.state]                              ; load what it does
  mov       [r8+EnemyCopy.state], al                            ; store it
  mov       rax, [rcx+Enemy.frame]                              ; load the picture
  lea       rdx, [Enemy_Frames]                                 ; load the first picture
  sub       rax, rdx                                            ; calculate the place
  shr       rax, 4                                              ; divide by the size
  mov       [r8+EnemyCopy.frame], ax                            ; store its number
.Write_Enemy_Return:
  ret                                                           ; return to caller

;
; @brief   Sends the enemies to a client.
;
; @details One packet holds COPY_MOST of them. The next one goes on where this one
;          stops, so no enemy is forgotten on a very large map.
;
; @param   ecx  number of the player
; @retval  None
;
Send_Enemies:
.Send_Enemies_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  push      r13                                                 ; push r13 to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       r12d, ecx                                           ; keep the player
  lea       rax, [Copies_Next]                                  ; load the places to go on
  mov       esi, [rax+rcx*4]                                    ; load the next enemy
  mov       edi, [Enemies_Count]                                ; load number of enemies
  xor       r13d, r13d                                          ; no copy yet
.Send_Enemies_Next:
  sub       edi, 1                                              ; count down
  js        .Send_Enemies_Send                                  ; branch if all are tested
  cmp       r13d, COPY_MOST                                     ; compare with a full packet
  jae       .Send_Enemies_Send                                  ; branch if it is full
  xor       eax, eax                                            ; load the first enemy
  cmp       esi, [Enemies_Count]                                ; compare with the end
  cmovae    esi, eax                                            ; start again behind the last one
  mov       edx, esi                                            ; load the number
  inc       esi                                                 ; go to the next one
  imul      rbx, rdx, Enemy_size                                ; calculate the place
  add       rbx, [Enemies]                                      ; calculate the address
  mov       rcx, rbx                                            ; load the enemy
  call      Wants_Copy                                          ; test if it is needed
  test      eax, eax                                            ; test the result
  jz        .Send_Enemies_Next                                  ; branch if not
  mov       rcx, rbx                                            ; load the enemy
  lea       edx, [rsi-1]                                        ; load the number
  imul      eax, r13d, COPY_BYTES                               ; calculate place of the copy
  lea       r8, [Net_Out+Packet_size]                           ; load place of the first copy
  add       r8, rax                                             ; calculate the address
  call      Write_Enemy                                         ; write it
  inc       r13d                                                ; count it
  jmp       .Send_Enemies_Next                                  ; repeat for the next one
.Send_Enemies_Send:
  lea       rax, [Copies_Next]                                  ; load the places to go on
  mov       [rax+r12*4], esi                                    ; store the next enemy
  mov       ecx, r12d                                           ; load the player
  mov       edx, PACKET_ENEMIES                                 ; load the kind
  mov       r8d, r13d                                           ; load number of copies
  call      Send_Copies                                         ; send them
.Send_Enemies_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       r13                                                 ; pop r13 from the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Sends a packet with copies.
;
; @details An empty one stays here.
;
; @param   ecx  number of the player
; @param   edx  kind of the packet
; @param   r8d  number of copies
; @retval  None
;
Send_Copies:
.Send_Copies_Start:
  test      r8d, r8d                                            ; test the number
  jz        .Send_Copies_Return                                 ; branch if there is none
  mov       [Net_Out+Packet.count], r8b                         ; store it
  imul      r8d, r8d, COPY_BYTES                                ; calculate their size
  add       r8d, Packet_size                                    ; add the start
  jmp       NetPacket                                           ; send it
.Send_Copies_Return:
  ret                                                           ; return to caller

;
; @brief   Sends the heights of lifts and doors to a client.
;
; @details Those that move now are sent every time, the others a few times per second.
;          A client who comes later gets them the same way.
;
; @param   ecx  number of the player
; @retval  None
;
Send_Sectors:
.Send_Sectors_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  mov       r12d, ecx                                           ; keep the player
  mov       rbx, [Map_Sectors]                                  ; load the first sector
  xor       esi, esi                                            ; start with its number
  xor       edi, edi                                            ; no copy yet
.Send_Sectors_Next:
  cmp       esi, [Map_Sector_Count]                             ; compare with the end
  jae       .Send_Sectors_Send                                  ; branch if all are tested
  cmp       edi, COPY_MOST                                      ; compare with a full packet
  jae       .Send_Sectors_Send                                  ; branch if it is full
  cmp       dword [rbx+MapSector.moves], 0                      ; test if it can move
  je        .Send_Sectors_Skip                                  ; branch if not
  mov       eax, [Net_Tick]                                     ; load the count of packets
  add       eax, esi                                            ; every sector has its own turn
  test      eax, FAST_PAUSE-1                                   ; test the turn
  jz        .Send_Sectors_Write                                 ; branch if it is the turn of this one
  mov       rcx, rbx                                            ; load the sector
  call      MoverBusy                                           ; test if it moves now
  test      eax, eax                                            ; test the result
  jz        .Send_Sectors_Skip                                  ; branch if not
.Send_Sectors_Write:
  imul      eax, edi, COPY_BYTES                                ; calculate place of the copy
  lea       r8, [Net_Out+Packet_size]                           ; load place of the first copy
  add       r8, rax                                             ; calculate the address
  mov       [r8+SectorCopy.number], esi                         ; store the number
  mov       rax, [rbx+MapSector.floor]                          ; load floor and ceiling
  mov       [r8+SectorCopy.floor], rax                          ; store them
  inc       edi                                                 ; count it
.Send_Sectors_Skip:
  add       rbx, MapSector_size                                 ; go to the next sector
  inc       esi                                                 ; go to the next number
  jmp       .Send_Sectors_Next                                  ; repeat for the next one
.Send_Sectors_Send:
  mov       ecx, r12d                                           ; load the player
  mov       edx, PACKET_SECTORS                                 ; load the kind
  mov       r8d, edi                                            ; load number of copies
  call      Send_Copies                                         ; send them
.Send_Sectors_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Shows a client what enemies, lifts and doors do.
;
; @details Lost packets do not matter, the next ones replace them.
;
; @param   ecx  number of the player
; @retval  None
;
global CopiesSend
CopiesSend:
.CopiesSend_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       ebx, ecx                                            ; keep the player
  call      Send_Enemies                                        ; send the enemies
  mov       ecx, ebx                                            ; load the player
  call      Send_Sectors                                        ; send lifts and doors
.CopiesSend_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Calculates how long a picture is shown.
;
; @details The last picture of a body lasts for ever.
;
; @param   rax  EnemyFrame
; @retval  xmm0 seconds
;
Picture_Time:
.Picture_Time_Start:
  xorps     xmm1, xmm1                                          ; load zero
  movss     xmm0, [rax+EnemyFrame.time]                         ; load the steps
  mulss     xmm0, [Copies_Step]                                 ; change them to seconds
  comiss    xmm0, xmm1                                          ; test for ever
  jae       .Picture_Time_Return                                ; branch if it ends
  movss     xmm0, [Copies_Forever]                              ; load a very long time
.Picture_Time_Return:
  ret                                                           ; return to caller

;
; @brief   Shows the picture that the host shows.
;
; @details The client goes on with the pictures by itself, so one that was just shown
;          is only late. Enemies that wait keep their own rhythm.
;
; @param   rcx  Enemy
; @param   edx  number of the picture
; @param   r8d  STATE_ number
; @retval  None
;
Read_Picture:
.Read_Picture_Start:
  mov       r9d, [rcx+Enemy.state]                              ; load what it did
  mov       [rcx+Enemy.state], r8d                              ; store what it does
  cmp       edx, [Enemy_Frame_Count]                            ; compare with number of pictures
  jae       .Read_Picture_Return                                ; branch if it is false
  shl       edx, 4                                              ; multiply by the size
  lea       rax, [Enemy_Frames]                                 ; load the first picture
  add       rax, rdx                                            ; calculate the address
  cmp       qword [rax+EnemyFrame.name], 0                      ; test the name
  jne       .Read_Picture_Compare                               ; branch if it is a picture
  add       rax, EnemyFrame_size                                ; a list starts now, take its first picture
  shr       edx, 4                                              ; get the number again
  inc       edx                                                 ; count it
  cmp       edx, [Enemy_Frame_Count]                            ; compare with number of pictures
  jae       .Read_Picture_Return                                ; branch if it is false
  cmp       qword [rax+EnemyFrame.name], 0                      ; test the name
  je        .Read_Picture_Return                                ; branch if there is none
.Read_Picture_Compare:
  or        r9d, r8d                                            ; 0 if it waited and still waits
  jz        .Read_Picture_Return                                ; branch if so
  mov       rdx, [rcx+Enemy.frame]                              ; load the old picture
  cmp       rax, rdx                                            ; compare them
  je        .Read_Picture_Return                                ; branch if it is the same one
  sub       rdx, EnemyFrame_size                                ; go to the one before
  cmp       rax, rdx                                            ; compare them
  je        .Read_Picture_Return                                ; branch if it is only late
  mov       [rcx+Enemy.frame], rax                              ; store the new one
  sub       rsp, 40                                             ; reserve shadow space
  call      Picture_Time                                        ; get its time
  movss     [rcx+Enemy.time], xmm0                              ; store it
  add       rsp, 40                                             ; release the stack
.Read_Picture_Return:
  ret                                                           ; return to caller

;
; @brief   Reads the copy of one enemy.
;
; @details The body goes softly to the new place, see CopyMove.
;
; @param   rcx  EnemyCopy
; @retval  None
;
Read_Enemy:
.Read_Enemy_Start:
  movzx     eax, word [rcx+EnemyCopy.number]                    ; load the number
  cmp       eax, [Enemies_Count]                                ; compare with number of enemies
  jae       .Read_Enemy_Return                                  ; branch if it is false
  imul      rax, rax, Enemy_size                                ; calculate the place
  add       rax, [Enemies]                                      ; calculate the address
  movzx     r8d, byte [rcx+EnemyCopy.state]                     ; load what it does
  cmp       r8d, STATE_GONE                                     ; test if it left nothing behind
  je        .Read_Enemy_Gone                                    ; branch if so
  cmp       r8d, STATE_DEAD                                     ; compare with the last state
  ja        .Read_Enemy_Return                                  ; branch if it is false
  setne     dl                                                  ; set 1 if it lives
  movzx     edx, dl                                             ; extend the sign
  mov       [rax+Enemy.health], edx                             ; store it
  movsx     edx, word [rcx+EnemyCopy.x]                         ; load X
  cvtsi2ss  xmm0, edx                                           ; make it a float
  movss     [rax+Enemy.push], xmm0                              ; store the goal
  movsx     edx, word [rcx+EnemyCopy.y]                         ; load Y
  cvtsi2ss  xmm0, edx                                           ; make it a float
  movss     [rax+Enemy.push+4], xmm0                            ; store the goal
  movsx     edx, word [rcx+EnemyCopy.z]                         ; load the height
  cvtsi2ss  xmm0, edx                                           ; make it a float
  movss     [rax+Enemy.fall], xmm0                              ; store the goal
  movzx     edx, byte [rcx+EnemyCopy.turn]                      ; load the angle
  cvtsi2ss  xmm0, edx                                           ; make it a float
  mulss     xmm0, [Copies_From_Byte]                            ; change it to radians
  movss     [rax+Enemy.turn], xmm0                              ; store it
  movzx     edx, word [rcx+EnemyCopy.frame]                     ; load the picture
  mov       rcx, rax                                            ; load the enemy
  jmp       Read_Picture                                        ; show it
.Read_Enemy_Gone:
  mov       qword [rax+Enemy.kind], 0                           ; remove it
  mov       dword [rax+Enemy.health], 0                         ; it is dead
.Read_Enemy_Return:
  ret                                                           ; return to caller

;
; @brief   Reads the copy of one lift or door.
;
; @details Only sectors that can move are changed.
;
; @param   rcx  SectorCopy
; @retval  None
;
Read_Sector:
.Read_Sector_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  mov       rsi, rcx                                            ; keep the copy
  mov       eax, [rsi+SectorCopy.number]                        ; load the number
  cmp       eax, [Map_Sector_Count]                             ; compare with number of sectors
  jae       .Read_Sector_Pop_Registers                          ; branch if it is false
  shl       rax, 5                                              ; multiply by the size
  add       rax, [Map_Sectors]                                  ; calculate the address
  mov       rbx, rax                                            ; keep the sector
  cmp       dword [rbx+MapSector.moves], 0                      ; test if it can move
  je        .Read_Sector_Pop_Registers                          ; branch if not
  lea       rcx, [rsi+SectorCopy.floor]                         ; load the heights
  mov       edx, 2                                              ; load how many
  call      EventReal                                           ; test them
  test      eax, eax                                            ; test the result
  jz        .Read_Sector_Pop_Registers                          ; branch if they are broken
  mov       rcx, rbx                                            ; load the sector
  lea       rdx, [rbx+MapSector.floor]                          ; load place of the floor
  movss     xmm2, [rsi+SectorCopy.floor]                        ; load the new height
  call      MoverAim                                            ; move it there
  mov       rcx, rbx                                            ; load the sector
  lea       rdx, [rbx+MapSector.ceiling]                        ; load place of the ceiling
  movss     xmm2, [rsi+SectorCopy.ceiling]                      ; load the new height
  call      MoverAim                                            ; move it there
.Read_Sector_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads the copies in a packet.
;
; @details The size must fit exactly.
;
; @param   ecx  kind of the packet
; @param   edx  size of the packet
; @param   r8   first copy
; @param   r9d  number of copies
; @retval  None
;
global CopiesRead
CopiesRead:
.CopiesRead_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       rbx, r8                                             ; keep the copies
  mov       esi, r9d                                            ; keep the number
  imul      r9d, r9d, COPY_BYTES                                ; calculate their size
  add       r9d, Packet_size                                    ; add the start
  cmp       r9d, edx                                            ; compare with the packet
  jne       .CopiesRead_Pop_Registers                           ; branch if it is broken
  lea       rdi, [Read_Enemy]                                   ; load the reader of enemies
  cmp       ecx, PACKET_ENEMIES                                 ; test the kind
  je        .CopiesRead_Next                                    ; branch if there are enemies
  lea       rdi, [Read_Sector]                                  ; load the reader of sectors
  cmp       ecx, PACKET_SECTORS                                 ; test the kind
  jne       .CopiesRead_Pop_Registers                           ; branch if it is false
.CopiesRead_Next:
  sub       esi, 1                                              ; count down
  js        .CopiesRead_Pop_Registers                           ; branch if all are done
  mov       rcx, rbx                                            ; load the copy
  add       rbx, COPY_BYTES                                     ; go to the next one
  call      rdi                                                 ; read it
  jmp       .CopiesRead_Next                                    ; repeat for the next one
.CopiesRead_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Moves a copy softly to its goal.
;
; @details Far ways are done at once, such as from the grave to the start.
;
; @param   rcx  Enemy
; @retval  None
;
Glide:
.Glide_Start:
  movsd     xmm0, [rcx+Enemy.push]                              ; load the goal
  movsd     xmm1, [rcx+Body.x]                                  ; load the place
  subps     xmm0, xmm1                                          ; calculate the way
  movss     xmm2, [rcx+Enemy.fall]                              ; load the goal upward
  subss     xmm2, [rcx+Body.z]                                  ; calculate the way upward
  movaps    xmm3, xmm0                                          ; copy the way
  mulps     xmm3, xmm3                                          ; calculate the squares
  movaps    xmm4, xmm3                                          ; copy them
  shufps    xmm4, xmm4, 1                                       ; get the second one
  addss     xmm3, xmm4                                          ; calculate square of the distance
  movss     xmm4, [Copies_One]                                  ; load the whole way
  comiss    xmm3, [Copies_Far]                                  ; compare with a long way
  ja        .Glide_Move                                         ; branch if it is far
  movss     xmm5, [Player_Time]                                 ; load the time
  mulss     xmm5, [Copies_Soft]                                 ; calculate the part
  minss     xmm4, xmm5                                          ; never more than the whole way
.Glide_Move:
  mulss     xmm2, xmm4                                          ; calculate the step upward
  addss     xmm2, [rcx+Body.z]                                  ; add the height
  movss     [rcx+Body.z], xmm2                                  ; store it
  shufps    xmm4, xmm4, 0                                       ; copy the part
  mulps     xmm0, xmm4                                          ; calculate the step
  addps     xmm0, xmm1                                          ; add the place
  movsd     [rcx+Body.x], xmm0                                  ; store it
  ret                                                           ; return to caller

;
; @brief   Chooses what comes after the last picture of a copy.
;
; @details Until the host says something else, it walks.
;
; @param   rcx  Enemy
; @retval  rax  picture, or 0 if nothing is left
;
End_Copy:
.End_Copy_Start:
  mov       rdx, [rcx+Enemy.kind]                               ; load the kind
  mov       rax, [rdx+EnemyKind.idle]                           ; load the pictures while it waits
  mov       r8d, [rcx+Enemy.state]                              ; load what it does
  test      r8d, r8d                                            ; test if it waits
  jz        .End_Copy_Return                                    ; branch if it does
  cmp       r8d, STATE_DEAD                                     ; test if it is dead
  je        .End_Copy_Dead                                      ; branch if it is
  mov       dword [rcx+Enemy.state], STATE_CHASE                ; it walks
  mov       r8, [rdx+EnemyKind.walk]                            ; load the pictures while it walks
  test      r8, r8                                              ; test them
  cmovnz    rax, r8                                             ; use them if there are any
  ret                                                           ; return to caller
.End_Copy_Dead:
  xor       eax, eax                                            ; load result, nothing is left
  mov       [rcx+Enemy.kind], rax                               ; remove it
.End_Copy_Return:
  ret                                                           ; return to caller

;
; @brief   Lets a new copy stay where it is.
;
; @details Without news of the host it does not move.
;
; @param   rcx  Enemy
; @retval  None
;
global CopyStart
CopyStart:
.CopyStart_Start:
  cmp       dword [Net_Role], ROLE_CLIENT                       ; test for a client
  jne       .CopyStart_Return                                   ; branch if the enemies think here
  mov       rax, [rcx+Body.x]                                   ; load X and Y
  mov       [rcx+Enemy.push], rax                               ; store the goal
  mov       eax, [rcx+Body.z]                                   ; load the height
  mov       [rcx+Enemy.fall], eax                               ; store the goal
.CopyStart_Return:
  ret                                                           ; return to caller

;
; @brief   Moves a copy and shows its next picture.
;
; @details For enemies of the host and for other players. It decides nothing.
;
; @param   rcx  Enemy
; @retval  None
;
global CopyMove
CopyMove:
.CopyMove_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the enemy
  call      Glide                                               ; move it
  movss     xmm0, [rbx+Enemy.time]                              ; load the time
  subss     xmm0, [Player_Time]                                 ; subtract the time of this frame
  movss     [rbx+Enemy.time], xmm0                              ; store it
.CopyMove_Next:
  xorps     xmm1, xmm1                                          ; load zero
  comiss    xmm1, [rbx+Enemy.time]                              ; test the time
  jb        .CopyMove_Light                                     ; branch if the picture stays
  mov       rax, [rbx+Enemy.frame]                              ; load the picture
  add       rax, EnemyFrame_size                                ; go to the next one
  cmp       qword [rax+EnemyFrame.name], 0                      ; test for the end of the list
  jne       .CopyMove_Store                                     ; branch if there is one
  mov       rcx, rbx                                            ; load the enemy
  call      End_Copy                                            ; choose the next list
  test      rax, rax                                            ; test it
  jz        .CopyMove_Pop_Registers                             ; branch if nothing is left
.CopyMove_Store:
  mov       [rbx+Enemy.frame], rax                              ; store the picture
  call      Picture_Time                                        ; get its time
  addss     xmm0, [rbx+Enemy.time]                              ; add what is left
  movss     [rbx+Enemy.time], xmm0                              ; store it
  jmp       .CopyMove_Next                                      ; test the time again
.CopyMove_Light:
  mov       rcx, rbx                                            ; load the enemy
  call      EnemyLight                                          ; get the light of the room
.CopyMove_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Copies_To_Byte:
  dd        40.7436654                                          ; 256 parts of a full turn for a radian
Copies_From_Byte:
  dd        0.0245436926                                        ; radians for each of 256 parts
Copies_Step:
  dd        0.0285714286                                        ; seconds of one step, 35 per second
Copies_Still:
  dd        1000.0                                              ; pictures that last longer never change
Copies_Forever:
  dd        1.0e9                                               ; seconds of the last picture
Copies_Soft:
  dd        16.0                                                ; part of the way for each second
Copies_Far:
  dd        16384.0                                             ; square of a way that is done at once
Copies_One:
  dd        1.0                                                 ; number 1

;
; Variables.
; The .bss section is used for data that starts as zero.
;
section .bss                                                    ; section of variables

Copies_Next:
  resd      PLAYERS                                             ; next enemy for each player
