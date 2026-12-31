;
; FILE: enemy_kinds.asm
;
; DESCRIPTION:
; FighterVex Kinds of Enemies. The table of everything that Ultimate Doom Builder calls a
; monster: health, size, speed, pictures, sounds and weapons. No code.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern Effect_Bone
extern Effect_Ember
extern Effect_Fire
extern Effect_Green
extern Effect_Lightning
extern Effect_Shell
extern Effect_Slime

; Writes one picture: sprite, letter, time, action
%macro pose 4
%strcat ENEMY_PICTURE %1, %2                                    ; join sprite and letter
  dq        ENEMY_PICTURE                                       ; name of the picture
  dd        %3, %4                                              ; time and action
%endmacro

; Writes a picture for every letter: sprite, letters, time
%macro poses 3
%strlen ENEMY_LETTERS %2                                        ; count the letters
%assign ENEMY_LETTER 1                                          ; start with the first letter
%rep ENEMY_LETTERS                                              ; one picture for each letter
%substr ENEMY_NAME %2 ENEMY_LETTER                              ; take one letter
  pose      %1, ENEMY_NAME, %3, ACT_NONE                        ; write its picture
%assign ENEMY_LETTER ENEMY_LETTER+1                             ; go to the next letter
%endrep
%endmacro

; Ends a list of pictures
%macro finish 0
  dq        0, 0                                                ; no name, no time
%endmacro

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

global Enemy_Frames                                             ; accessible to other modules
global Enemy_Frame_Count                                        ; accessible to other modules
global Mate_Die                                                 ; accessible to other modules
global Mate_Idle                                                ; accessible to other modules
global Mate_Kind                                                ; accessible to other modules
global Mate_Shoot                                               ; accessible to other modules
global Mate_Walk                                                ; accessible to other modules
global Enemy_Kinds                                              ; accessible to other modules

  align     8                                                   ; addresses need multiples of 8
; All pictures. Times are steps of 1/35 second, less than 0 stays for ever.
Enemy_Frames:                                                   ; the first picture
Zombie_Idle:                                                    ; waits
  poses     "POSS", "AB", 10.0                                  ; pictures without an action
  finish                                                        ; end of the list
Zombie_Walk:                                                    ; hunts
  poses     "POSS", "AABBCCDD", 4.0                             ; pictures without an action
  finish                                                        ; end of the list
Zombie_Shoot:                                                   ; shoots
  pose      "POSS", "E", 10.0, ACT_FACE                         ; aims
  pose      "POSS", "F", 8.0, ACT_BULLET|ACT_BRIGHT             ; shoots
  poses     "POSS", "E", 8.0                                    ; pictures without an action
  finish                                                        ; end of the list
Zombie_Hurt:                                                    ; feels pain
  poses     "POSS", "GG", 3.0                                   ; pictures without an action
  finish                                                        ; end of the list
Zombie_Die:                                                     ; dies
  poses     "POSS", "H", 5.0                                    ; pictures without an action
  pose      "POSS", "I", 5.0, ACT_SCREAM                        ; sound of death
  poses     "POSS", "JK", 5.0                                   ; pictures without an action
  poses     "POSS", "L", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Zombie_Burst:                                                   ; bursts
  poses     "POSS", "M", 5.0                                    ; pictures without an action
  pose      "POSS", "N", 5.0, ACT_SLOP                          ; sound of a violent death
  poses     "POSS", "OPQRST", 5.0                               ; pictures without an action
  poses     "POSS", "U", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Sergeant_Idle:                                                  ; waits
  poses     "SPOS", "AB", 10.0                                  ; pictures without an action
  finish                                                        ; end of the list
Sergeant_Walk:                                                  ; hunts
  poses     "SPOS", "AABBCCDD", 3.0                             ; pictures without an action
  finish                                                        ; end of the list
Sergeant_Shoot:                                                 ; shoots
  pose      "SPOS", "E", 10.0, ACT_FACE                         ; aims
  pose      "SPOS", "F", 10.0, ACT_BULLET|ACT_BRIGHT            ; shoots
  poses     "SPOS", "E", 10.0                                   ; pictures without an action
  finish                                                        ; end of the list
Sergeant_Hurt:                                                  ; feels pain
  poses     "SPOS", "GG", 3.0                                   ; pictures without an action
  finish                                                        ; end of the list
Sergeant_Die:                                                   ; dies
  poses     "SPOS", "H", 5.0                                    ; pictures without an action
  pose      "SPOS", "I", 5.0, ACT_SCREAM                        ; sound of death
  poses     "SPOS", "JK", 5.0                                   ; pictures without an action
  poses     "SPOS", "L", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Sergeant_Burst:                                                 ; bursts
  poses     "SPOS", "M", 5.0                                    ; pictures without an action
  pose      "SPOS", "N", 5.0, ACT_SLOP                          ; sound of a violent death
  poses     "SPOS", "OPQRST", 5.0                               ; pictures without an action
  poses     "SPOS", "U", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Gunner_Idle:                                                    ; waits
  poses     "CPOS", "AB", 10.0                                  ; pictures without an action
  finish                                                        ; end of the list
