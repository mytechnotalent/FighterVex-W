;
; FILE: hud.asm
;
; DESCRIPTION:
; FighterVex Display. Writes what the player holds and what was picked up, and marks
; the middle of the screen.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"
%include "raylib.inc"

extern Booth_On
extern BrowserCell
extern DrawRectangle
extern Health
extern Health_Armor
extern Health_Dead
extern Health_Red
extern Keys_Owned
extern Net_Role
extern TextFormat
extern View_Height
extern View_Width
extern Weapon_Message
extern Weapon_Message_Text
extern WeaponState

MESSAGE_ROW                   equ 1                             ; row of the message
WEAPON_ROW                    equ 22                            ; row of the weapon
HEALTH_ROW                    equ 21                            ; text row of health and armor
KEYS_ROW                      equ 20                            ; row of the keys
DEATH_ROW                     equ 11                            ; text row of the first line after death
DEATH_COLUMN                  equ 4                             ; text column after death
BLOOD_RED                     equ 0x000000B0                    ; color of the screen after a hit, without its strength
MARK_PART                     equ 300                           ; height of the screen in marks
MARK_COLOR                    equ 0xB0FFFFFF                    ; white, a little clear

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Draws the mark in the middle of the screen.
;
; @details Shots go there.
;
; @param   None
; @retval  None
;
Draw_Mark:
.color                        equ 32                            ; place of argument 5
.Draw_Mark_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
.Draw_Mark_Draw:
  mov       eax, [View_Height]                                  ; load height of the screen
  xor       edx, edx                                            ; clear the upper half
  mov       ecx, MARK_PART                                      ; load number of marks
  div       ecx                                                 ; calculate size of the mark
  inc       eax                                                 ; never too small to see
  mov       r8d, eax                                            ; load the width
  mov       r9d, eax                                            ; load the height
  mov       ecx, [View_Width]                                   ; load width of the screen
  sub       ecx, eax                                            ; leave room for the mark
  shr       ecx, 1                                              ; calculate the left edge
  mov       edx, [View_Height]                                  ; load height of the screen
  sub       edx, eax                                            ; leave room for the mark
  shr       edx, 1                                              ; calculate the top edge
  mov       dword [rsp+.color], MARK_COLOR                      ; store the color as argument 5
  call      DrawRectangle                                       ; draw the mark
.Draw_Mark_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Writes name and ammunition of the weapon.
;
; @details In the Booth mode there is no limit.
;
; @param   None
; @retval  None
;
Draw_State:
.Draw_State_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Draw_State_Format:
  call      WeaponState                                         ; get name, amount and limit
  mov       r9d, ecx                                            ; load the limit
  mov       r8d, edx                                            ; load the amount
  mov       rdx, rax                                            ; load the name
  lea       rcx, [Hud_Amount]                                   ; load the usual format
  test      r8d, r8d                                            ; test the amount
  js        .Draw_State_Name                                    ; branch if it needs no ammunition
  cmp       dword [Booth_On], 0                                 ; test the Booth mode
  je        .Draw_State_Write                                   ; branch if it is off
  lea       rcx, [Hud_Endless]                                  ; load the format without limit
  jmp       .Draw_State_Write                                   ; branch to write
.Draw_State_Name:
  lea       rcx, [Hud_Name]                                     ; load the format without amount
.Draw_State_Write:
  call      TextFormat                                          ; write the line
  mov       rcx, rax                                            ; load the line
  mov       edx, 1                                              ; load the column
  mov       r8d, WEAPON_ROW                                     ; load the row
  mov       r9d, WHITE                                          ; load the color
  call      BrowserCell                                         ; draw the line
.Draw_State_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Writes what was picked up last.
;
; @details Disappears after some seconds.
;
; @param   None
; @retval  None
;
Draw_Message:
.Draw_Message_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Draw_Message_Test:
  xorps     xmm0, xmm0                                          ; load zero
  comiss    xmm0, [Weapon_Message]                              ; compare with the time left
  jae       .Draw_Message_Pop_Registers                         ; branch if it is over
  mov       rcx, [Weapon_Message_Text]                          ; load the name
  mov       edx, 1                                              ; load the column
  mov       r8d, MESSAGE_ROW                                    ; load the row
  mov       r9d, GOLD                                           ; load the color
  call      BrowserCell                                         ; draw the name
.Draw_Message_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Writes health and armor.
;
; @details None.
;
; @param   None
; @retval  None
;
Draw_Health:
.Draw_Health_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  lea       rcx, [Hud_Health]                                   ; load the format
  mov       edx, [Health]                                       ; load the health
  mov       r8d, [Health_Armor]                                 ; load the armor
  call      TextFormat                                          ; write the text
  mov       rcx, rax                                            ; load the text
  mov       edx, 1                                              ; load the column
  mov       r8d, HEALTH_ROW                                     ; load the row
  mov       r9d, WHITE                                          ; load the color
  call      BrowserCell                                         ; draw it
