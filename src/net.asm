;
; FILE: net.asm
;
; DESCRIPTION:
; FighterVex Network. Carries packets between the host and up to three clients. Places
; are sent all the time and may get lost. Events are repeated until they arrive.
; A client needs a secret key, so nobody can speak for somebody else.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern CopiesRead
extern CopiesSend
extern Enemies_Killed
extern EventMap
extern EventRun
extern EventText
extern Game_Config
extern GetTime
extern HealthStart
extern MapEnter
extern MateHide
extern MatesRead
extern MatesWrite
extern MateThere
extern PlatformNetClose
extern PlatformNetFind
extern PlatformNetOpen
extern PlatformNetReceive
extern PlatformNetSend
extern PlatformRandom
extern SwitchesSend
extern Weapon_Message
extern Weapon_Message_Text
extern WeaponStart

NET_MAGIC                     equ 0x314E5646                    ; "FVN1", changes with every new form of the packets
KEY_ROUNDS                    equ 6                             ; how often a key is mixed
EVENTS                        equ 1024                          ; most events that wait for one player, a power of 2
EVENTS_LAZY                   equ 256                           ; from here on sounds and puffs are left out
EFFECTS_LAZY                  equ 2                             ; the first effects are puff and blood
PACKET_EVENTS                 equ 32                            ; most events in one packet
EVENT_PACKETS                 equ 4                             ; most packets with events at once
PACKET_BYTES                  equ 1472                          ; largest packet that travels in one piece
MOST_PACKETS                  equ 256                           ; most packets that are read in one frame
HELLO_BYTES                   equ 64                            ; size of the first question
KNOCK_PAUSE                   equ 8                             ; ticks between two questions, a power of 2
GOODBYES                      equ 3                             ; how often a goodbye is sent
NAME_LETTERS                  equ 256                           ; room for the name of a computer
NO_ROUND                      equ 0x100                         ; no map has this number

; Another player on the other side of the network
struc Peer
  .address:             resb 16                                 ; internet address
  .key:                 resq 1                                  ; secret key
  .heard:               resq 1                                  ; time of the last packet
  .used:                resd 1                                  ; 1 if somebody is there
  .first:               resd 1                                  ; number of the oldest event that is not confirmed
  .next:                resd 1                                  ; number of the next new event
  .wanted:              resd 1                                  ; number of the event that is expected from there
  .sent:                resd 1                                  ; number of the last packet to there
  .seen:                resd 1                                  ; number of the newest packet from there
  .round:               resd 1                                  ; number of the map that is played there
  .pad:                 resd 1                                  ; keeps the size a multiple of 16
  .events:              resb EVENTS*Event_size                  ; ring of events
endstruc

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Gets the place of another player.
;
; @details A client knows only the host, who has the number 0.
;
; @param   ecx  number of the player
; @retval  rax  address of the peer
;
Get_Peer:
.Get_Peer_Start:
  mov       ecx, ecx                                            ; clear the upper half
  imul      rcx, rcx, Peer_size                                 ; calculate the place
  lea       rax, [Net_Peers]                                    ; load the first one
  add       rax, rcx                                            ; calculate the address
  ret                                                           ; return to caller

;
; @brief   Prepares the place of a new player.
;
; @details The events of an old one do not matter, because their numbers start
;          again.
;
; @param   rcx  address of the peer
; @param   rdx  internet address
; @param   r8   key
; @retval  None
;
Start_Peer:
.Start_Peer_Start:
  xorps     xmm0, xmm0                                          ; load zeros
  movups    [rcx+Peer.heard], xmm0                              ; clear the first numbers
  movups    [rcx+Peer.next], xmm0                               ; clear the other numbers
  movups    xmm0, [rdx]                                         ; load the internet address
  movups    [rcx+Peer.address], xmm0                            ; store it
  mov       [rcx+Peer.key], r8                                  ; store the key
  mov       rax, [Net_Now]                                      ; load the time
  mov       [rcx+Peer.heard], rax                               ; the player was just heard
  mov       dword [rcx+Peer.used], 1                            ; the place is used
  mov       dword [rcx+Peer.round], NO_ROUND                    ; no map is known there
  ret                                                           ; return to caller

;
; @brief   Calculates the key of a client.
;
; @details It mixes the address and the question of the client with a secret of
;          this game. The host needs to remember nothing until the client shows
;          the key, so false addresses cannot fill the places.
;
; @param   rcx  internet address
; @param   rdx  question of the client
; @retval  rax  key, never 0
;
Make_Key:
.Make_Key_Start:
  mov       r8, [rcx]                                           ; load kind, port and number of the address
  mov       r9, [Net_Secret]                                    ; load the first secret
  mov       r10, [Net_Mixer]                                    ; load the number that mixes
  mov       ecx, KEY_ROUNDS                                     ; load number of rounds
.Make_Key_Next:
  xor       r9, r8                                              ; add the address
  imul      r9, r10                                             ; mix it
  mov       rax, r9                                             ; copy it
  shr       rax, 29                                             ; move the upper bits down
  xor       r9, rax                                             ; mix them
  xor       r9, rdx                                             ; add the question
  imul      r9, r10                                             ; mix it
  mov       rax, r9                                             ; copy it
  shr       rax, 32                                             ; move the upper bits down
  xor       r9, rax                                             ; mix them
  add       r9, [Net_Secret+8]                                  ; add the second secret
  dec       ecx                                                 ; count down
  jnz       .Make_Key_Next                                      ; repeat for the next round
  mov       rax, r9                                             ; load the result
  or        rax, 1                                              ; never 0
  ret                                                           ; return to caller

;
; @brief   Sends the packet in Net_Out.
;
; @details Writes the parts of the start that are always the same.
;
; @param   ecx  kind of the packet
; @param   edx  size
; @param   r8   key
; @param   r9   internet address
; @retval  None
;
Send_Packet:
.Send_Packet_Start:
  mov       dword [Net_Out+Packet.magic], NET_MAGIC             ; store the mark
  mov       [Net_Out+Packet.kind], cl                           ; store the kind
  mov       [Net_Out+Packet.key], r8                            ; store the key
  lea       rcx, [Net_Out]                                      ; load the packet
  mov       r8, r9                                              ; load the receiver
  jmp       PlatformNetSend                                     ; send it