Gunner_Walk:                                                    ; hunts
  poses     "CPOS", "AABBCCDD", 3.0                             ; pictures without an action
  finish                                                        ; end of the list
Gunner_Shoot:                                                   ; shoots
  pose      "CPOS", "E", 10.0, ACT_FACE                         ; aims
  pose      "CPOS", "F", 4.0, ACT_BULLET|ACT_BRIGHT             ; shoots
  pose      "CPOS", "E", 4.0, ACT_BULLET|ACT_BRIGHT             ; shoots again
  pose      "CPOS", "F", 1.0, ACT_AGAIN                         ; goes on
  finish                                                        ; end of the list
Gunner_Hurt:                                                    ; feels pain
  poses     "CPOS", "GG", 3.0                                   ; pictures without an action
  finish                                                        ; end of the list
Gunner_Die:                                                     ; dies
  poses     "CPOS", "H", 5.0                                    ; pictures without an action
  pose      "CPOS", "I", 5.0, ACT_SCREAM                        ; sound of death
  poses     "CPOS", "JKLM", 5.0                                 ; pictures without an action
  poses     "CPOS", "N", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Gunner_Burst:                                                   ; bursts
  poses     "CPOS", "O", 5.0                                    ; pictures without an action
  pose      "CPOS", "P", 5.0, ACT_SLOP                          ; sound of a violent death
  poses     "CPOS", "QRS", 5.0                                  ; pictures without an action
  poses     "CPOS", "T", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Guard_Idle:                                                     ; waits
  poses     "SSWV", "AB", 10.0                                  ; pictures without an action
  finish                                                        ; end of the list
Guard_Walk:                                                     ; hunts
  poses     "SSWV", "AABBCCDD", 3.0                             ; pictures without an action
  finish                                                        ; end of the list
Guard_Shoot:                                                    ; shoots
  pose      "SSWV", "E", 10.0, ACT_FACE                         ; aims
  pose      "SSWV", "F", 10.0, ACT_FACE                         ; aims again
  pose      "SSWV", "G", 4.0, ACT_BULLET|ACT_BRIGHT             ; shoots
  pose      "SSWV", "F", 6.0, ACT_FACE                          ; aims
  pose      "SSWV", "G", 4.0, ACT_BULLET|ACT_BRIGHT             ; shoots again
  pose      "SSWV", "F", 1.0, ACT_AGAIN                         ; goes on
  finish                                                        ; end of the list
Guard_Hurt:                                                     ; feels pain
  poses     "SSWV", "HH", 3.0                                   ; pictures without an action
  finish                                                        ; end of the list
Guard_Die:                                                      ; dies
  poses     "SSWV", "I", 5.0                                    ; pictures without an action
  pose      "SSWV", "J", 5.0, ACT_SCREAM                        ; sound of death
  poses     "SSWV", "KL", 5.0                                   ; pictures without an action
  poses     "SSWV", "M", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Guard_Burst:                                                    ; bursts
  poses     "SSWV", "N", 5.0                                    ; pictures without an action
  pose      "SSWV", "O", 5.0, ACT_SLOP                          ; sound of a violent death
  poses     "SSWV", "PQRSTU", 5.0                               ; pictures without an action
  poses     "SSWV", "V", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Imp_Idle:                                                       ; waits
  poses     "TROO", "AB", 10.0                                  ; pictures without an action
  finish                                                        ; end of the list
Imp_Walk:                                                       ; hunts
  poses     "TROO", "AABBCCDD", 3.0                             ; pictures without an action
  finish                                                        ; end of the list
Imp_Shoot:                                                      ; shoots
  pose      "TROO", "E", 8.0, ACT_FACE                          ; aims
  pose      "TROO", "F", 8.0, ACT_FACE                          ; aims
  pose      "TROO", "G", 6.0, ACT_THROW                         ; attacks
  finish                                                        ; end of the list
Imp_Hurt:                                                       ; feels pain
  poses     "TROO", "HH", 2.0                                   ; pictures without an action
  finish                                                        ; end of the list
Imp_Die:                                                        ; dies
  poses     "TROO", "I", 8.0                                    ; pictures without an action
  pose      "TROO", "J", 8.0, ACT_SCREAM                        ; sound of death
  poses     "TROO", "KL", 6.0                                   ; pictures without an action
  poses     "TROO", "M", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Imp_Burst:                                                      ; bursts
  poses     "TROO", "N", 5.0                                    ; pictures without an action
  pose      "TROO", "O", 5.0, ACT_SLOP                          ; sound of a violent death
  poses     "TROO", "PQRST", 5.0                                ; pictures without an action
  poses     "TROO", "U", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Demon_Idle:                                                     ; waits
  poses     "SARG", "AB", 10.0                                  ; pictures without an action
  finish                                                        ; end of the list
