;
; FILE: events.asm
;
; DESCRIPTION:
; FighterVex Events. Tells the other players what happens once: shots, hits, sounds,
; doors, the exit and the next map, and does what they tell. Nothing that comes from
; another computer is trusted.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern Effect_Count
extern Effect_Puff
extern EffectPut
extern Enemies
extern Enemies_Count
extern EnemyHurt
extern Exit_First
extern Exit_Map
extern Exit_Shown
extern ExitFinish
extern ExitGo
extern Fight_From
extern FightBlast
extern Game_Options
extern Health_Dead
extern HealthHurt
extern HealthStart
extern ItemsDrop
extern Main_Playing
extern Map_Line_Count
extern Map_Lines
extern Map_Sum
extern MapEnter
extern Mates
extern MatesHide
extern MateThere
extern MoverTrigger
extern Net_Player
extern Net_Role
extern Net_Round
extern NetLeave
extern NetSend
extern NoiseMake
extern Player_Body
extern SoundAt
extern SwitchPress
extern WadFind
extern Weapon_Message
extern Weapon_Message_Text
extern WeaponStart

MOST_DAMAGE                   equ 4000                          ; most damage of one hit
TEXT_NUMBER                   equ 7                             ; place of the number in a text

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Sends the event in Event_Now.
;
; @details A client sends to the host, the host to all clients.
;
; @param   cl   EVENT_ number
; @retval  None
;
Send_Now:
.Send_Now_Start:
  mov       [Event_Now+Event.kind], cl                          ; store the kind
  lea       rcx, [Event_Now]                                    ; load the event
  mov       edx, ALL_PLAYERS                                    ; load all players
  jmp       NetSend                                             ; send it

;
; @brief   Copies a place into Event_Now.
;
; @details A place has three numbers.
;
; @param   rdx  address of the place
; @retval  None
;
Copy_Place:
.Copy_Place_Start:
  mov       rax, [rdx]                                          ; load X and Y
  mov       [Event_Now+Event.place], rax                        ; store them
  mov       eax, [rdx+8]                                        ; load Z
  mov       [Event_Now+Event.place+8], eax                      ; store it
  ret                                                           ; return to caller

;
; @brief   Tells the others about a missile, a puff or blood.
;
; @details Every computer moves its own copy. What a copy does to somebody is decided
;          in FightHurt.
;
; @param   rcx  EffectKind
; @param   rdx  address of the place
; @param   r8   address of the direction
; @param   r9   who did it, or 0
; @retval  None
;
global EventEffect
EventEffect:
.EventEffect_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the kind
  call      Copy_Place                                          ; store the place
  mov       rax, [r8]                                           ; load X and Y of the direction
  mov       [Event_Now+Event.way], rax                          ; store them
  mov       eax, [r8+8]                                         ; load Z of the direction
  mov       [Event_Now+Event.way+8], eax                        ; store it
.EventEffect_Owner:
  mov       eax, NO_OWNER                                       ; load nobody
  test      r9, r9                                              ; test the owner
  jz        .EventEffect_Store                                  ; branch if there is none
  mov       eax, [Net_Player]                                   ; load the own number
  not       eax                                                 ; players are -1, -2, -3 and -4
  lea       rcx, [Player_Body]                                  ; load the player
  cmp       r9, rcx                                             ; compare the owner
  je        .EventEffect_Store                                  ; branch if it is the player
  mov       rax, r9                                             ; load the owner
  sub       rax, [Enemies]                                      ; calculate its place
  xor       edx, edx                                            ; clear the upper half
  mov       ecx, Enemy_size                                     ; load the size of an enemy
  div       rcx                                                 ; calculate its number
.EventEffect_Store:
  mov       [Event_Now+Event.value], eax                        ; store the owner
  mov       rax, rbx                                            ; load the kind
  lea       rcx, [Effect_Puff]                                  ; load the first kind
  sub       rax, rcx                                            ; calculate its place
  xor       edx, edx                                            ; clear the upper half
  mov       ecx, EffectKind_size                                ; load the size of a kind
  div       ecx                                                 ; calculate its number
  mov       [Event_Now+Event.number], ax                        ; store it
  mov       ecx, EVENT_EFFECT                                   ; load the event
  call      Send_Now                                            ; send it