;
; @brief   Sends a packet to a player who takes part.
;
; @details Every packet gets the next number.
;
; @param   ecx  number of the player
; @param   edx  kind of the packet
; @param   r8d  size
; @retval  None
;
global NetPacket
NetPacket:
.NetPacket_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       ebx, ecx                                            ; keep the number
  call      Get_Peer                                            ; get the peer
  inc       dword [rax+Peer.sent]                               ; count the packet
  mov       ecx, [rax+Peer.sent]                                ; load its number
  mov       [Net_Out+Packet.sequence], ecx                      ; store it
  mov       ecx, [rax+Peer.wanted]                              ; load the expected event
  mov       [Net_Out+Packet.ack], ecx                           ; store it
  mov       ecx, [Net_Player]                                   ; load the own number
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  cmove     ecx, ebx                                            ; the host tells clients their number
  mov       [Net_Out+Packet.player], cl                         ; store it
  mov       ecx, [Net_Round]                                    ; load number of the map
  mov       [Net_Out+Packet.round], cl                          ; store it
  mov       ecx, edx                                            ; load the kind
  mov       edx, r8d                                            ; load the size
  mov       r8, [rax+Peer.key]                                  ; load the key
  lea       r9, [rax+Peer.address]                              ; load the receiver
  call      Send_Packet                                         ; send it
.NetPacket_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Sends an event to other players.
;
; @details Fills in the map. When a slow player has too many events waiting,
;          sounds and puffs are left out. When there is no room at all, the
;          player has to go.
;
; @param   rcx  Event
; @param   edx  one bit for each player who gets it
; @retval  None
;
global NetSend
NetSend:
.NetSend_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rsi, rcx                                            ; keep the event
  mov       edi, edx                                            ; keep the bits
  mov       eax, [Net_Round]                                    ; load number of the map
  mov       [rsi+Event.round], al                               ; store it
  xor       ebx, ebx                                            ; start with the first player
.NetSend_Next:
  bt        edi, ebx                                            ; test the bit of the player
  jnc       .NetSend_Skip                                       ; branch if another one is meant
  mov       ecx, ebx                                            ; load the number
  call      Get_Peer                                            ; get the peer
  cmp       dword [rax+Peer.used], 0                            ; test if somebody is there
  je        .NetSend_Skip                                       ; branch if nobody is there
  mov       ecx, [rax+Peer.next]                                ; load number of the event
  mov       edx, ecx                                            ; copy it
  sub       edx, [rax+Peer.first]                               ; calculate how many wait
  cmp       edx, EVENTS                                         ; compare with the room
  jae       .NetSend_Lost                                       ; branch if there is none
  cmp       edx, EVENTS_LAZY                                    ; compare with a long queue
  jb        .NetSend_Store                                      ; branch if it is short
  cmp       byte [rsi+Event.kind], EVENT_SOUND                  ; test for a sound
  je        .NetSend_Skip                                       ; branch if it can be left out
  cmp       byte [rsi+Event.kind], EVENT_EFFECT                 ; test for an effect
  jne       .NetSend_Store                                      ; branch if it is something else
  cmp       word [rsi+Event.number], EFFECTS_LAZY               ; test for a puff or blood
  jb        .NetSend_Skip                                       ; branch if it can be left out
.NetSend_Store:
  inc       dword [rax+Peer.next]                               ; count the event
  and       ecx, EVENTS-1                                       ; calculate its place in the ring
  shl       ecx, 5                                              ; multiply by the size
  lea       rax, [rax+rcx+Peer.events]                          ; calculate the address
  movups    xmm0, [rsi]                                         ; load the first half
  movups    xmm1, [rsi+16]                                      ; load the second half
  movups    [rax], xmm0                                         ; store the first half
  movups    [rax+16], xmm1                                      ; store the second half
  jmp       .NetSend_Skip                                       ; go to the next player
.NetSend_Lost:
  mov       qword [rax+Peer.heard], 0                           ; the next test of the time removes the player
.NetSend_Skip:
  inc       ebx                                                 ; go to the next player
  cmp       ebx, PLAYERS                                        ; compare with the end
  jb        .NetSend_Next                                       ; branch if there are more
.NetSend_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Sends places and events to one player.
;
; @details All events that are not confirmed go out again, at most in
;          EVENT_PACKETS packets.
;
; @param   ecx  number of the player
; @retval  None
;
Send_Data:
.Send_Data_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  push      r13                                                 ; push r13 to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       ebx, ecx                                            ; keep the number
  call      Get_Peer                                            ; get the peer
  mov       rsi, rax                                            ; keep it
  mov       r12d, [rsi+Peer.first]                              ; load the oldest event
  mov       r13d, EVENT_PACKETS                                 ; load most packets
  lea       rcx, [Net_Out+Packet_size]                          ; load place of the players
  call      MatesWrite                                          ; write them
  mov       edi, eax                                            ; keep the size of the start
  mov       eax, [Enemies_Killed]                               ; load number of killed enemies
  mov       [Net_Out+Packet.value], eax                         ; store it
.Send_Data_Packet:
  mov       [Net_Out+Packet.first], r12d                        ; store number of the first event
  xor       ecx, ecx                                            ; no events yet
  lea       rdx, [Net_Out]                                      ; load the packet
  add       rdx, rdi                                            ; calculate place of the events