Demon_Walk:                                                     ; hunts
  poses     "SARG", "AABBCCDD", 2.0                             ; pictures without an action
  finish                                                        ; end of the list
Demon_Melee:                                                    ; bites
  pose      "SARG", "E", 8.0, ACT_FACE                          ; aims
  pose      "SARG", "F", 8.0, ACT_FACE                          ; aims
  pose      "SARG", "G", 8.0, ACT_BITE                          ; attacks
  finish                                                        ; end of the list
Demon_Hurt:                                                     ; feels pain
  poses     "SARG", "HH", 2.0                                   ; pictures without an action
  finish                                                        ; end of the list
Demon_Die:                                                      ; dies
  poses     "SARG", "I", 8.0                                    ; pictures without an action
  pose      "SARG", "J", 8.0, ACT_SCREAM                        ; sound of death
  poses     "SARG", "KLM", 4.0                                  ; pictures without an action
  poses     "SARG", "N", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Soul_Idle:                                                      ; waits
  poses     "SKUL", "AB", 10.0                                  ; pictures without an action
  finish                                                        ; end of the list
Soul_Walk:                                                      ; hunts
  poses     "SKUL", "AB", 6.0                                   ; pictures without an action
  finish                                                        ; end of the list
Soul_Shoot:                                                     ; shoots
  pose      "SKUL", "C", 10.0, ACT_FACE|ACT_BRIGHT              ; aims
  pose      "SKUL", "D", 4.0, ACT_CHARGE|ACT_BRIGHT             ; flies at the target
  pose      "SKUL", "C", 4.0, ACT_BRIGHT                        ; flies
  pose      "SKUL", "D", 4.0, ACT_BRIGHT                        ; flies
  finish                                                        ; end of the list
Soul_Hurt:                                                      ; feels pain
  poses     "SKUL", "EE", 3.0                                   ; pictures without an action
  finish                                                        ; end of the list
Soul_Die:                                                       ; dies
  poses     "SKUL", "F", 6.0                                    ; pictures without an action
  pose      "SKUL", "G", 6.0, ACT_SCREAM                        ; sound of death
  poses     "SKUL", "HIJK", 6.0                                 ; pictures without an action
  finish                                                        ; end of the list
Caco_Idle:                                                      ; waits
  poses     "HEAD", "A", 10.0                                   ; pictures without an action
  finish                                                        ; end of the list
Caco_Walk:                                                      ; hunts
  poses     "HEAD", "A", 3.0                                    ; pictures without an action
  finish                                                        ; end of the list
Caco_Shoot:                                                     ; shoots
  pose      "HEAD", "B", 5.0, ACT_FACE                          ; aims
  pose      "HEAD", "C", 5.0, ACT_FACE                          ; aims
  pose      "HEAD", "D", 5.0, ACT_THROW|ACT_BRIGHT              ; attacks
  finish                                                        ; end of the list
Caco_Hurt:                                                      ; feels pain
  poses     "HEAD", "EEF", 4.0                                  ; pictures without an action
  finish                                                        ; end of the list
Caco_Die:                                                       ; dies
  poses     "HEAD", "G", 8.0                                    ; pictures without an action
  pose      "HEAD", "H", 8.0, ACT_SCREAM                        ; sound of death
  poses     "HEAD", "IJK", 8.0                                  ; pictures without an action
  poses     "HEAD", "L", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Baron_Idle:                                                     ; waits
  poses     "BOSS", "AB", 10.0                                  ; pictures without an action
  finish                                                        ; end of the list
Baron_Walk:                                                     ; hunts
  poses     "BOSS", "AABBCCDD", 3.0                             ; pictures without an action
  finish                                                        ; end of the list
Baron_Shoot:                                                    ; shoots
  pose      "BOSS", "E", 8.0, ACT_FACE                          ; aims
  pose      "BOSS", "F", 8.0, ACT_FACE                          ; aims
  pose      "BOSS", "G", 8.0, ACT_THROW                         ; attacks
  finish                                                        ; end of the list
Baron_Hurt:                                                     ; feels pain
  poses     "BOSS", "HH", 2.0                                   ; pictures without an action
  finish                                                        ; end of the list
Baron_Die:                                                      ; dies
  poses     "BOSS", "I", 8.0                                    ; pictures without an action
  pose      "BOSS", "J", 8.0, ACT_SCREAM                        ; sound of death
  poses     "BOSS", "KLMN", 8.0                                 ; pictures without an action
  poses     "BOSS", "O", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Knight_Idle:                                                    ; waits
  poses     "BOS2", "AB", 10.0                                  ; pictures without an action
  finish                                                        ; end of the list
Knight_Walk:                                                    ; hunts
  poses     "BOS2", "AABBCCDD", 3.0                             ; pictures without an action
  finish                                                        ; end of the list