.EventEffect_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tells the others about a sound.
;
; @details The own computer plays it in another way.
;
; @param   rcx  name of the sound, or 0
; @param   rdx  address of the place
; @retval  None
;
global EventSound
EventSound:
.EventSound_Start:
  cmp       dword [Net_Role], ROLE_HOST                         ; test for a game with others
  jb        .EventSound_Return                                  ; branch if nobody else is there
  test      rcx, rcx                                            ; test the name
  jz        .EventSound_Return                                  ; branch if there is no sound
  mov       [Event_Now+Event.way], rcx                          ; store the name
  sub       rsp, 40                                             ; reserve shadow space
  call      Copy_Place                                          ; store the place
  mov       ecx, EVENT_SOUND                                    ; load the event
  call      Send_Now                                            ; send it
  add       rsp, 40                                             ; release the stack
.EventSound_Return:
  ret                                                           ; return to caller

;
; @brief   Plays a sound for everybody.
;
; @details For enemies, lifts and doors.
;
; @param   rcx  name of the sound, or 0
; @param   rdx  address of the place
; @retval  None
;
global EventSoundAt
EventSoundAt:
.EventSoundAt_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the name
  mov       rsi, rdx                                            ; keep the place
  call      EventSound                                          ; tell the others
  mov       rcx, rbx                                            ; load the name
  mov       rdx, rsi                                            ; load the place
  call      SoundAt                                             ; play it here
.EventSoundAt_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tells the host that this player hit an enemy.
;
; @details The host decides what the enemy does.
;
; @param   rcx  the enemy
; @param   edx  damage
; @retval  None
;
global EventHit
EventHit:
.EventHit_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  mov       [Event_Now+Event.value], edx                        ; store the damage
  mov       rax, [Fight_From]                                   ; load where the hit came from
  mov       [Event_Now+Event.place], rax                        ; store it
  mov       rax, rcx                                            ; load the enemy
  sub       rax, [Enemies]                                      ; calculate its place
  xor       edx, edx                                            ; clear the upper half
  mov       ecx, Enemy_size                                     ; load the size of an enemy
  div       rcx                                                 ; calculate its number
  mov       [Event_Now+Event.number], ax                        ; store it
  mov       ecx, EVENT_HIT                                      ; load the event
  call      Send_Now                                            ; send it
.EventHit_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Tells another player that an enemy hit.
;
; @details The own computer of that player takes the health away.
;
; @param   rcx  one of Mates
; @param   edx  damage
; @retval  None
;
global EventHurt
EventHurt:
.EventHurt_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  jne       .EventHurt_Pop_Registers                            ; branch if this is not its work
  mov       [Event_Now+Event.value], edx                        ; store the damage
  mov       rax, [Fight_From]                                   ; load where the hit came from
  mov       [Event_Now+Event.place], rax                        ; store it
  lea       rax, [Mates]                                        ; load the first player
  sub       rcx, rax                                            ; calculate the place
  mov       rax, rcx                                            ; load it
  xor       edx, edx                                            ; clear the upper half
  mov       ecx, Enemy_size                                     ; load the size
  div       ecx                                                 ; calculate the number
  mov       ecx, eax                                            ; load it
  mov       edx, 1                                              ; load one bit
  shl       edx, cl                                             ; move it to the player
  mov       byte [Event_Now+Event.kind], EVENT_HURT             ; store the kind
  lea       rcx, [Event_Now]                                    ; load the event
  call      NetSend                                             ; send it
.EventHurt_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Tells the host that this player uses a line.
;
; @details The host moves the lift or the door.
;
; @param   rcx  MapLine
; @param   edx  MOVER_USE or MOVER_WALK
; @retval  None
;
global EventUse
EventUse:
.EventUse_Start:
  mov       [Event_Now+Event.value], edx                        ; store the way
  sub       rcx, [Map_Lines]                                    ; calculate the place of the line
  shr       rcx, 5                                              ; divide by the size
  mov       [Event_Now+Event.number], cx                        ; store its number
  mov       ecx, EVENT_USE                                      ; load the event
  jmp       Send_Now                                            ; send it

