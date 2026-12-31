;
; FILE: keys.asm
;
; DESCRIPTION:
; FighterVex Keys. Holds the keys of the player. Where they lie and which door
; needs one is decided in Ultimate Doom Builder.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern MoverCard
extern SoundPlay
extern Weapon_Message
extern Weapon_Message_Text

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Gives a key to the player.
;
; @details A key that the player has already stays where it is.
;
; @param   rcx  Pickup
; @retval  rax  name of the sound, or 0
;
global KeysGive
KeysGive:
.KeysGive_Start:
  xor       eax, eax                                            ; there is no sound yet
  mov       edx, [rcx+Pickup.amount]                            ; load the key
  test      [Keys_Owned], edx                                   ; compare with the own keys
  jnz       .KeysGive_Return                                    ; branch if the player has it
  or        [Keys_Owned], edx                                   ; take it
  mov       rax, [rcx+Pickup.title]                             ; load its name
  mov       [Weapon_Message_Text], rax                          ; show it
  mov       eax, [Keys_Time]                                    ; load time of the message
  mov       [Weapon_Message], eax                               ; show it so long
  mov       rax, "DSITEMUP"                                     ; load sound of an item
.KeysGive_Return:
  ret                                                           ; return to caller

;
; @brief   Tests if the player may use a line.
;
; @details Without the right key it says which one is missing.
;
; @param   rcx  MapLine
; @retval  eax  1 if the player may, else 0
;
global KeysMay
KeysMay:
.KeysMay_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  call      MoverCard                                           ; get the key that it needs
  mov       ecx, eax                                            ; load the key
  mov       eax, 1                                              ; the player may use it
  test      ecx, ecx                                            ; test for a key
  jz        .KeysMay_Pop_Registers                              ; branch if it needs none
  test      [Keys_Owned], ecx                                   ; compare with the own keys
  jnz       .KeysMay_Pop_Registers                              ; branch if the player has it
  lea       rax, [Keys_Blue]                                    ; load the message for blue
  lea       rdx, [Keys_Yellow]                                  ; load the message for yellow
  cmp       ecx, CARD_YELLOW                                    ; compare with yellow
  cmove     rax, rdx                                            ; use it for yellow
  lea       rdx, [Keys_Red]                                     ; load the message for red
  cmp       ecx, CARD_RED                                       ; compare with red
  cmove     rax, rdx                                            ; use it for red
  mov       [Weapon_Message_Text], rax                          ; show it
  mov       eax, [Keys_Time]                                    ; load time of the message
  mov       [Weapon_Message], eax                               ; show it so long
  mov       rcx, "DSOOF"                                        ; load sound of a locked door
  call      SoundPlay                                           ; play it
  xor       eax, eax                                            ; the player may not use it
.KeysMay_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Keys_Blue:
  db        "You need the blue key", 0                          ; message at a blue door
Keys_Yellow:
  db        "You need the yellow key", 0                        ; message at a yellow door
Keys_Red:
  db        "You need the red key", 0                           ; message at a red door
  align     4                                                   ; address for numbers
Keys_Time:
  dd        3.0                                                 ; seconds that a message shows

;
; Variables.
; The .bss section is used for data that starts as zero.
;
section .bss                                                    ; section of variables

global Keys_Owned
Keys_Owned:
  resd      1                                                   ; CARD_ bits of the player
