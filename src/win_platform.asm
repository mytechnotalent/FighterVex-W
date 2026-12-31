;
; FILE: win_platform.asm
;
; DESCRIPTION:
; FighterVex Windows Part. Everything that only Windows has: the fast graphics card
; the icons of the window and the taskbar, and packets to other computers. No other file
; of the engine calls Windows. It also tells if a debugger is watching the program.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 31, 2026
;

default rel                                                     ; addresses are relative to rip

export NvOptimusEnablement
export AmdPowerXpressRequestHighPerformance
extern bind
extern closesocket
extern freeaddrinfo
extern getaddrinfo
extern GetModuleHandleA
extern GetSystemMetrics
extern ioctlsocket
extern LoadImageA
extern recvfrom
extern SendMessageA
extern sendto
extern socket
extern SystemFunction036
extern WSAGetLastError
extern WSAStartup

IMAGE_ICON                    equ 1                             ; picture type of an icon
SM_CXICON                     equ 11                            ; width of a large icon
SM_CYICON                     equ 12                            ; height of a large icon
SM_CXSMICON                   equ 49                            ; width of a small icon
SM_CYSMICON                   equ 50                            ; height of a small icon
WM_SETICON                    equ 0x80                          ; message that sets an icon
ICON_SMALL                    equ 0                             ; icon in the title of the window
ICON_BIG                      equ 1                             ; icon in the taskbar
AF_INET                       equ 2                             ; usual addresses of the internet
SOCK_DGRAM                    equ 2                             ; single packets
IPPROTO_UDP                   equ 17                            ; UDP
FIONBIO                       equ 0x8004667E                    ; command that switches waiting
WSAEWOULDBLOCK                equ 10035                         ; error: no packet waits
NETWORK_VERSION               equ 0x0202                        ; version 2.2
NETWORK_DATA                  equ 512                           ; room for the answer of Windows
ADDRESS_BYTES                 equ 16                            ; size of an address
INFO_ADDRESS                  equ 32                            ; place of the address in a found entry
PEB_OFFSET                    equ 0x60                          ; place of the process block in gs
BEING_DEBUGGED                equ 0x02                          ; place of the debugger flag in the block

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Loads the icon of the exe at one size.
;
; @details The size comes from two system metrics.
;
; @param   ecx  system metric of the width
; @param   edx  system metric of the height
; @retval  rax  icon handle, or 0 if there is none
;
Load_Icon:
.height                       equ 32                            ; place of argument 5, the height
.colors                       equ 40                            ; place of argument 6
.Load_Icon_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 56                                             ; reserve space on the stack
  mov       ebx, edx                                            ; keep metric of the height
.Load_Icon_Size:
  call      GetSystemMetrics                                    ; get the width
  mov       esi, eax                                            ; keep the width
  mov       ecx, ebx                                            ; load metric of the height
  call      GetSystemMetrics                                    ; get the height
  mov       ebx, eax                                            ; keep the height
.Load_Icon_Load:
  xor       ecx, ecx                                            ; load zero for this program
  call      GetModuleHandleA                                    ; get the program
  mov       rcx, rax                                            ; load the program
  lea       rdx, [Platform_Icon]                                ; load name of the icon
  mov       r8d, IMAGE_ICON                                     ; load picture type
  mov       r9d, esi                                            ; load the width
  mov       [rsp+.height], ebx                                  ; store the height as argument 5
  mov       dword [rsp+.colors], 0                              ; store normal colors as argument 6
  call      LoadImageA                                          ; load the icon
.Load_Icon_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Gives the window its icons.
;
; @details Windows takes the large one for the taskbar and the small one for
;          the title of the window.
;
; @param   rcx  window handle
; @retval  None
;
global PlatformSetIcons
PlatformSetIcons:
.PlatformSetIcons_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the window
.PlatformSetIcons_Big:
  mov       ecx, SM_CXICON                                      ; load metric of the large width
  mov       edx, SM_CYICON                                      ; load metric of the large height
  call      Load_Icon                                           ; load the large icon
  test      rax, rax                                            ; test the icon
  jz        .PlatformSetIcons_Small                             ; branch if there is none
  mov       rcx, rbx                                            ; load the window
  mov       edx, WM_SETICON                                     ; load the message
  mov       r8d, ICON_BIG                                       ; load place of the icon
  mov       r9, rax                                             ; load the icon
  call      SendMessageA                                        ; set the taskbar icon
.PlatformSetIcons_Small:
  mov       ecx, SM_CXSMICON                                    ; load metric of the small width
  mov       edx, SM_CYSMICON                                    ; load metric of the small height
  call      Load_Icon                                           ; load the small icon
  test      rax, rax                                            ; test the icon
  jz        .PlatformSetIcons_Pop_Registers                     ; branch if there is none
  mov       rcx, rbx                                            ; load the window
  mov       edx, WM_SETICON                                     ; load the message
  mov       r8d, ICON_SMALL                                     ; load place of the icon
  mov       r9, rax                                             ; load the icon
  call      SendMessageA                                        ; set the window icon