Knight_Shoot:                                                   ; shoots
  pose      "BOS2", "E", 8.0, ACT_FACE                          ; aims
  pose      "BOS2", "F", 8.0, ACT_FACE                          ; aims
  pose      "BOS2", "G", 8.0, ACT_THROW                         ; attacks
  finish                                                        ; end of the list
Knight_Hurt:                                                    ; feels pain
  poses     "BOS2", "HH", 2.0                                   ; pictures without an action
  finish                                                        ; end of the list
Knight_Die:                                                     ; dies
  poses     "BOS2", "I", 8.0                                    ; pictures without an action
  pose      "BOS2", "J", 8.0, ACT_SCREAM                        ; sound of death
  poses     "BOS2", "KLMN", 8.0                                 ; pictures without an action
  poses     "BOS2", "O", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Bones_Idle:                                                     ; waits
  poses     "SKEL", "AB", 10.0                                  ; pictures without an action
  finish                                                        ; end of the list
Bones_Walk:                                                     ; hunts
  poses     "SKEL", "AABBCCDDEEFF", 2.0                         ; pictures without an action
  finish                                                        ; end of the list
Bones_Melee:                                                    ; bites
  pose      "SKEL", "G", 6.0, ACT_FACE                          ; aims
  pose      "SKEL", "H", 6.0, ACT_FACE                          ; aims
  pose      "SKEL", "I", 6.0, ACT_BITE                          ; attacks
  finish                                                        ; end of the list
Bones_Shoot:                                                    ; shoots
  pose      "SKEL", "J", 20.0, ACT_FACE|ACT_BRIGHT              ; aims
  pose      "SKEL", "K", 10.0, ACT_MISSILE                      ; shoots
  pose      "SKEL", "K", 10.0, ACT_FACE                         ; looks
  finish                                                        ; end of the list
Bones_Hurt:                                                     ; feels pain
  poses     "SKEL", "LL", 5.0                                   ; pictures without an action
  finish                                                        ; end of the list
Bones_Die:                                                      ; dies
  poses     "SKEL", "M", 7.0                                    ; pictures without an action
  pose      "SKEL", "N", 7.0, ACT_SCREAM                        ; sound of death
  poses     "SKEL", "OP", 7.0                                   ; pictures without an action
  poses     "SKEL", "Q", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Fat_Idle:                                                       ; waits
  poses     "FATT", "AB", 10.0                                  ; pictures without an action
  finish                                                        ; end of the list
Fat_Walk:                                                       ; hunts
  poses     "FATT", "AABBCCDDEEFF", 4.0                         ; pictures without an action
  finish                                                        ; end of the list
Fat_Shoot:                                                      ; shoots
  pose      "FATT", "G", 20.0, ACT_FACE                         ; aims
  pose      "FATT", "H", 10.0, ACT_MISSILE|ACT_BRIGHT           ; shoots
  pose      "FATT", "I", 5.0, ACT_FACE                          ; aims
  pose      "FATT", "G", 5.0, ACT_FACE                          ; aims
  pose      "FATT", "H", 10.0, ACT_MISSILE|ACT_BRIGHT           ; shoots
  pose      "FATT", "I", 5.0, ACT_FACE                          ; aims
  pose      "FATT", "G", 5.0, ACT_FACE                          ; aims
  pose      "FATT", "H", 10.0, ACT_MISSILE|ACT_BRIGHT           ; shoots
  pose      "FATT", "I", 5.0, ACT_FACE                          ; aims
  pose      "FATT", "G", 5.0, ACT_FACE                          ; aims
  finish                                                        ; end of the list
Fat_Hurt:                                                       ; feels pain
  poses     "FATT", "JJ", 3.0                                   ; pictures without an action
  finish                                                        ; end of the list
Fat_Die:                                                        ; dies
  poses     "FATT", "K", 6.0                                    ; pictures without an action
  pose      "FATT", "L", 6.0, ACT_SCREAM                        ; sound of death
  poses     "FATT", "MNOPQRS", 6.0                              ; pictures without an action
  poses     "FATT", "T", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Spider_Idle:                                                    ; waits
  poses     "BSPI", "AB", 10.0                                  ; pictures without an action
  finish                                                        ; end of the list
Spider_Walk:                                                    ; hunts
  poses     "BSPI", "AABBCCDDEEFF", 3.0                         ; pictures without an action
  finish                                                        ; end of the list
Spider_Shoot:                                                   ; shoots
  pose      "BSPI", "A", 20.0, ACT_FACE|ACT_BRIGHT              ; aims
  pose      "BSPI", "G", 4.0, ACT_MISSILE|ACT_BRIGHT            ; shoots
  poses     "BSPI", "H", 4.0                                    ; pictures without an action
  pose      "BSPI", "H", 1.0, ACT_AGAIN                         ; goes on
  finish                                                        ; end of the list