.Send_Data_Event:
  cmp       r12d, [rsi+Peer.next]                               ; compare with the end
  je        .Send_Data_Send                                     ; branch if all are in
  mov       eax, r12d                                           ; copy the number
  and       eax, EVENTS-1                                       ; calculate the place in the ring
  shl       eax, 5                                              ; multiply by the size
  lea       rax, [rsi+rax+Peer.events]                          ; calculate the address
  movups    xmm0, [rax]                                         ; load the first half
  movups    xmm1, [rax+16]                                      ; load the second half
  movups    [rdx], xmm0                                         ; store the first half
  movups    [rdx+16], xmm1                                      ; store the second half
  add       rdx, Event_size                                     ; go to the next place
  inc       r12d                                                ; go to the next event
  inc       ecx                                                 ; count it
  cmp       ecx, PACKET_EVENTS                                  ; compare with a full packet
  jb        .Send_Data_Event                                    ; branch if there is room
.Send_Data_Send:
  mov       [Net_Out+Packet.count], cl                          ; store number of events
  lea       rax, [Net_Out]                                      ; load the packet
  mov       r8, rdx                                             ; load the end
  sub       r8, rax                                             ; calculate the size
  mov       ecx, ebx                                            ; load the player
  mov       edx, PACKET_DATA                                    ; load the kind
  call      NetPacket                                           ; send it
  cmp       r12d, [rsi+Peer.next]                               ; compare with the end
  je        .Send_Data_Pop_Registers                            ; branch if all are sent
  dec       r13d                                                ; count the packet
  jnz       .Send_Data_Packet                                   ; branch if more are allowed
.Send_Data_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       r13                                                 ; pop r13 from the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Removes a client.
;
; @details Tells the others.
;
; @param   ecx  number of the player
; @retval  None
;
Drop_Peer:
.Drop_Peer_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       ebx, ecx                                            ; keep the number
  call      Get_Peer                                            ; get the peer
  mov       dword [rax+Peer.used], 0                            ; the place is free
  mov       ecx, ebx                                            ; load the number
  call      MateHide                                            ; take the player off the map
  mov       ecx, TEXT_LEFT                                      ; load the text
  mov       edx, ebx                                            ; load the number
  call      EventText                                           ; tell everybody
.Drop_Peer_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Ends the game with others on this side.
;
; @details Says goodbye more than once, because a packet can get lost.
;
; @param   None
; @retval  None
;
global NetClose
NetClose:
.NetClose_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       ebx, PLAYERS*GOODBYES-1                             ; start with the last goodbye
.NetClose_Next:
  mov       ecx, ebx                                            ; copy the count
  and       ecx, PLAYERS-1                                      ; calculate the player
  call      Get_Peer                                            ; get the peer
  cmp       dword [rax+Peer.used], 0                            ; test if somebody is there
  je        .NetClose_Skip                                      ; branch if nobody is there
  mov       ecx, ebx                                            ; copy the count
  and       ecx, PLAYERS-1                                      ; calculate the player
  mov       edx, PACKET_BYE                                     ; load the kind
  mov       r8d, Packet_size                                    ; load the size
  call      NetPacket                                           ; send it
.NetClose_Skip:
  sub       ebx, 1                                              ; count down
  jns       .NetClose_Next                                      ; branch until all are sent
  mov       ebx, PLAYERS-1                                      ; start with the last player
.NetClose_Free:
  mov       ecx, ebx                                            ; load the number
  call      Get_Peer                                            ; get the peer
  mov       dword [rax+Peer.used], 0                            ; the place is free
  mov       ecx, ebx                                            ; load the number
  call      MateHide                                            ; take the player off the map
  sub       ebx, 1                                              ; count down
  jns       .NetClose_Free                                      ; branch until all are gone
  mov       dword [Net_Role], ROLE_ALONE                        ; the player is alone
  mov       dword [Net_Player], 0                               ; and is the first one
  call      PlatformNetClose                                    ; close the way
.NetClose_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Leaves the game with others and goes on alone.
;
; @details The enemies of a client cannot think, so the map starts again.
;
; @param   rcx  message for the player
; @retval  None
;
global NetLeave
NetLeave:
.NetLeave_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the message
  mov       esi, [Net_Role]                                     ; keep the role
  call      NetClose                                            ; close everything
  cmp       esi, ROLE_CLIENT                                    ; test for a client
  jne       .NetLeave_Message                                   ; branch if the map can go on
  call      Start_Fresh                                         ; start the map again
.NetLeave_Message:
  mov       rcx, rbx                                            ; load the message
  call      Show_Message                                        ; show it
.NetLeave_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Starts the map from the beginning.
;
; @details With full health and the first weapons.
;
; @param   None
; @retval  None
;
Start_Fresh:
.Start_Fresh_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  call      HealthStart                                         ; give full health
  call      WeaponStart                                         ; give the first weapons
  call      MapEnter                                            ; start the map
.Start_Fresh_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Shows a message.
;
; @details It uses the line for pickups.
;
; @param   rcx  text that stays in memory
; @retval  None
;
Show_Message:
.Show_Message_Start:
  mov       [Weapon_Message_Text], rcx                          ; store the text
  mov       eax, [Net_Message_Time]                             ; load the time
  mov       [Weapon_Message], eax                               ; show it that long
  ret                                                           ; return to caller

;
; @brief   Splits an address and finds the computer.
;
; @details The port behind a colon is not needed. Without it the port of
;          game.cfg is used.
;
; @param   rcx  text such as 192.168.0.2 or 192.168.0.2:5029, or 0
; @retval  eax  1 if Net_Address is good, else 0
;
Find_Address:
.Find_Address_Start:
  sub       rsp, 40                                             ; reserve shadow space
  mov       rdx, [Game_Config+Config.port]                      ; load the port of game.cfg
  lea       rax, [Net_Port]                                     ; load the usual port
  test      rdx, rdx                                            ; test the port
  cmovz     rdx, rax                                            ; use the usual one if there is none
  lea       r8, [Net_Name]                                      ; load place for the name
  xor       eax, eax                                            ; start with the first letter
  test      rcx, rcx                                            ; test the text
  jz        .Find_Address_Find                                  ; branch if everybody is meant