;
; @brief   Tells players that a switch changed.
;
; @details Only the host calls it.
;
; @param   rcx  MapLine
; @param   edx  SWITCH_ number
; @param   r8d  bits of the players
; @retval  None
;
global EventSwitch
EventSwitch:
.EventSwitch_Start:
  mov       byte [Event_Now+Event.kind], EVENT_SWITCH           ; store the kind
  mov       [Event_Now+Event.value], edx                        ; store how it works
  sub       rcx, [Map_Lines]                                    ; calculate place of the line
  shr       rcx, 5                                              ; calculate its number
  mov       [Event_Now+Event.number], cx                        ; store it
  mov       edx, r8d                                            ; load the players
  lea       rcx, [Event_Now]                                    ; load address of the event
  jmp       NetSend                                             ; send it

;
; @brief   Tells the host that this player made noise.
;
; @details The host lets the enemies listen.
;
; @param   None
; @retval  None
;
global EventShot
EventShot:
.EventShot_Start:
  mov       ecx, EVENT_SHOT                                     ; load the event
  jmp       Send_Now                                            ; send it

;
; @brief   Tells the others what an enemy lost.
;
; @details Every player finds an own one.
;
; @param   rcx  address of the place
; @param   edx  type of the thing
; @retval  None
;
global EventDrop
EventDrop:
.EventDrop_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  mov       [Event_Now+Event.value], edx                        ; store the type
  mov       rax, [rcx]                                          ; load X and Y
  mov       [Event_Now+Event.place], rax                        ; store them
  mov       ecx, EVENT_DROP                                     ; load the event
  call      Send_Now                                            ; send it
.EventDrop_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Tells the others that a barrel exploded.
;
; @details Every computer hurts its own player.
;
; @param   rcx  address of the place
; @param   edx  damage
; @retval  None
;
global EventBlast
EventBlast:
.EventBlast_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  mov       [Event_Now+Event.value], edx                        ; store the damage
  mov       rdx, rcx                                            ; load the place
  call      Copy_Place                                          ; store it
  mov       ecx, EVENT_BLAST                                    ; load the event
  call      Send_Now                                            ; send it
.EventBlast_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Tells that somebody found the exit.
;
; @details A client asks the host, the host tells everybody.
;
; @param   ecx  1 for the secret exit, else 0
; @retval  None
;
global EventFinish
EventFinish:
.EventFinish_Start:
  mov       [Event_Now+Event.value], ecx                        ; store the exit
  mov       ecx, EVENT_FINISH                                   ; load the event
  jmp       Send_Now                                            ; send it

;
; @brief   Asks the host for the next map.
;
; @details Everybody can go on, not only the host.
;
; @param   None
; @retval  None
;
global EventGo
EventGo:
.EventGo_Start:
  mov       ecx, EVENT_GO                                       ; load the event
  jmp       Send_Now                                            ; send it

;
; @brief   Tells clients which map is played.
;
; @details They load it from their own files. The sum shows if it is the same map.
;
; @param   ecx  one bit for each player who gets it
; @param   edx  1 if the players start with the first weapons, else 0
; @retval  None
;
global EventMap
EventMap:
.EventMap_Start:
  mov       byte [Event_Now+Event.kind], EVENT_MAP              ; store the kind
  mov       [Event_Now+Event.number], dx                        ; store the start
  mov       rax, [Game_Options+Options.map]                     ; load name of the map
  mov       [Event_Now+Event.place], rax                        ; store it
  mov       eax, [Game_Options+Options.skill]                   ; load the skill
  mov       [Event_Now+Event.value], eax                        ; store it
  mov       eax, [Map_Sum]                                      ; load the sum of the map
  mov       [Event_Now+Event.way], eax                          ; store it
  mov       edx, ecx                                            ; load the players
  lea       rcx, [Event_Now]                                    ; load the event
  jmp       NetSend                                             ; send it

;
; @brief   Takes all clients to a new map.
;
; @details Runs after every start of a map. Only the host does something. Behind the
;          last map everybody starts with the first weapons again.
;
; @param   None
; @retval  None
;
global EventEnter
EventEnter:
.EventEnter_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  call      MatesHide                                           ; nobody is on the new map yet
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  jne       .EventEnter_Pop_Registers                           ; branch if this is not its work
  movzx     eax, byte [Net_Round]                               ; load number of the map
  inc       al                                                  ; count the map, after 255 follows 0
  mov       [Net_Round], eax                                    ; store it
  mov       ecx, ALL_PLAYERS                                    ; load all players
  xor       edx, edx                                            ; clear the sign
  cmp       qword [Exit_Map], 0                                 ; test for the end of the game
  sete      dl                                                  ; set 1 if it starts again
  call      EventMap                                            ; tell them