Spider_Hurt:                                                    ; feels pain
  poses     "BSPI", "II", 3.0                                   ; pictures without an action
  finish                                                        ; end of the list
Spider_Die:                                                     ; dies
  poses     "BSPI", "J", 20.0                                   ; pictures without an action
  pose      "BSPI", "K", 20.0, ACT_SCREAM                       ; sound of death
  poses     "BSPI", "LMNO", 7.0                                 ; pictures without an action
  poses     "BSPI", "P", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Cyber_Idle:                                                     ; waits
  poses     "CYBR", "AB", 10.0                                  ; pictures without an action
  finish                                                        ; end of the list
Cyber_Walk:                                                     ; hunts
  poses     "CYBR", "AABBCCDD", 3.0                             ; pictures without an action
  finish                                                        ; end of the list
Cyber_Shoot:                                                    ; shoots
  pose      "CYBR", "E", 6.0, ACT_FACE                          ; aims
  pose      "CYBR", "F", 12.0, ACT_MISSILE                      ; shoots
  pose      "CYBR", "E", 12.0, ACT_FACE                         ; aims
  pose      "CYBR", "F", 12.0, ACT_MISSILE                      ; shoots
  pose      "CYBR", "E", 12.0, ACT_FACE                         ; aims
  pose      "CYBR", "F", 12.0, ACT_MISSILE                      ; shoots
  finish                                                        ; end of the list
Cyber_Hurt:                                                     ; feels pain
  poses     "CYBR", "G", 10.0                                   ; pictures without an action
  finish                                                        ; end of the list
Cyber_Die:                                                      ; dies
  poses     "CYBR", "H", 10.0                                   ; pictures without an action
  pose      "CYBR", "I", 10.0, ACT_SCREAM                       ; sound of death
  poses     "CYBR", "JKLMNO", 10.0                              ; pictures without an action
  poses     "CYBR", "P", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Brain_Idle:                                                     ; waits
  poses     "SPID", "AB", 10.0                                  ; pictures without an action
  finish                                                        ; end of the list
Brain_Walk:                                                     ; hunts
  poses     "SPID", "AABBCCDDEEFF", 3.0                         ; pictures without an action
  finish                                                        ; end of the list
Brain_Shoot:                                                    ; shoots
  pose      "SPID", "A", 20.0, ACT_FACE|ACT_BRIGHT              ; aims
  pose      "SPID", "G", 4.0, ACT_BULLET|ACT_BRIGHT             ; shoots
  pose      "SPID", "H", 4.0, ACT_BULLET|ACT_BRIGHT             ; shoots again
  pose      "SPID", "H", 1.0, ACT_AGAIN                         ; goes on
  finish                                                        ; end of the list
Brain_Hurt:                                                     ; feels pain
  poses     "SPID", "II", 3.0                                   ; pictures without an action
  finish                                                        ; end of the list
Brain_Die:                                                      ; dies
  poses     "SPID", "J", 10.0                                   ; pictures without an action
  pose      "SPID", "K", 10.0, ACT_SCREAM                       ; sound of death
  poses     "SPID", "LMNOPQR", 10.0                             ; pictures without an action
  poses     "SPID", "S", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Barrel_Idle:                                                    ; waits
  poses     "BAR1", "AB", 6.0                                   ; pictures without an action
  finish                                                        ; end of the list
Barrel_Hurt:                                                    ; feels pain
  poses     "BAR1", "A", 6.0                                    ; pictures without an action
  finish                                                        ; end of the list
Barrel_Die:                                                     ; dies
  pose      "BEXP", "A", 5.0, ACT_BRIGHT                        ; fire
  pose      "BEXP", "B", 5.0, ACT_SCREAM|ACT_BRIGHT             ; sound of the explosion
  pose      "BEXP", "C", 5.0, ACT_BLAST|ACT_BRIGHT              ; explosion
  pose      "BEXP", "D", 10.0, ACT_BRIGHT                       ; smoke
  pose      "BEXP", "E", 10.0, ACT_BRIGHT                       ; thin smoke
  finish                                                        ; end of the list
Mate_Idle:                                                      ; another player waits
  poses     "PLAY", "A", 10.0                                   ; pictures without an action
  finish                                                        ; end of the list
Mate_Walk:                                                      ; another player walks
  poses     "PLAY", "ABCD", 4.0                                 ; pictures without an action
  finish                                                        ; end of the list
Mate_Shoot:                                                     ; another player shoots
  poses     "PLAY", "E", 6.0                                    ; pictures without an action
  pose      "PLAY", "F", 6.0, ACT_BRIGHT                        ; shoots
  finish                                                        ; end of the list
Mate_Die:                                                       ; another player dies
  poses     "PLAY", "HIJKLM", 5.0                               ; pictures without an action
  poses     "PLAY", "N", -1.0                                   ; pictures without an action
  finish                                                        ; end of the list
Enemy_Frames_End:                                               ; behind the last picture