.Find_Address_Letter:
  movzx     r9d, byte [rcx+rax]                                 ; load a letter
  cmp       r9d, ':'                                            ; test for a colon
  je        .Find_Address_Port                                  ; branch if the port follows
  mov       [r8+rax], r9b                                       ; store the letter
  inc       eax                                                 ; go to the next one
  test      r9d, r9d                                            ; test for the end
  jz        .Find_Address_Name                                  ; branch if the text ends
  cmp       eax, NAME_LETTERS-1                                 ; compare with the room
  jb        .Find_Address_Letter                                ; branch if there is room
  xor       eax, eax                                            ; load result, the text is too long
  jmp       .Find_Address_Return                                ; branch to the end
.Find_Address_Port:
  mov       byte [r8+rax], 0                                    ; end the name
  lea       rdx, [rcx+rax+1]                                    ; load the port
.Find_Address_Name:
  mov       rcx, r8                                             ; load the name
.Find_Address_Find:
  lea       r8, [Net_Address]                                   ; load place for the address
  call      PlatformNetFind                                     ; find the computer
.Find_Address_Return:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Starts a game for others.
;
; @details The map starts from the beginning, as it has more things for a game
;          with others.
;
; @param   rcx  address of this computer that others can reach, or 0 for all
; @retval  None
;
global NetHost
NetHost:
.NetHost_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the address
  call      NetClose                                            ; leave an older game
  mov       rcx, rbx                                            ; load the address
  call      Find_Address                                        ; find it
  test      eax, eax                                            ; test the result
  jz        .NetHost_Fail                                       ; branch if it is wrong
  lea       rcx, [Net_Address]                                  ; load the address
  call      PlatformNetOpen                                     ; listen there
  test      eax, eax                                            ; test the result
  jz        .NetHost_Fail                                       ; branch if the port is in use
  lea       rcx, [Net_Secret]                                   ; load place of the secret
  mov       edx, 16                                             ; load its size
  call      PlatformRandom                                      ; make it
  mov       dword [Net_Role], ROLE_HOST                         ; others can come
  call      Start_Fresh                                         ; start the map
  lea       rcx, [Net_Hosting]                                  ; load the message
  jmp       .NetHost_Show                                       ; branch to the message
.NetHost_Fail:
  lea       rcx, [Net_No_Port]                                  ; load the message
.NetHost_Show:
  call      Show_Message                                        ; show it
.NetHost_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Goes to the game of a host.
;
; @details The own game goes on until the host answers.
;
; @param   rcx  address of the host
; @retval  None
;
global NetJoin
NetJoin:
.NetJoin_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the address
  lea       rcx, [Net_Stopped]                                  ; load a message
  cmp       dword [Net_Role], ROLE_ALONE                        ; test for an older game
  je        .NetJoin_Find                                       ; branch if there is none
  call      NetLeave                                            ; leave it
.NetJoin_Find:
  mov       rcx, rbx                                            ; load the address
  call      Find_Address                                        ; find it
  test      eax, eax                                            ; test the result
  jz        .NetJoin_Fail                                       ; branch if it is wrong
  xor       ecx, ecx                                            ; nobody has to find this player
  call      PlatformNetOpen                                     ; open the way
  test      eax, eax                                            ; test the result
  jz        .NetJoin_Fail                                       ; branch if it does not work
  lea       rcx, [Net_Question]                                 ; load place of the question
  mov       edx, 8                                              ; load its size
  call      PlatformRandom                                      ; make it
  mov       qword [Net_Key], 0                                  ; there is no key yet
  mov       dword [Net_Role], ROLE_KNOCKS                       ; wait for the host
  call      GetTime                                             ; get the time
  addsd     xmm0, [Net_Patience]                                ; add the longest wait
  movsd     [Net_Until], xmm0                                   ; store the end
  lea       rcx, [Net_Knocking]                                 ; load the message
  jmp       .NetJoin_Show                                       ; branch to the message
.NetJoin_Fail:
  lea       rcx, [Net_No_Address]                               ; load the message
.NetJoin_Show:
  call      Show_Message                                        ; show it
.NetJoin_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Asks the host for a place.
;
; @details First for a key, then for the place itself.
;
; @param   None
; @retval  None
;
Knock:
.Knock_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  movsd     xmm0, [Net_Now]                                     ; load the time
  comisd    xmm0, [Net_Until]                                   ; compare with the end
  ja        .Knock_Leave                                        ; branch if nobody answers
  test      dword [Net_Tick], KNOCK_PAUSE-1                     ; test if it is time
  jnz       .Knock_Pop_Registers                                ; branch if it is too early
  mov       rax, [Net_Question]                                 ; load the question
  mov       [Net_Out+Packet.sequence], rax                      ; store it in both halves
  mov       byte [Net_Out+Packet.count], 0                      ; nothing follows
  mov       ecx, PACKET_HELLO                                   ; load the first kind
  mov       edx, HELLO_BYTES                                    ; load its size, more than the answer has
  xor       r8d, r8d                                            ; there is no key
  lea       r9, [Net_Address]                                   ; load the host
  call      Send_Packet                                         ; send it
  mov       r8, [Net_Key]                                       ; load the key
  test      r8, r8                                              ; test it
  jz        .Knock_Pop_Registers                                ; branch if there is none yet
  mov       ecx, PACKET_JOIN                                    ; load the second kind
  mov       edx, Packet_size                                    ; load its size
  lea       r9, [Net_Address]                                   ; load the host
  call      Send_Packet                                         ; send it
  jmp       .Knock_Pop_Registers                                ; branch to the end
.Knock_Leave:
  lea       rcx, [Net_No_Answer]                                ; load the message
  call      NetLeave                                            ; give up
.Knock_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Answers a client who asks for a key.
;
; @details Only a question that is larger than the answer counts, so the host
;          cannot be used to flood somebody else.
;
; @param   esi  size of the packet
; @retval  None
;
Give_Key:
.Give_Key_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  cmp       esi, HELLO_BYTES                                    ; compare the size
  jne       .Give_Key_Pop_Registers                             ; branch if it is wrong
  lea       rcx, [Net_From]                                     ; load the address
  mov       rdx, [Net_In+Packet.sequence]                       ; load the question
  mov       [Net_Out+Packet.sequence], rdx                      ; send it back
  call      Make_Key                                            ; calculate the key
  mov       ecx, PACKET_KEY                                     ; load the kind
  mov       edx, Packet_size                                    ; load the size
  mov       r8, rax                                             ; load the key
  lea       r9, [Net_From]                                      ; load the receiver
  call      Send_Packet                                         ; send it