.EventEnter_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Shows who came or left.
;
; @details The number of the player is written into the text.
;
; @param   ecx  TEXT_ number
; @param   edx  number of the player
; @retval  None
;
Write_Text:
.Write_Text_Start:
  lea       rax, [Event_Joined]                                 ; load the first text
  lea       r8, [Event_Left]                                    ; load the second text
  test      ecx, ecx                                            ; test the number
  cmovnz    rax, r8                                             ; use the second one
  add       edx, '1'                                            ; people count from 1
  mov       [rax+TEXT_NUMBER], dl                               ; write the number
  mov       [Weapon_Message_Text], rax                          ; store the text
  mov       eax, [Event_Time]                                   ; load the time
  mov       [Weapon_Message], eax                               ; show it that long
  ret                                                           ; return to caller

;
; @brief   Tells everybody who came or left.
;
; @details The host shows it here too.
;
; @param   ecx  TEXT_ number
; @param   edx  number of the player
; @retval  None
;
global EventText
EventText:
.EventText_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       [Event_Now+Event.number], cx                        ; store the text
  mov       [Event_Now+Event.value], edx                        ; store the player
  call      Write_Text                                          ; show it here
  mov       ecx, EVENT_TEXT                                     ; load the event
  call      Send_Now                                            ; send it
.EventText_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests numbers that came from another computer.
;
; @details Broken numbers and very large ones never reach the game.
;
; @param   rcx  address of the numbers
; @param   edx  how many
; @retval  eax  1 if all are good, else 0
;
global EventReal
EventReal:
.EventReal_Start:
  xor       eax, eax                                            ; load result, broken
.EventReal_Next:
  mov       r8d, [rcx+rdx*4-4]                                  ; load a number
  and       r8d, 0x7FFFFFFF                                     ; remove the sign
  cmp       r8d, [Event_Largest]                                ; compare with the largest one, broken numbers are larger
  ja        .EventReal_Return                                   ; branch if it is not good
  dec       edx                                                 ; count down
  jnz       .EventReal_Next                                     ; repeat for the next one
  mov       eax, 1                                              ; load result, good
.EventReal_Return:
  ret                                                           ; return to caller

;
; @brief   Loads the map of the host.
;
; @details A map that is missing or different ends the game with others.
;
; @param   rbx  Event
; @param   esi  number of the player
; @retval  None
;
Run_Map:
.Run_Map_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  cmp       dword [Net_Role], ROLE_CLIENT                       ; test for a client
  jne       .Run_Map_Pop_Registers                              ; branch if the sender may not do this
  movzx     eax, byte [rbx+Event.round]                         ; load number of the map
  mov       [Net_Round], eax                                    ; store it
  mov       rax, [rbx+Event.place]                              ; load name of the map
  mov       [Game_Options+Options.map], rax                     ; store it
  mov       eax, [rbx+Event.value]                              ; load the skill
  mov       [Game_Options+Options.skill], eax                   ; store it
  mov       dword [Game_Options+Options.at], 0                  ; start at the place of the map
  cmp       word [rbx+Event.number], 0                          ; test the start
  jne       .Run_Map_Fresh                                      ; branch if all start with the first weapons
  cmp       dword [Health_Dead], 0                              ; test the player
  je        .Run_Map_Enter                                      ; branch if the player lives
.Run_Map_Fresh:
  call      HealthStart                                         ; give full health
  call      WeaponStart                                         ; give the first weapons
.Run_Map_Enter:
  call      MapEnter                                            ; load the map
  mov       eax, [Map_Sum]                                      ; load the sum of the own map
  cmp       dword [Main_Playing], 0                             ; test the map
  je        .Run_Map_Wrong                                      ; branch if it is missing
  cmp       eax, [rbx+Event.way]                                ; compare the sums
  je        .Run_Map_Pop_Registers                              ; branch if both are the same