; All kinds, in the order of EnemyKind
Enemy_Kinds:                                                    ; the first kind
; Zombie with a pistol
  dd        3004, 20, 200                                       ; number, health and pain
  dd        20.0, 56.0, 70.0, 1.00                              ; radius, height, speed and push
  dd        0                                                   ; what it is
  dq        Zombie_Idle, Zombie_Walk                            ; waits and hunts
  dq        0, Zombie_Shoot                                     ; bites and shoots
  dq        Zombie_Hurt, Zombie_Die, Zombie_Burst               ; pain and death
  dq        "DSPOSIT1", "DSPOPAIN", "DSPODTH1"                  ; sees, pain and death
  dq        "DSPOSACT", "DSPISTOL", 0                           ; talks, shoots and bites
  dq        0                                                   ; missile
  dd        0, 1, 0, 0, 2007|DROPPED, 0                         ; missiles, bullets, bite, its dice, and what it loses
; Zombie with a shotgun
  dd        9, 30, 170                                          ; number, health and pain
  dd        20.0, 56.0, 93.3, 1.00                              ; radius, height, speed and push
  dd        0                                                   ; what it is
  dq        Sergeant_Idle, Sergeant_Walk                        ; waits and hunts
  dq        0, Sergeant_Shoot                                   ; bites and shoots
  dq        Sergeant_Hurt, Sergeant_Die, Sergeant_Burst         ; pain and death
  dq        "DSPOSIT2", "DSPOPAIN", "DSPODTH2"                  ; sees, pain and death
  dq        "DSPOSACT", "DSSHOTGN", 0                           ; talks, shoots and bites
  dq        0                                                   ; missile
  dd        0, 3, 0, 0, 2001|DROPPED, 0                         ; missiles, bullets, bite, its dice, and what it loses
; Zombie with a chaingun
  dd        65, 70, 170                                         ; number, health and pain
  dd        20.0, 56.0, 93.3, 1.00                              ; radius, height, speed and push
  dd        0                                                   ; what it is
  dq        Gunner_Idle, Gunner_Walk                            ; waits and hunts
  dq        0, Gunner_Shoot                                     ; bites and shoots
  dq        Gunner_Hurt, Gunner_Die, Gunner_Burst               ; pain and death
  dq        "DSPOSIT2", "DSPOPAIN", "DSPODTH3"                  ; sees, pain and death
  dq        "DSPOSACT", "DSSHOTGN", 0                           ; talks, shoots and bites
  dq        0                                                   ; missile
  dd        0, 1, 0, 0, 2002|DROPPED, 0                         ; missiles, bullets, bite, its dice, and what it loses
; Guard with a machine gun
  dd        84, 50, 170                                         ; number, health and pain
  dd        20.0, 56.0, 93.3, 1.00                              ; radius, height, speed and push
  dd        0                                                   ; what it is
  dq        Guard_Idle, Guard_Walk                              ; waits and hunts
  dq        0, Guard_Shoot                                      ; bites and shoots
  dq        Guard_Hurt, Guard_Die, Guard_Burst                  ; pain and death
  dq        "DSSSSIT", "DSPOPAIN", "DSSSDTH"                    ; sees, pain and death
  dq        "DSPOSACT", "DSSHOTGN", 0                           ; talks, shoots and bites
  dq        0                                                   ; missile
  dd        0, 1, 0, 0, 2007|DROPPED, 0                         ; missiles, bullets, bite, its dice, and what it loses
; Imp
  dd        3001, 60, 200                                       ; number, health and pain
  dd        20.0, 56.0, 93.3, 1.00                              ; radius, height, speed and push
  dd        0                                                   ; what it is
  dq        Imp_Idle, Imp_Walk                                  ; waits and hunts
  dq        Imp_Shoot, Imp_Shoot                                ; bites and shoots
  dq        Imp_Hurt, Imp_Die, Imp_Burst                        ; pain and death
  dq        "DSBGSIT1", "DSPOPAIN", "DSBGDTH1"                  ; sees, pain and death
  dq        "DSBGACT", 0, "DSCLAW"                              ; talks, shoots and bites
  dq        Effect_Fire                                         ; missile
  dd        1, 0, 3, 8, 0, 0                                    ; missiles, bullets, bite, its dice, and what it loses
; Demon
  dd        3002, 150, 180                                      ; number, health and pain
  dd        30.0, 56.0, 175.0, 0.25                             ; radius, height, speed and push
  dd        0                                                   ; what it is
  dq        Demon_Idle, Demon_Walk                              ; waits and hunts
  dq        Demon_Melee, 0                                      ; bites and shoots
  dq        Demon_Hurt, Demon_Die, 0                            ; pain and death
  dq        "DSSGTSIT", "DSDMPAIN", "DSSGTDTH"                  ; sees, pain and death
  dq        "DSDMACT", 0, "DSSGTATK"                            ; talks, shoots and bites
  dq        0                                                   ; missile
  dd        0, 0, 4, 10, 0, 0                                   ; missiles, bullets, bite, its dice, and what it loses