.Give_Key_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Gives a client a place in the game.
;
; @details The key must fit. A client who starts again from the same address
;          gets the old place.
;
; @param   None
; @retval  None
;
Take_Client:
.Take_Client_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  lea       rcx, [Net_From]                                     ; load the address
  mov       rdx, [Net_In+Packet.sequence]                       ; load the question
  call      Make_Key                                            ; calculate the key
  cmp       rax, [Net_In+Packet.key]                            ; compare the keys
  jne       .Take_Client_Pop_Registers                          ; branch if it is false
  mov       rsi, rax                                            ; keep the key
  xor       edi, edi                                            ; no free place is found
  mov       ebx, PLAYERS-1                                      ; start with the last player
.Take_Client_Next:
  mov       ecx, ebx                                            ; load the number
  call      Get_Peer                                            ; get the peer
  cmp       dword [rax+Peer.used], 0                            ; test if somebody is there
  cmove     edi, ebx                                            ; keep the number if the place is free
  je        .Take_Client_Skip                                   ; branch if nobody is there
  mov       rdx, [Net_From]                                     ; load the address
  cmp       rdx, [rax+Peer.address]                             ; compare it
  jne       .Take_Client_Skip                                   ; branch if it is somebody else
  cmp       rsi, [rax+Peer.key]                                 ; compare the key
  je        .Take_Client_Pop_Registers                          ; branch if the client is in the game already
  mov       ecx, ebx                                            ; load the number
  call      Drop_Peer                                           ; remove the old one
  mov       edi, ebx                                            ; use this place
.Take_Client_Skip:
  dec       ebx                                                 ; go to the next player
  jnz       .Take_Client_Next                                   ; branch until only the host is left
  test      edi, edi                                            ; test the place
  jz        .Take_Client_Full                                   ; branch if there is none
  mov       ecx, edi                                            ; load the number
  call      Get_Peer                                            ; get the peer
  mov       rcx, rax                                            ; load it
  lea       rdx, [Net_From]                                     ; load the address
  mov       r8, rsi                                             ; load the key
  call      Start_Peer                                          ; prepare it
  mov       eax, 1                                              ; load one bit
  mov       ecx, edi                                            ; load the number
  shl       eax, cl                                             ; move it to the player
  mov       ecx, eax                                            ; load the receiver
  mov       edx, 1                                              ; the player starts fresh
  call      EventMap                                            ; tell the map
  mov       ecx, edi                                            ; load number of the player
  mov       eax, 1                                              ; load one bit
  shl       eax, cl                                             ; calculate its bit
  mov       ecx, eax                                            ; load the bit
  call      SwitchesSend                                        ; tell the pressed switches
  mov       ecx, TEXT_JOINED                                    ; load the text
  mov       edx, edi                                            ; load the number
  call      EventText                                           ; tell everybody
  jmp       .Take_Client_Pop_Registers                          ; branch to the end
.Take_Client_Full:
  mov       ecx, PACKET_FULL                                    ; load the kind
  mov       edx, Packet_size                                    ; load the size
  mov       r8, rsi                                             ; load the key
  lea       r9, [Net_From]                                      ; load the receiver
  call      Send_Packet                                         ; send it
.Take_Client_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds out who sent the packet.
;
; @details Address and key must both fit.
;
; @param   None
; @retval  eax  number of the player, or -1
;
Find_Sender:
.Find_Sender_Start:
  lea       rdx, [Net_Peers]                                    ; load the first peer
  xor       eax, eax                                            ; start with the first number
.Find_Sender_Next:
  cmp       dword [rdx+Peer.used], 0                            ; test if somebody is there
  je        .Find_Sender_Skip                                   ; branch if nobody is there
  mov       rcx, [rdx+Peer.key]                                 ; load the key
  cmp       rcx, [Net_In+Packet.key]                            ; compare it
  jne       .Find_Sender_Skip                                   ; branch if it is another one
  mov       rcx, [rdx+Peer.address]                             ; load the address
  cmp       rcx, [Net_From]                                     ; compare it
  je        .Find_Sender_Return                                 ; branch if it is found
.Find_Sender_Skip:
  add       rdx, Peer_size                                      ; go to the next peer
  inc       eax                                                 ; go to the next number
  cmp       eax, PLAYERS                                        ; compare with the end
  jb        .Find_Sender_Next                                   ; branch if there are more
  mov       eax, -1                                             ; load result, nobody
.Find_Sender_Return:
  ret                                                           ; return to caller

;
; @brief   Reads places and events of a player.
;
; @details The size must fit exactly. Places count only if the packet is newer
;          than the last one. An event counts if it is the next one.
;
; @param   ecx  number of the player
; @param   edx  size of the packet
; @retval  None
;
Read_Data:
.Read_Data_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  push      r13                                                 ; push r13 to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       ebx, ecx                                            ; keep the number
  mov       eax, State_size                                     ; load size of one player
  mov       ecx, PLAYERS*State_size                             ; load size of all players
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  cmovne    eax, ecx                                            ; clients get all players
  lea       edi, [rax+Packet_size]                              ; calculate place of the events
  movzx     r12d, byte [Net_In+Packet.count]                    ; load number of events
  cmp       r12d, PACKET_EVENTS                                 ; compare with the most
  ja        .Read_Data_Pop_Registers                            ; branch if there are too many
  mov       eax, r12d                                           ; copy the number
  shl       eax, 5                                              ; multiply by the size
  add       eax, edi                                            ; calculate the whole size
  cmp       eax, edx                                            ; compare it
  jne       .Read_Data_Pop_Registers                            ; branch if the packet is broken
  mov       ecx, ebx                                            ; load the number
  call      Get_Peer                                            ; get the peer
  mov       rsi, rax                                            ; keep it