.Run_Map_Wrong:
  mov       rax, [Exit_First]                                   ; load the first own map
  mov       [Game_Options+Options.map], rax                     ; go back to it
  lea       rcx, [Event_Wrong_Map]                              ; load the message
  call      NetLeave                                            ; go on alone
.Run_Map_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Shows the effect of another player or enemy.
;
; @details The host passes effects of a client on. A client may only name itself as
;          the owner.
;
; @param   rbx  Event
; @param   esi  number of the player
; @retval  None
;
Run_Effect:
.Run_Effect_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  movzx     eax, word [rbx+Event.number]                        ; load number of the kind
  cmp       eax, [Effect_Count]                                 ; compare with number of kinds
  jae       .Run_Effect_Pop_Registers                           ; branch if it is false
  lea       rcx, [rbx+Event.place]                              ; load place and direction
  mov       edx, 6                                              ; load how many numbers
  call      EventReal                                           ; test them
  test      eax, eax                                            ; test the result
  jz        .Run_Effect_Pop_Registers                           ; branch if they are broken
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  jne       .Run_Effect_Owner                                   ; branch if it is a client
  mov       eax, esi                                            ; load the sender
  not       eax                                                 ; players are -1, -2, -3 and -4
  cmp       dword [rbx+Event.value], NO_OWNER                   ; test for an effect of nobody
  je        .Run_Effect_Pass                                    ; branch if it is one
  mov       [rbx+Event.value], eax                              ; nobody can speak for somebody else
.Run_Effect_Pass:
  mov       ecx, esi                                            ; load the sender
  mov       edx, 1                                              ; load one bit
  shl       edx, cl                                             ; move it to the sender
  xor       edx, ALL_PLAYERS                                    ; all others get it
  mov       rcx, rbx                                            ; load the event
  call      NetSend                                             ; pass it on
.Run_Effect_Owner:
  movzx     eax, word [rbx+Event.number]                        ; load number of the kind
  imul      eax, eax, EffectKind_size                           ; calculate its place
  lea       rcx, [Effect_Puff]                                  ; load the first kind
  add       rcx, rax                                            ; calculate the address
  xor       r9d, r9d                                            ; load nobody
  mov       eax, [rbx+Event.value]                              ; load the owner
  cmp       eax, NO_OWNER                                       ; test for nobody
  je        .Run_Effect_Nobody                                  ; branch if there is none
  test      eax, eax                                            ; test for a player
  js        .Run_Effect_Player                                  ; branch if it is one
  cmp       eax, [Enemies_Count]                                ; compare with number of enemies
  jae       .Run_Effect_Pop_Registers                           ; branch if it is false
  imul      r9, rax, Enemy_size                                 ; calculate the place
  add       r9, [Enemies]                                       ; calculate the address
  jmp       .Run_Effect_Add                                     ; branch to the effect
.Run_Effect_Player:
  not       eax                                                 ; get the number of the player
  cmp       eax, PLAYERS                                        ; compare with the most
  jae       .Run_Effect_Pop_Registers                           ; branch if it is false
  imul      eax, eax, Enemy_size                                ; calculate the place
  lea       r9, [Mates]                                         ; load the first player
  add       r9, rax                                             ; calculate the address
  jmp       .Run_Effect_Add                                     ; branch to the effect
.Run_Effect_Nobody:
  cmp       qword [rcx+EffectKind.after], 0                     ; test for a missile
  jne       .Run_Effect_Pop_Registers                           ; branch if it is one, it needs an owner
.Run_Effect_Add:
  lea       rdx, [rbx+Event.place]                              ; load the place
  lea       r8, [rbx+Event.way]                                 ; load the direction
  call      EffectPut                                           ; show it