.PlatformSetIcons_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Starts the network of Windows once.
;
; @details Windows ends it together with the program.
;
; @param   None
; @retval  eax  1 if it runs, else 0
;
Start_Network:
.Start_Network_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  mov       eax, [Platform_Started]                             ; load the sign
  test      eax, eax                                            ; test it
  jnz       .Start_Network_Pop_Registers                        ; branch if it runs
  mov       ecx, NETWORK_VERSION                                ; load the version
  lea       rdx, [Platform_Data]                                ; load place for its answer
  call      WSAStartup                                          ; start it
  test      eax, eax                                            ; test the result
  sete      al                                                  ; set 1 if there is no error
  movzx     eax, al                                             ; extend the sign
  mov       [Platform_Started], eax                             ; store it
.Start_Network_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Finds the address of a computer.
;
; @details Without a name it is the address that listens to everybody.
;
; @param   rcx  name or number of the computer, or 0
; @param   rdx  port as text
; @param   r8   place for the address, 16 bytes
; @retval  eax  1 if it is found, else 0
;
global PlatformNetFind
PlatformNetFind:
.result                       equ 32                            ; place of the list
.PlatformNetFind_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 48                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the name
  mov       rsi, rdx                                            ; keep the port
  mov       rdi, r8                                             ; keep the place
  call      Start_Network                                       ; start the network
  test      eax, eax                                            ; test the result
  jz        .PlatformNetFind_Pop_Registers                      ; branch if there is none
  mov       rcx, rbx                                            ; load the name
  mov       rdx, rsi                                            ; load the port
  lea       r8, [Platform_Wish]                                 ; load what is wanted
  lea       r9, [rsp+.result]                                   ; load place of the list
  call      getaddrinfo                                         ; find the address
  test      eax, eax                                            ; test the result
  mov       eax, 0                                              ; load result, not found
  jnz       .PlatformNetFind_Pop_Registers                      ; branch if there is none
  mov       rcx, [rsp+.result]                                  ; load the first address
  mov       rax, [rcx+INFO_ADDRESS]                             ; load where it is
  movups    xmm0, [rax]                                         ; load it
  movups    [rdi], xmm0                                         ; store it
  call      freeaddrinfo                                        ; release the list
  mov       eax, 1                                              ; load result, found
.PlatformNetFind_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Opens the way to other computers.
;
; @details Packets are never waited for.
;
; @param   rcx  address to listen at, or 0 for a player who joins
; @retval  eax  1 if it is open, else 0
;
global PlatformNetOpen
PlatformNetOpen:
.PlatformNetOpen_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the address
  mov       ecx, AF_INET                                        ; load the usual addresses
  mov       edx, SOCK_DGRAM                                     ; load single packets
  mov       r8d, IPPROTO_UDP                                    ; load UDP
  call      socket                                              ; open it
  cmp       rax, -1                                             ; test the result
  je        .PlatformNetOpen_Fail                               ; branch if there is none
  mov       [Platform_Socket], rax                              ; store it
  mov       dword [Platform_Mode], 1                            ; load mode without waiting
  mov       rcx, rax                                            ; load the socket
  mov       edx, FIONBIO                                        ; load the command
  lea       r8, [Platform_Mode]                                 ; load address of the mode
  call      ioctlsocket                                         ; use it
  mov       eax, 1                                              ; load result, open
  test      rbx, rbx                                            ; test the address
  jz        .PlatformNetOpen_Pop_Registers                      ; branch if nobody has to find this player
  mov       rcx, [Platform_Socket]                              ; load the socket
  mov       rdx, rbx                                            ; load the address
  mov       r8d, ADDRESS_BYTES                                  ; load its size
  call      bind                                                ; listen there
  test      eax, eax                                            ; test the result
  mov       eax, 1                                              ; load result, open
  jz        .PlatformNetOpen_Pop_Registers                      ; branch if it works
  call      PlatformNetClose                                    ; close it, the port is in use
.PlatformNetOpen_Fail:
  xor       eax, eax                                            ; load result, not open
.PlatformNetOpen_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Closes the way to other computers.
;
; @details Does nothing if it is closed.
;
; @param   None
; @retval  None
;
global PlatformNetClose
PlatformNetClose:
.PlatformNetClose_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  mov       rcx, [Platform_Socket]                              ; load the socket
  test      rcx, rcx                                            ; test it
  jz        .PlatformNetClose_Pop_Registers                     ; branch if it is closed
  mov       qword [Platform_Socket], 0                          ; forget it
  call      closesocket                                         ; close it