.Read_Data_Confirm:
  mov       eax, [Net_In+Packet.ack]                            ; load the event that is expected there
  mov       ecx, eax                                            ; copy it
  sub       ecx, [rsi+Peer.first]                               ; calculate how many arrived
  mov       edx, [rsi+Peer.next]                                ; load the end of the queue
  sub       edx, [rsi+Peer.first]                               ; calculate how many wait
  cmp       ecx, edx                                            ; compare them
  ja        .Read_Data_Places                                   ; branch if it is old or false
  mov       [rsi+Peer.first], eax                               ; forget what arrived
.Read_Data_Places:
  mov       eax, [Net_In+Packet.sequence]                       ; load number of the packet
  mov       ecx, eax                                            ; copy it
  sub       ecx, [rsi+Peer.seen]                                ; compare with the newest one
  jle       .Read_Data_Events                                   ; branch if it is late
  mov       [rsi+Peer.seen], eax                                ; store the number
  movzx     ecx, byte [Net_In+Packet.round]                     ; load number of the map
  mov       [rsi+Peer.round], ecx                               ; store it
  mov       edx, ecx                                            ; load it
  mov       ecx, ebx                                            ; load the player
  lea       r8, [Net_In+Packet_size]                            ; load the players
  call      MatesRead                                           ; read them
.Read_Data_Events:
  lea       rax, [Net_In]                                       ; load the packet
  add       rdi, rax                                            ; calculate address of the events
  mov       r13d, [Net_In+Packet.first]                         ; load number of the first one
.Read_Data_Next:
  sub       r12d, 1                                             ; count down
  js        .Read_Data_Pop_Registers                            ; branch if all are done
  mov       eax, r13d                                           ; copy the number
  inc       r13d                                                ; go to the next one
  mov       rcx, rdi                                            ; load the event
  add       rdi, Event_size                                     ; go to the next one
  cmp       eax, [rsi+Peer.wanted]                              ; compare with the expected one
  jne       .Read_Data_Next                                     ; branch if it is known, or one is missing
  inc       dword [rsi+Peer.wanted]                             ; expect the next one
  mov       edx, ebx                                            ; load the player
  call      EventRun                                            ; do what it says
  cmp       dword [rsi+Peer.used], 0                            ; test if the player is still there
  jne       .Read_Data_Next                                     ; branch if so
.Read_Data_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       r13                                                 ; pop r13 from the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads a packet of a player who takes part.
;
; @details Copies of enemies and sectors come only from the host, and only for
;          the map that is played now.
;
; @param   ecx  number of the player
; @param   edx  size of the packet
; @retval  None
;
Read_Player:
.Read_Player_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       ebx, ecx                                            ; keep the number
  mov       esi, edx                                            ; keep the size
  call      Get_Peer                                            ; get the peer
  mov       rcx, [Net_Now]                                      ; load the time
  mov       [rax+Peer.heard], rcx                               ; the player was just heard
  movzx     ecx, byte [Net_In+Packet.kind]                      ; load the kind
  cmp       ecx, PACKET_BYE                                     ; test for a goodbye
  jb        .Read_Player_Pop_Registers                          ; branch if it is an old question
  je        .Read_Player_Bye                                    ; branch if it is one
  cmp       ecx, PACKET_DATA                                    ; test for places and events
  je        .Read_Player_Data                                   ; branch if it is
  cmp       dword [Net_Role], ROLE_CLIENT                       ; test for a client
  jne       .Read_Player_Pop_Registers                          ; branch if it is the host
  movzx     edx, byte [Net_In+Packet.round]                     ; load number of the map
  cmp       edx, [Net_Round]                                    ; compare it
  jne       .Read_Player_Pop_Registers                          ; branch if it is another map
  mov       edx, [Net_In+Packet.sequence]                       ; load number of the packet
  mov       r8d, edx                                            ; copy it
  sub       r8d, [rax+Peer.seen]                                ; compare with the newest one
  jle       .Read_Player_Pop_Registers                          ; branch if it is late
  mov       [rax+Peer.seen], edx                                ; store the number
  mov       edx, esi                                            ; load the size
  lea       r8, [Net_In+Packet_size]                            ; load the copies
  movzx     r9d, byte [Net_In+Packet.count]                     ; load their number
  call      CopiesRead                                          ; read them
  jmp       .Read_Player_Pop_Registers                          ; branch to the end
.Read_Player_Data:
  mov       ecx, ebx                                            ; load the player
  mov       edx, esi                                            ; load the size
  call      Read_Data                                           ; read it
  jmp       .Read_Player_Pop_Registers                          ; branch to the end
.Read_Player_Bye:
  cmp       dword [Net_Role], ROLE_CLIENT                       ; test for a client
  je        .Read_Player_Alone                                  ; branch if the host is gone
  mov       ecx, ebx                                            ; load the player
  call      Drop_Peer                                           ; remove the player
  jmp       .Read_Player_Pop_Registers                          ; branch to the end
.Read_Player_Alone:
  lea       rcx, [Net_Host_Left]                                ; load the message
  call      NetLeave                                            ; go on alone
.Read_Player_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads the answer of a host.
;
; @details Only the host knows the question, and only the right key counts.
;          The first packet with places starts the game with others.
;
; @param   None
; @retval  eax  1 if the packet has to be read again as one of a player, else 0
;
Read_Answer:
.Read_Answer_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  mov       rax, [Net_From]                                     ; load the address
  cmp       rax, [Net_Address]                                  ; compare it with the host
  jne       .Read_Answer_Done                                   ; branch if it is somebody else
  movzx     ecx, byte [Net_In+Packet.kind]                      ; load the kind
  mov       rdx, [Net_In+Packet.key]                            ; load the key
  cmp       ecx, PACKET_KEY                                     ; test for a key
  jne       .Read_Answer_Key                                    ; branch if it is something else
  mov       rax, [Net_In+Packet.sequence]                       ; load the question
  cmp       rax, [Net_Question]                                 ; compare it
  jne       .Read_Answer_Done                                   ; branch if it is false
  mov       [Net_Key], rdx                                      ; keep the key
  jmp       .Read_Answer_Done                                   ; branch to the end