; Demon that is hard to see
  dd        58, 150, 180                                        ; number, health and pain
  dd        30.0, 56.0, 175.0, 0.25                             ; radius, height, speed and push
  dd        KIND_IS_GHOST                                       ; what it is
  dq        Demon_Idle, Demon_Walk                              ; waits and hunts
  dq        Demon_Melee, 0                                      ; bites and shoots
  dq        Demon_Hurt, Demon_Die, 0                            ; pain and death
  dq        "DSSGTSIT", "DSDMPAIN", "DSSGTDTH"                  ; sees, pain and death
  dq        "DSDMACT", 0, "DSSGTATK"                            ; talks, shoots and bites
  dq        0                                                   ; missile
  dd        0, 0, 4, 10, 0, 0                                   ; missiles, bullets, bite, its dice, and what it loses
; Lost soul
  dd        3006, 100, 256                                      ; number, health and pain
  dd        16.0, 56.0, 46.7, 2.00                              ; radius, height, speed and push
  dd        KIND_IS_FLYING|KIND_IS_BOLD                         ; what it is
  dq        Soul_Idle, Soul_Walk                                ; waits and hunts
  dq        0, Soul_Shoot                                       ; bites and shoots
  dq        Soul_Hurt, Soul_Die, 0                              ; pain and death
  dq        0, "DSDMPAIN", "DSFIRXPL"                           ; sees, pain and death
  dq        "DSDMACT", "DSSKLATK", 0                            ; talks, shoots and bites
  dq        0                                                   ; missile
  dd        0, 0, 3, 8, 0, 0                                    ; missiles, bullets, bite, its dice, and what it loses
; Cacodemon
  dd        3005, 400, 128                                      ; number, health and pain
  dd        31.0, 56.0, 93.3, 0.25                              ; radius, height, speed and push
  dd        KIND_IS_FLYING                                      ; what it is
  dq        Caco_Idle, Caco_Walk                                ; waits and hunts
  dq        Caco_Shoot, Caco_Shoot                              ; bites and shoots
  dq        Caco_Hurt, Caco_Die, 0                              ; pain and death
  dq        "DSCACSIT", "DSDMPAIN", "DSCACDTH"                  ; sees, pain and death
  dq        "DSDMACT", 0, 0                                     ; talks, shoots and bites
  dq        Effect_Lightning                                    ; missile
  dd        1, 0, 10, 6, 0, 0                                   ; missiles, bullets, bite, its dice, and what it loses
; Baron
  dd        3003, 1000, 50                                      ; number, health and pain
  dd        24.0, 64.0, 93.3, 0.10                              ; radius, height, speed and push
  dd        0                                                   ; what it is
  dq        Baron_Idle, Baron_Walk                              ; waits and hunts
  dq        Baron_Shoot, Baron_Shoot                            ; bites and shoots
  dq        Baron_Hurt, Baron_Die, 0                            ; pain and death
  dq        "DSBRSSIT", "DSDMPAIN", "DSBRSDTH"                  ; sees, pain and death
  dq        "DSDMACT", 0, "DSCLAW"                              ; talks, shoots and bites
  dq        Effect_Slime                                        ; missile
  dd        1, 0, 10, 8, 0, 0                                   ; missiles, bullets, bite, its dice, and what it loses
; Hell knight
  dd        69, 500, 50                                         ; number, health and pain
  dd        24.0, 64.0, 93.3, 0.10                              ; radius, height, speed and push
  dd        0                                                   ; what it is
  dq        Knight_Idle, Knight_Walk                            ; waits and hunts
  dq        Knight_Shoot, Knight_Shoot                          ; bites and shoots
  dq        Knight_Hurt, Knight_Die, 0                          ; pain and death
  dq        "DSKNTSIT", "DSDMPAIN", "DSKNTDTH"                  ; sees, pain and death
  dq        "DSDMACT", 0, "DSCLAW"                              ; talks, shoots and bites
  dq        Effect_Slime                                        ; missile
  dd        1, 0, 10, 8, 0, 0                                   ; missiles, bullets, bite, its dice, and what it loses
; Revenant
  dd        66, 300, 100                                        ; number, health and pain
  dd        20.0, 56.0, 175.0, 0.20                             ; radius, height, speed and push
  dd        0                                                   ; what it is
  dq        Bones_Idle, Bones_Walk                              ; waits and hunts
  dq        Bones_Melee, Bones_Shoot                            ; bites and shoots
  dq        Bones_Hurt, Bones_Die, 0                            ; pain and death
  dq        "DSSKESIT", "DSPOPAIN", "DSSKEDTH"                  ; sees, pain and death
  dq        "DSSKEACT", 0, "DSSKEPCH"                           ; talks, shoots and bites
  dq        Effect_Bone                                         ; missile
  dd        1, 0, 6, 10, 0, 0                                   ; missiles, bullets, bite, its dice, and what it loses