.Run_Effect_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Plays the sound of another player or enemy.
;
; @details Only sounds that a WAD has are used.
;
; @param   rbx  Event
; @param   esi  number of the player
; @retval  None
;
Run_Sound:
.Run_Sound_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  lea       rcx, [rbx+Event.place]                              ; load the place
  mov       edx, 3                                              ; load how many numbers
  call      EventReal                                           ; test them
  test      eax, eax                                            ; test the result
  jz        .Run_Sound_Pop_Registers                            ; branch if they are broken
  cmp       word [rbx+Event.way], "DS"                          ; compare with the start of all sounds
  jne       .Run_Sound_Pop_Registers                            ; branch if it is none
  mov       rcx, [rbx+Event.way]                                ; load the name
  call      WadFind                                             ; look for it
  test      eax, eax                                            ; test the result
  js        .Run_Sound_Pop_Registers                            ; branch if there is none
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  jne       .Run_Sound_Play                                     ; branch if it is a client
  mov       ecx, esi                                            ; load the sender
  mov       edx, 1                                              ; load one bit
  shl       edx, cl                                             ; move it to the sender
  xor       edx, ALL_PLAYERS                                    ; all others get it
  mov       rcx, rbx                                            ; load the event
  call      NetSend                                             ; pass it on
.Run_Sound_Play:
  mov       rcx, [rbx+Event.way]                                ; load the name
  lea       rdx, [rbx+Event.place]                              ; load the place
  call      SoundAt                                             ; play it
.Run_Sound_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Hurts an enemy that a client hit.
;
; @details The damage of one hit has a limit.
;
; @param   rbx  Event
; @param   esi  number of the player
; @retval  None
;
Run_Hit:
.Run_Hit_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  jne       .Run_Hit_Pop_Registers                              ; branch if the sender may not do this
  movzx     eax, word [rbx+Event.number]                        ; load number of the enemy
  cmp       eax, [Enemies_Count]                                ; compare with number of enemies
  jae       .Run_Hit_Pop_Registers                              ; branch if it is false
  imul      r10, rax, Enemy_size                                ; calculate the place
  add       r10, [Enemies]                                      ; calculate the address
  mov       eax, [rbx+Event.value]                              ; load the damage
  dec       eax                                                 ; 0 is false too
  cmp       eax, MOST_DAMAGE                                    ; compare with the most
  jae       .Run_Hit_Pop_Registers                              ; branch if it is false
  lea       rcx, [rbx+Event.place]                              ; load where it came from
  mov       edx, 2                                              ; load how many numbers
  call      EventReal                                           ; test them
  test      eax, eax                                            ; test the result
  jz        .Run_Hit_Pop_Registers                              ; branch if they are broken
  mov       rax, [rbx+Event.place]                              ; load where it came from
  mov       [Fight_From], rax                                   ; store it
  mov       rcx, r10                                            ; load the enemy
  mov       edx, [rbx+Event.value]                              ; load the damage
  imul      eax, esi, Enemy_size                                ; calculate the place of the player
  lea       r8, [Mates]                                         ; load the first player
  add       r8, rax                                             ; calculate who did it
  call      EnemyHurt                                           ; hurt it
.Run_Hit_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Hurts this player.
;
; @details The host says that an enemy hit.
;
; @param   rbx  Event
; @param   esi  number of the player
; @retval  None
;
Run_Hurt:
.Run_Hurt_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  cmp       dword [Net_Role], ROLE_CLIENT                       ; test for a client
  jne       .Run_Hurt_Pop_Registers                             ; branch if the sender may not do this
  mov       eax, [rbx+Event.value]                              ; load the damage
  dec       eax                                                 ; 0 is false too
  cmp       eax, MOST_DAMAGE                                    ; compare with the most
  jae       .Run_Hurt_Pop_Registers                             ; branch if it is false
  lea       rcx, [rbx+Event.place]                              ; load where it came from
  mov       edx, 2                                              ; load how many numbers
  call      EventReal                                           ; test them
  test      eax, eax                                            ; test the result
  jz        .Run_Hurt_Pop_Registers                             ; branch if they are broken
  mov       rax, [rbx+Event.place]                              ; load where it came from
  mov       [Fight_From], rax                                   ; store it
  lea       rcx, [Player_Body]                                  ; load the player
  mov       edx, [rbx+Event.value]                              ; load the damage
  call      HealthHurt                                          ; hurt the player