.Read_Answer_Key:
  test      rdx, rdx                                            ; test the key
  jz        .Read_Answer_Done                                   ; branch if there is none
  cmp       rdx, [Net_Key]                                      ; compare it
  jne       .Read_Answer_Done                                   ; branch if it is false
  cmp       ecx, PACKET_FULL                                    ; test for a full game
  je        .Read_Answer_Full                                   ; branch if there is no place
  cmp       ecx, PACKET_DATA                                    ; test for the start of the game
  jne       .Read_Answer_Done                                   ; branch if it is something else
  movzx     eax, byte [Net_In+Packet.player]                    ; load the own number
  lea       ecx, [rax-1]                                        ; clients start at 1
  cmp       ecx, PLAYERS-1                                      ; compare with the most
  jae       .Read_Answer_Done                                   ; branch if it is false
  mov       [Net_Player], eax                                   ; store it
  mov       dword [Net_Role], ROLE_CLIENT                       ; play in the game of the host
  mov       dword [Net_Round], NO_ROUND                         ; no map is known yet
  lea       rcx, [Net_Peers]                                    ; load place of the host
  mov       r8, rdx                                             ; load the key
  lea       rdx, [Net_Address]                                  ; load the address
  call      Start_Peer                                          ; prepare it
  mov       eax, 1                                              ; load result, read it again
  jmp       .Read_Answer_Pop_Registers                          ; branch to the end
.Read_Answer_Full:
  lea       rcx, [Net_Is_Full]                                  ; load the message
  call      NetLeave                                            ; give up
.Read_Answer_Done:
  xor       eax, eax                                            ; load result, done
.Read_Answer_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Reads one packet.
;
; @details Anything without the mark of this version is ignored.
;
; @param   ecx  size of the packet
; @retval  None
;
Read_Packet:
.Read_Packet_Push_Registers:
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       esi, ecx                                            ; keep the size
  cmp       esi, Packet_size                                    ; compare with the smallest packet
  jb        .Read_Packet_Pop_Registers                          ; branch if it is broken
  cmp       dword [Net_In+Packet.magic], NET_MAGIC              ; compare the mark
  jne       .Read_Packet_Pop_Registers                          ; branch if it is something else
  mov       eax, [Net_Role]                                     ; load the role
  cmp       eax, ROLE_HOST                                      ; test for the host
  je        .Read_Packet_Host                                   ; branch if it is
  ja        .Read_Packet_Player                                 ; branch if it is a client
  call      Read_Answer                                         ; read the answer of the host
  test      eax, eax                                            ; test the result
  jz        .Read_Packet_Pop_Registers                          ; branch if it is done
  jmp       .Read_Packet_Player                                 ; branch to the first packet of the game
.Read_Packet_Host:
  movzx     ecx, byte [Net_In+Packet.kind]                      ; load the kind
  cmp       ecx, PACKET_HELLO                                   ; test for a question
  je        .Read_Packet_Hello                                  ; branch if it is one
  cmp       ecx, PACKET_JOIN                                    ; test for a key
  jne       .Read_Packet_Player                                 ; branch if it is something else
  call      Take_Client                                         ; give the client a place
  jmp       .Read_Packet_Pop_Registers                          ; branch to the end
.Read_Packet_Hello:
  call      Give_Key                                            ; answer it
  jmp       .Read_Packet_Pop_Registers                          ; branch to the end
.Read_Packet_Player:
  call      Find_Sender                                         ; find the player
  test      eax, eax                                            ; test the number
  js        .Read_Packet_Pop_Registers                          ; branch if it is nobody
  mov       ecx, eax                                            ; load the number
  mov       edx, esi                                            ; load the size
  call      Read_Player                                         ; read the packet
.Read_Packet_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  ret                                                           ; return to caller

;
; @brief   Sends everything to everybody who takes part.
;
; @details Removes players who were not heard for a long time. A client who has
;          not loaded the map yet gets no copies.
;
; @param   None
; @retval  None
;
Send_All:
.Send_All_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  xor       ebx, ebx                                            ; start with the first player
.Send_All_Next:
  mov       ecx, ebx                                            ; load the number
  call      Get_Peer                                            ; get the peer
  cmp       dword [rax+Peer.used], 0                            ; test if somebody is there
  je        .Send_All_Skip                                      ; branch if nobody is there
  movsd     xmm0, [Net_Now]                                     ; load the time
  subsd     xmm0, [rax+Peer.heard]                              ; calculate how long it is quiet
  comisd    xmm0, [Net_Silence]                                 ; compare with the longest time
  ja        .Send_All_Lost                                      ; branch if the player is gone
  mov       ecx, ebx                                            ; load the number
  call      Send_Data                                           ; send places and events
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  jne       .Send_All_Skip                                      ; branch if it is a client
  mov       ecx, ebx                                            ; load the number
  call      Get_Peer                                            ; get the peer
  mov       ecx, [rax+Peer.round]                               ; load the map that is played there
  cmp       ecx, [Net_Round]                                    ; compare it
  jne       .Send_All_Skip                                      ; branch if it is not loaded yet
  mov       ecx, ebx                                            ; load the number
  call      CopiesSend                                          ; send enemies and sectors
  jmp       .Send_All_Skip                                      ; go to the next player
.Send_All_Lost:
  cmp       dword [Net_Role], ROLE_HOST                         ; test for the host
  jne       .Send_All_Alone                                     ; branch if it is a client
  mov       ecx, ebx                                            ; load the number
  call      Drop_Peer                                           ; remove the player
  jmp       .Send_All_Skip                                      ; go to the next player