; Mancubus
  dd        67, 600, 80                                         ; number, health and pain
  dd        48.0, 64.0, 70.0, 0.10                              ; radius, height, speed and push
  dd        0                                                   ; what it is
  dq        Fat_Idle, Fat_Walk                                  ; waits and hunts
  dq        0, Fat_Shoot                                        ; bites and shoots
  dq        Fat_Hurt, Fat_Die, 0                                ; pain and death
  dq        "DSMANSIT", "DSMNPAIN", "DSMANDTH"                  ; sees, pain and death
  dq        "DSPOSACT", 0, 0                                    ; talks, shoots and bites
  dq        Effect_Ember                                        ; missile
  dd        2, 0, 0, 0, 0, 0                                    ; missiles, bullets, bite, its dice, and what it loses
; Arachnotron
  dd        68, 500, 128                                        ; number, health and pain
  dd        64.0, 64.0, 140.0, 0.17                             ; radius, height, speed and push
  dd        0                                                   ; what it is
  dq        Spider_Idle, Spider_Walk                            ; waits and hunts
  dq        0, Spider_Shoot                                     ; bites and shoots
  dq        Spider_Hurt, Spider_Die, 0                          ; pain and death
  dq        "DSBSPSIT", "DSDMPAIN", "DSBSPDTH"                  ; sees, pain and death
  dq        "DSBSPACT", 0, 0                                    ; talks, shoots and bites
  dq        Effect_Green                                        ; missile
  dd        1, 0, 0, 0, 0, 0                                    ; missiles, bullets, bite, its dice, and what it loses
; Cyberdemon
  dd        16, 4000, 20                                        ; number, health and pain
  dd        40.0, 110.0, 186.7, 0.10                            ; radius, height, speed and push
  dd        KIND_IS_TOUGH|KIND_IS_BOLD                          ; what it is
  dq        Cyber_Idle, Cyber_Walk                              ; waits and hunts
  dq        0, Cyber_Shoot                                      ; bites and shoots
  dq        Cyber_Hurt, Cyber_Die, 0                            ; pain and death
  dq        "DSCYBSIT", "DSDMPAIN", "DSCYBDTH"                  ; sees, pain and death
  dq        "DSDMACT", 0, 0                                     ; talks, shoots and bites
  dq        Effect_Shell                                        ; missile
  dd        1, 0, 0, 0, 0, 0                                    ; missiles, bullets, bite, its dice, and what it loses
; Spider mastermind
  dd        7, 3000, 40                                         ; number, health and pain
  dd        64.0, 100.0, 140.0, 0.10                            ; radius, height, speed and push
  dd        KIND_IS_TOUGH|KIND_IS_BOLD                          ; what it is
  dq        Brain_Idle, Brain_Walk                              ; waits and hunts
  dq        0, Brain_Shoot                                      ; bites and shoots
  dq        Brain_Hurt, Brain_Die, 0                            ; pain and death
  dq        "DSSPISIT", "DSDMPAIN", "DSSPIDTH"                  ; sees, pain and death
  dq        "DSDMACT", "DSSHOTGN", 0                            ; talks, shoots and bites
  dq        0                                                   ; missile
  dd        0, 3, 0, 0, 0, 0                                    ; missiles, bullets, bite, its dice, and what it loses
; Barrel
  dd        2035, 20, 0                                         ; number, health and pain
  dd        10.0, 42.0, 0.0, 1.00                               ; radius, height, speed and push
  dd        KIND_IS_THING                                       ; what it is
  dq        Barrel_Idle, 0                                      ; waits and hunts
  dq        0, 0                                                ; bites and shoots
  dq        Barrel_Hurt, Barrel_Die, 0                          ; pain and death
  dq        0, 0, "DSBAREXP"                                    ; sees, pain and death
  dq        0, 0, 0                                             ; talks, shoots and bites
  dq        0                                                   ; missile
  dd        0, 0, 0, 0, 0, 0                                    ; missiles, bullets, bite, its dice, and what it loses
  times     EnemyKind_size db 0                                 ; end of the table
; Another player
Mate_Kind:
  dd        0, 100, 0                                           ; number, health and pain
  dd        16.0, 56.0, 0.0, 1.00                               ; radius, height, speed and push
  dd        0                                                   ; what it is
  dq        Mate_Idle, Mate_Walk, 0, Mate_Shoot                 ; waits, walks, bites and shoots
  dq        0, Mate_Die, 0                                      ; pain and death
  dq        0, 0, 0                                             ; sees, pain and death
  dq        0, 0, 0                                             ; talks, shoots and bites
  dq        0                                                   ; missile
  dd        0, 0, 0, 0, 0, 0                                    ; missiles, bullets, bite, its dice, and what it loses
Enemy_Frame_Count:
  dd        (Enemy_Frames_End-Enemy_Frames)/EnemyFrame_size     ; number of pictures