.Run_Hurt_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Uses a line for a client.
;
; @details It does the same as for the host.
;
; @param   rbx  Event
; @param   esi  number of the player
; @retval  None
;
Run_Use:
.Run_Use_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  jne       .Run_Use_Pop_Registers                              ; branch if the sender may not do this
  movzx     ecx, word [rbx+Event.number]                        ; load number of the line
  cmp       ecx, [Map_Line_Count]                               ; compare with number of lines
  jae       .Run_Use_Pop_Registers                              ; branch if it is false
  shl       rcx, 5                                              ; multiply by the size
  add       rcx, [Map_Lines]                                    ; calculate the address
  mov       edx, [rbx+Event.value]                              ; load the way
  call      MoverTrigger                                        ; move what belongs to it
.Run_Use_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Lets the enemies hear a client.
;
; @details The noise starts where the client is.
;
; @param   rbx  Event
; @param   esi  number of the player
; @retval  None
;
Run_Shot:
.Run_Shot_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  jne       .Run_Shot_Pop_Registers                             ; branch if the sender may not do this
  mov       ecx, esi                                            ; load the player
  call      MateThere                                           ; test if the player is on the map
  test      eax, eax                                            ; test the result
  jz        .Run_Shot_Pop_Registers                             ; branch if not
  imul      eax, esi, Enemy_size                                ; calculate the place of the player
  lea       rcx, [Mates]                                        ; load the first player
  add       rcx, rax                                            ; calculate the address
  call      NoiseMake                                           ; make the noise
.Run_Shot_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Puts down what an enemy lost.
;
; @details The host says what and where.
;
; @param   rbx  Event
; @param   esi  number of the player
; @retval  None
;
Run_Drop:
.Run_Drop_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  cmp       dword [Net_Role], ROLE_CLIENT                       ; test for a client
  jne       .Run_Drop_Pop_Registers                             ; branch if the sender may not do this
  lea       rcx, [rbx+Event.place]                              ; load the place
  mov       edx, 2                                              ; load how many numbers
  call      EventReal                                           ; test them
  test      eax, eax                                            ; test the result
  jz        .Run_Drop_Pop_Registers                             ; branch if they are broken
  lea       rcx, [rbx+Event.place]                              ; load the place
  mov       edx, [rbx+Event.value]                              ; load the type
  call      ItemsDrop                                           ; put it down
.Run_Drop_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Ends the map.
;
; @details The host does it for everybody, a client follows.
;
; @param   rbx  Event
; @param   esi  number of the player
; @retval  None
;
Run_Finish:
.Run_Finish_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  cmp       dword [Exit_Shown], 0                               ; test if the map ended already
  jne       .Run_Finish_Pop_Registers                           ; branch if it did
  xor       ecx, ecx                                            ; load the usual exit
  cmp       dword [rbx+Event.value], 0                          ; test the exit
  setne     cl                                                  ; set 1 for the secret one
  call      ExitFinish                                          ; end the map
.Run_Finish_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Goes to the next map for a client.
;
; @details Only after the end of the map.
;
; @param   rbx  Event
; @param   esi  number of the player
; @retval  None
;
Run_Go:
.Run_Go_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  jne       .Run_Go_Pop_Registers                               ; branch if the sender may not do this
  cmp       dword [Exit_Shown], 0                               ; test for the end of the map
  je        .Run_Go_Pop_Registers                               ; branch if it goes on
  call      ExitGo                                              ; go to the next map
.Run_Go_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Lets a barrel hurt this player.
;
; @details The host takes care of the enemies.
;
; @param   rbx  Event
; @param   esi  number of the player
; @retval  None
;
Run_Blast:
.Run_Blast_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  cmp       dword [Net_Role], ROLE_CLIENT                       ; test for a client
  jne       .Run_Blast_Pop_Registers                            ; branch if the sender may not do this
  mov       eax, [rbx+Event.value]                              ; load the damage
  dec       eax                                                 ; 0 is false too
  cmp       eax, MOST_DAMAGE                                    ; compare with the most
  jae       .Run_Blast_Pop_Registers                            ; branch if it is false
  lea       rcx, [rbx+Event.place]                              ; load the place
  mov       edx, 3                                              ; load how many numbers
  call      EventReal                                           ; test them
  test      eax, eax                                            ; test the result
  jz        .Run_Blast_Pop_Registers                            ; branch if they are broken
  lea       rcx, [rbx+Event.place]                              ; load the place
  mov       edx, [rbx+Event.value]                              ; load the damage
  xor       r8d, r8d                                            ; nobody did it
  call      FightBlast                                          ; hurt who is near