.Draw_Health_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Writes which keys the player has.
;
; @details Without a key the line is empty.
;
; @param   None
; @retval  None
;
Draw_Keys:
.Draw_Keys_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       ebx, [Keys_Owned]                                   ; load the keys
  test      ebx, ebx                                            ; test for a key
  jz        .Draw_Keys_Pop_Registers                            ; branch if there is none
  lea       rcx, [Hud_Keys]                                     ; load the format
  lea       rax, [Hud_Nothing]                                  ; load an empty text
  lea       rdx, [Hud_Blue]                                     ; load the blue one
  test      ebx, CARD_BLUE                                      ; test for it
  cmovz     rdx, rax                                            ; leave it out if it is missing
  lea       r8, [Hud_Yellow]                                    ; load the yellow one
  test      ebx, CARD_YELLOW                                    ; test for it
  cmovz     r8, rax                                             ; leave it out if it is missing
  lea       r9, [Hud_Red]                                       ; load the red one
  test      ebx, CARD_RED                                       ; test for it
  cmovz     r9, rax                                             ; leave it out if it is missing
  call      TextFormat                                          ; make the text
  mov       rcx, rax                                            ; load the text
  mov       edx, 1                                              ; load the column
  mov       r8d, KEYS_ROW                                       ; load the row
  mov       r9d, WHITE                                          ; load the color
  call      BrowserCell                                         ; write it
.Draw_Keys_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Makes the screen red after a hit.
;
; @details None.
;
; @param   None
; @retval  None
;
Draw_Red:
.color                        equ 32                            ; place of the fifth parameter
.Draw_Red_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  movss     xmm0, [Health_Red]                                  ; load the strength
  mulss     xmm0, [Hud_Full]                                    ; make it a number to 255
  cvttss2si eax, xmm0                                           ; convert it
  test      eax, eax                                            ; test the strength
  jle       .Draw_Red_Pop_Registers                             ; branch if the screen is clear
  shl       eax, 24                                             ; move it to its place in the color
  or        eax, BLOOD_RED                                      ; add the color
  mov       [rsp+.color], eax                                   ; store the color
  xor       ecx, ecx                                            ; start at the left edge
  xor       edx, edx                                            ; start at the upper edge
  mov       r8d, [View_Width]                                   ; load the width
  mov       r9d, [View_Height]                                  ; load the height
  call      DrawRectangle                                       ; draw it
.Draw_Red_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Tells a dead player what to do.
;
; @details None.
;
; @param   None
; @retval  None
;
Draw_Death:
.Draw_Death_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  lea       rcx, [Hud_Dead]                                     ; load the first line
  mov       edx, DEATH_COLUMN                                   ; load the column
  mov       r8d, DEATH_ROW                                      ; load the row
  mov       r9d, GOLD                                           ; load the color
  call      BrowserCell                                         ; draw it
  lea       rcx, [Hud_Again]                                    ; load the second line
  lea       rax, [Hud_Return]                                   ; load the one for games with others
  cmp       dword [Net_Role], ROLE_HOST                         ; test for a game with others
  cmovae    rcx, rax                                            ; use it
  mov       edx, DEATH_COLUMN                                   ; load the column
  mov       r8d, DEATH_ROW+2                                    ; load the row
  mov       r9d, WHITE                                          ; load the color
  call      BrowserCell                                         ; draw it
.Draw_Death_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Draws the whole display.
;
; @details Must run after the view.
;
; @param   None
; @retval  None
;
global HudDraw
HudDraw:
.HudDraw_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.HudDraw_Draw:
  call      Draw_Red                                            ; show a hit
  cmp       dword [Health_Dead], 0                              ; test if the player lives
  je        .HudDraw_Lives                                      ; branch if so
  call      Draw_Death                                          ; tell what to do
  jmp       .HudDraw_Pop_Registers                              ; branch to the end
.HudDraw_Lives:
  call      Draw_Mark                                           ; draw the mark
  call      Draw_Health                                         ; write health and armor
  call      Draw_Keys                                           ; write the keys
  call      Draw_State                                          ; write the weapon
  call      Draw_Message                                        ; write the message
.HudDraw_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Hud_Amount:
  db        "%s   %d / %d", 0                                   ; name, amount and limit
Hud_Endless:
  db        "%s   no limit", 0                                  ; name in the Booth mode
Hud_Name:
  db        "%s", 0                                             ; name alone
Hud_Health:
  db        "Health %d Armor %d", 0                             ; health and armor
Hud_Keys:
  db        "Keys%s%s%s", 0                                     ; all keys
Hud_Blue:
  db        " blue", 0                                          ; the blue key
Hud_Yellow:
  db        " yellow", 0                                        ; the yellow key
Hud_Red:
  db        " red", 0                                           ; the red key
Hud_Nothing:
  db        0                                                   ; empty text
Hud_Dead:
  db        "You died", 0                                       ; first line after death
Hud_Again:
  db        "Press E to start the level again", 0               ; second line after death
Hud_Return:
  db        "Press E to come back", 0                           ; second line with others
  align     4                                                   ; floats need multiples of 4
Hud_Full:
  dd        255.0                                               ; full strength of a color