.Send_All_Alone:
  lea       rcx, [Net_Broken]                                   ; load the message
  call      NetLeave                                            ; go on alone
  jmp       .Send_All_Pop_Registers                             ; branch to the end
.Send_All_Skip:
  inc       ebx                                                 ; go to the next player
  cmp       ebx, PLAYERS                                        ; compare with the end
  jb        .Send_All_Next                                      ; branch if there are more
.Send_All_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads what arrived and sends what is new.
;
; @details Runs in every frame, also behind the menu. It sends 30 times per
;          second at any speed of the game.
;
; @param   None
; @retval  None
;
global NetUpdate
NetUpdate:
.NetUpdate_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  cmp       dword [Net_Role], ROLE_ALONE                        ; test for a game with others
  je        .NetUpdate_Pop_Registers                            ; branch if there is none
  call      GetTime                                             ; get the time
  movsd     [Net_Now], xmm0                                     ; store it
  mov       ebx, MOST_PACKETS                                   ; load most packets in one frame
.NetUpdate_Next:
  lea       rcx, [Net_In]                                       ; load place for the packet
  mov       edx, PACKET_BYTES                                   ; load its size
  lea       r8, [Net_From]                                      ; load place for the sender
  call      PlatformNetReceive                                  ; take a packet
  test      eax, eax                                            ; test the size
  js        .NetUpdate_Send                                     ; branch if none waits
  mov       ecx, eax                                            ; load the size
  call      Read_Packet                                         ; read it
  cmp       dword [Net_Role], ROLE_ALONE                        ; test if the game goes on
  je        .NetUpdate_Pop_Registers                            ; branch if it ended
  dec       ebx                                                 ; count the packet
  jnz       .NetUpdate_Next                                     ; repeat for the next one
.NetUpdate_Send:
  movsd     xmm0, [Net_Now]                                     ; load the time
  comisd    xmm0, [Net_Next]                                    ; compare with the next time to send
  jb        .NetUpdate_Pop_Registers                            ; branch if it is too early
  addsd     xmm0, [Net_Pause]                                   ; add the time between
  movsd     [Net_Next], xmm0                                    ; store the next time
  inc       dword [Net_Tick]                                    ; count it
  cmp       dword [Net_Role], ROLE_KNOCKS                       ; test for a player who waits
  je        .NetUpdate_Knock                                    ; branch if so
  call      Send_All                                            ; send everything
  jmp       .NetUpdate_Pop_Registers                            ; branch to the end
.NetUpdate_Knock:
  call      Knock                                               ; ask again
.NetUpdate_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Counts the players.
;
; @details The host knows everybody, a client counts who is on the map.
;
; @param   None
; @retval  eax  number of players with this one
;
global NetCount
NetCount:
.NetCount_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       esi, 1                                              ; count this player
  mov       ebx, PLAYERS-1                                      ; start with the last player
.NetCount_Next:
  mov       ecx, ebx                                            ; load the number
  call      MateThere                                           ; test the player
  add       esi, eax                                            ; count the player
  sub       ebx, 1                                              ; count down
  jns       .NetCount_Next                                      ; branch until all are done
  mov       eax, esi                                            ; load the result
.NetCount_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

global Net_Stopped                                              ; accessible to other modules

  align     8                                                   ; numbers need multiples of 8
Net_Patience:
  dq        10.0                                                ; seconds to wait for a host
Net_Silence:
  dq        15.0                                                ; seconds without a packet until a player is gone
Net_Pause:
  dq        0.0333333                                           ; seconds between two packets
Net_Mixer:
  dq        0x9E3779B97F4A7C15                                  ; odd number that mixes bits
Net_Message_Time:
  dd        5.0                                                 ; seconds that a message is shown
Net_Port:
  db        "5029", 0                                           ; usual port
Net_Hosting:
  db        "Others can join now", 0                            ; message for the player
Net_No_Port:
  db        "This port is in use", 0                            ; message for the player
Net_Knocking:
  db        "Looking for the host", 0                           ; message for the player
Net_No_Address:
  db        "This address does not exist", 0                    ; message for the player
Net_No_Answer:
  db        "No answer from the host", 0                        ; message for the player
Net_Is_Full:
  db        "The game is full", 0                               ; message for the player
Net_Host_Left:
  db        "The host ended the game", 0                        ; message for the player
Net_Broken:
  db        "The host does not answer any more", 0              ; message for the player
Net_Stopped:
  db        "You play alone now", 0                             ; message for the player

;
; Variables.
; The .bss section is used for data that starts as zero.
;
section .bss                                                    ; section of variables

global Net_Out                                                  ; accessible to other modules
global Net_Player                                               ; accessible to other modules
global Net_Role                                                 ; accessible to other modules
global Net_Round                                                ; accessible to other modules
global Net_Tick                                                 ; accessible to other modules

  alignb    16                                                  ; packets are copied 16 bytes at once
Net_Out:
  resb      PACKET_BYTES                                        ; packet that is written
Net_In:
  resb      PACKET_BYTES                                        ; packet that was read
Net_Address:
  resb      16                                                  ; address of the host, or the one to listen at
Net_From:
  resb      16                                                  ; sender of the packet
Net_Secret:
  resq      2                                                   ; secret of this game
Net_Question:
  resq      1                                                   ; random number of this client
Net_Key:
  resq      1                                                   ; key of this client
Net_Now:
  resq      1                                                   ; time of this frame
Net_Next:
  resq      1                                                   ; time of the next packets
Net_Until:
  resq      1                                                   ; time to give up
Net_Role:
  resd      1                                                   ; ROLE_ number
Net_Player:
  resd      1                                                   ; number of this player, 0 is the host
Net_Round:
  resd      1                                                   ; number of the map in this game
Net_Tick:
  resd      1                                                   ; number of times that packets were sent
Net_Name:
  resb      NAME_LETTERS                                        ; name of a computer
  alignb    16                                                  ; events are copied 16 bytes at once
Net_Peers:
  resb      PLAYERS*Peer_size                                   ; everybody on the other side