.Run_Blast_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Shows who came or left.
;
; @details A new player does not need to read the own number.
;
; @param   rbx  Event
; @param   esi  number of the player
; @retval  None
;
Run_Text:
.Run_Text_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  cmp       dword [Net_Role], ROLE_CLIENT                       ; test for a client
  jne       .Run_Text_Pop_Registers                             ; branch if the sender may not do this
  movzx     ecx, word [rbx+Event.number]                        ; load the text
  mov       edx, [rbx+Event.value]                              ; load the player
  cmp       edx, PLAYERS                                        ; compare with the most
  jae       .Run_Text_Pop_Registers                             ; branch if it is false
  cmp       edx, [Net_Player]                                   ; compare with the own number
  je        .Run_Text_Pop_Registers                             ; branch if it is this player
  call      Write_Text                                          ; show it
.Run_Text_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Changes a switch as the host says.
;
; @details Hosts do not listen to it.
;
; @param   rbx  Event
; @retval  None
;
Run_Switch:
.Run_Switch_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  cmp       dword [Net_Role], ROLE_CLIENT                       ; test for a client
  jne       .Run_Switch_Pop_Registers                           ; branch if this is none
  movzx     ecx, word [rbx+Event.number]                        ; load the line
  cmp       ecx, [Map_Line_Count]                               ; compare with number of lines
  jae       .Run_Switch_Pop_Registers                           ; branch if it is false
  mov       edx, [rbx+Event.value]                              ; load how it works
  cmp       edx, SWITCH_SILENT                                  ; compare with the last way
  ja        .Run_Switch_Pop_Registers                           ; branch if it is false
  shl       rcx, 5                                              ; calculate place of the line
  add       rcx, [Map_Lines]                                    ; calculate its address
  call      SwitchPress                                         ; press it
.Run_Switch_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Does what an event of another player says.
;
; @details Events of an older map are too late. Everything in them is tested before it
;          is used.
;
; @param   rcx  Event
; @param   edx  number of the player who sent it
; @retval  None
;
global EventRun
EventRun:
.EventRun_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the event
  mov       esi, edx                                            ; keep the player
  movzx     eax, byte [rbx+Event.kind]                          ; load the kind
  cmp       eax, EVENT_SWITCH                                   ; compare with the last one
  ja        .EventRun_Pop_Registers                             ; branch if it is false
  cmp       eax, EVENT_MAP                                      ; test for a new map
  je        .EventRun_Call                                      ; branch if it is one
  movzx     ecx, byte [rbx+Event.round]                         ; load number of the map
  cmp       ecx, [Net_Round]                                    ; compare it
  jne       .EventRun_Pop_Registers                             ; branch if it is another map
.EventRun_Call:
  lea       rcx, [Event_Runs]                                   ; load the functions
  mov       rax, [rcx+rax*8]                                    ; load the right one
  test      rax, rax                                            ; test it
  jz        .EventRun_Pop_Registers                             ; branch if there is none
  call      rax                                                 ; do it
.EventRun_Pop_Registers:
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
Event_Runs:
  dq        0, Run_Map, Run_Effect, Run_Sound                   ; one function for each EVENT_ number
  dq        Run_Hit, Run_Hurt, Run_Use, Run_Shot                ; damage, doors and shots
  dq        Run_Drop, Run_Finish, Run_Go                        ; things, and the end of a map
  dq        Run_Blast, Run_Text, Run_Switch                     ; blasts, messages and switches
Event_Largest:
  dd        100000.0                                            ; largest number that a map can need
Event_Time:
  dd        5.0                                                 ; seconds that a message is shown
Event_Wrong_Map:
  db        "Your game.wad is not the one of the host", 0       ; message for the player

;
; Data.
; The .data section holds data that starts with a value.
;
section .data                                                   ; data section

Event_Joined:
  db        "Player 0 joined", 0                                ; text with a place for the number
Event_Left:
  db        "Player 0 left", 0                                  ; text with a place for the number

;
; Variables.
; The .bss section is used for data that starts as zero.
;
section .bss                                                    ; section of variables

  alignb    16                                                  ; events are copied 16 bytes at once
Event_Now:
  resb      Event_size                                          ; event that is written