.PlatformNetClose_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Sends one packet.
;
; @details A packet can get lost, so nobody asks for the result.
;
; @param   rcx  address of the bytes
; @param   edx  number of bytes
; @param   r8   address of the receiver
; @retval  None
;
global PlatformNetSend
PlatformNetSend:
.to                           equ 32                            ; place of argument 5, the receiver
.size                         equ 40                            ; place of argument 6, size of its address
.PlatformNetSend_Push_Registers:
  sub       rsp, 56                                             ; reserve space on the stack
  mov       [rsp+.to], r8                                       ; store the receiver
  mov       dword [rsp+.size], ADDRESS_BYTES                    ; store the size
  mov       r8d, edx                                            ; load number of bytes
  mov       rdx, rcx                                            ; load the bytes
  mov       rcx, [Platform_Socket]                              ; load the socket
  xor       r9d, r9d                                            ; load no special wishes
  call      sendto                                              ; send it
.PlatformNetSend_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Takes one packet.
;
; @details Windows also reports here that a computer cannot be reached. That
;          counts as an empty packet, more can wait behind it.
;
; @param   rcx  place for the bytes
; @param   edx  size of the place
; @param   r8   place for the address of the sender
; @retval  eax  number of bytes, 0 for a broken packet, -1 if none waits
;
global PlatformNetReceive
PlatformNetReceive:
.from                         equ 32                            ; place of argument 5, the sender
.size                         equ 40                            ; place of argument 6, address of the size
.PlatformNetReceive_Push_Registers:
  sub       rsp, 56                                             ; reserve space on the stack
  mov       [rsp+.from], r8                                     ; store place of the sender
  mov       dword [Platform_Size], ADDRESS_BYTES                ; store the size
  lea       rax, [Platform_Size]                                ; load address of the size
  mov       [rsp+.size], rax                                    ; store it
  mov       r8d, edx                                            ; load size of the place
  mov       rdx, rcx                                            ; load the place
  mov       rcx, [Platform_Socket]                              ; load the socket
  xor       r9d, r9d                                            ; load no special wishes
  call      recvfrom                                            ; take a packet
  test      eax, eax                                            ; test the result
  jns       .PlatformNetReceive_Pop_Registers                   ; branch if there is one
  call      WSAGetLastError                                     ; get the reason
  cmp       eax, WSAEWOULDBLOCK                                 ; compare with an empty queue
  mov       eax, -1                                             ; load result, none
  je        .PlatformNetReceive_Pop_Registers                   ; branch if none waits
  xor       eax, eax                                            ; load result, a broken packet
.PlatformNetReceive_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Makes random bytes that nobody can guess.
;
; @details Windows collects them for secrets.
;
; @param   rcx  place for the bytes
; @param   edx  number of bytes
; @retval  None
;
global PlatformRandom
PlatformRandom:
.PlatformRandom_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  call      SystemFunction036                                   ; fill the place
.PlatformRandom_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Tells if a debugger is watching this program.
;
; @details Reads the flag that Windows keeps in the process block, without an
;          import that a debugger could hook.
;
; @param   None
; @retval  eax  1 if a debugger watches, else 0
;
global PlatformDebugger
PlatformDebugger:
.PlatformDebugger_Read:
  mov       rax, [gs:PEB_OFFSET]                                ; load the process block
  movzx     eax, byte [rax+BEING_DEBUGGED]                      ; load the debugger flag
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Platform_Icon:
  db        "GLFW_ICON", 0                                      ; name in icon.rc
  align     8                                                   ; addresses need multiples of 8
Platform_Wish:
  dd        1, AF_INET, SOCK_DGRAM, IPPROTO_UDP                 ; wanted kind of address, 1 for one that listens
  dq        0, 0, 0, 0                                          ; nothing else is wanted

;
; Data.
; The .data section holds data that starts with a value.
;
section .data                                                   ; data section

; The drivers of laptops with two graphics cards look for these names in the
; exe, and start it on the fast card if the number is 1.
global NvOptimusEnablement
global AmdPowerXpressRequestHighPerformance
  align     4                                                   ; numbers need multiples of 4
NvOptimusEnablement:
  dd        1                                                   ; 1 for the NVIDIA card
AmdPowerXpressRequestHighPerformance:
  dd        1                                                   ; 1 for the AMD card

;
; Variables.
; The .bss section is used for data that starts as zero.
;
section .bss                                                    ; section of variables

  alignb    8                                                   ; addresses need multiples of 8
Platform_Data:
  resb      NETWORK_DATA                                        ; answer of Windows
Platform_Socket:
  resq      1                                                   ; way to other computers, or 0
Platform_Mode:
  resd      1                                                   ; mode without waiting
Platform_Size:
  resd      1                                                   ; size of an address
Platform_Started:
  resd      1                                                   ; 1 if the network runs
