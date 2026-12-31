;
; FILE: main.asm
;
; DESCRIPTION:
; FighterVex Program. Opens the window, loads the game that game.cfg or the command
; line names, and runs until the player quits.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"
%include "raylib.inc"

extern BeginDrawing
extern BoothDraw
extern BoothLoad
extern BoothUpdate
extern BrowserCell
extern BrowserDraw
extern BrowserUpdate
extern ClearBackground
extern ClearWindowState
extern CloseAudioDevice
extern CloseWindow
extern ConfigLoad
extern ConfigPath
extern DisableCursor
extern EffectsClear
extern EffectsLoad
extern EffectsUpdate
extern EndDrawing
extern EnemiesLoad
extern EnemiesUpdate
extern EventEnter
extern Exit_Shown
extern ExitDraw
extern ExitStart
extern ExitUpdate
extern Game_Config
extern Game_Options
extern GetCurrentMonitor
extern GetFPS
extern GetMonitorHeight
extern GetMonitorWidth
extern GetWindowHandle
extern Health_Berserk
extern Health_Dead
extern HealthStart
extern HealthUpdate
extern HudDraw
extern InitAudioDevice
extern InitWindow
extern IsKeyPressed
extern IsWindowReady
extern ItemsLoad
extern ItemsUpdate
extern Keys_Owned
extern LooksInit
extern LooksLoad
extern LooksUpdate
extern MapLoad
extern MatesUpdate
extern Menu_Open
extern Menu_Quit
extern MenuDraw
extern MenuUpdate
extern Movers_Moved
extern MoversLoad
extern MoversUpdate
extern MusicPlay
extern MusicStop
extern MusicUpdate
extern Net_Role
extern NetClose
extern NetHost
extern NetJoin
extern NetUpdate
extern OptionsRead
extern PlatformSetIcons
extern PlayerStart
extern PlayerUpdate
extern SetConfigFlags
extern SetExitKey
extern SetWindowPosition
extern SetWindowSize
extern SoundUnload
extern SpriteClear
extern SwitchesLoad
extern SwitchesUpdate
extern TakeScreenshot
extern TexInit
extern TextFormat
extern View_Height
extern View_Scale
extern View_Width
extern ViewDraw
extern ViewInit
extern ViewLoad
extern WadAdd
extern WadPackName
extern WadUnload
extern WeaponLoad
extern WeaponStart
extern WeaponUpdate
extern WindowShouldClose

WINDOW_WIDTH                  equ 1280                          ; width of the window
WINDOW_HEIGHT                 equ 720                           ; height of the window

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Loads all WAD files.
;
; @details The WAD with shared pictures comes first, then textures, then the game, then the
;          files of -file. A later file replaces what an earlier one has. The
;          command line replaces both WAD files of game.cfg.
;
; @param   None
; @retval  None
;
Load_Wads:
.Load_Wads_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
.Load_Wads_Main:
  mov       rax, [Game_Options+Options.iwad]                    ; load the main WAD of the command line
  test      rax, rax                                            ; test the path
  jnz       .Load_Wads_Add                                      ; branch if there is one
  mov       rcx, [Game_Config+Config.base]                      ; load the WAD with shared pictures
  test      rcx, rcx                                            ; test the path
  jz        .Load_Wads_Pack                                     ; branch if there is none
  call      ConfigPath                                          ; get the whole path
  mov       rcx, rax                                            ; load the path
  call      WadAdd                                              ; load the file
.Load_Wads_Pack:
  mov       rcx, [Game_Config+Config.pack]                      ; load the WAD with textures
  test      rcx, rcx                                            ; test the path
  jz        .Load_Wads_Game                                     ; branch if there is none
  call      ConfigPath                                          ; get the whole path
  mov       rcx, rax                                            ; load the path
  call      WadAdd                                              ; load the file
.Load_Wads_Game:
  mov       rcx, [Game_Config+Config.wad]                       ; load the WAD of game.cfg
  test      rcx, rcx                                            ; test the path
  jz        .Load_Wads_More                                     ; branch if there is none
  call      ConfigPath                                          ; get the whole path
.Load_Wads_Add:
  mov       rcx, rax                                            ; load the path
  call      WadAdd                                              ; load the main WAD
.Load_Wads_More:
  xor       ebx, ebx                                            ; start with the first file
.Load_Wads_Next:
  cmp       ebx, [Game_Options+Options.file_count]              ; compare with the number of files
  jae       .Load_Wads_Pop_Registers                            ; branch if all files are loaded
  lea       rcx, [Game_Options+Options.files]                   ; load address of the list
  mov       rcx, [rcx+rbx*8]                                    ; load the path
  call      WadAdd                                              ; load the file
  inc       ebx                                                 ; go to the next file
  jmp       .Load_Wads_Next                                     ; repeat for the next file
.Load_Wads_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Chooses the first map.
;
; @details The command line goes before game.cfg.
;
; @param   None
; @retval  None
;
Choose_Map:
.Choose_Map_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Choose_Map_Name:
  cmp       qword [Game_Options+Options.map], 0                 ; test for a map of the command line
  jne       .Choose_Map_Pop_Registers                           ; branch if there is one
  mov       rcx, [Game_Config+Config.map]                       ; load the map of game.cfg
  test      rcx, rcx                                            ; test the name
  jz        .Choose_Map_Pop_Registers                           ; branch if there is none
  call      WadPackName                                         ; pack the name
  mov       [Game_Options+Options.map], rax                     ; store the map
.Choose_Map_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Gives the window its size and puts it in the middle.
;
; @details The height is two thirds of the monitor, and the shape is 16 to 9.
;
; @param   None
; @retval  None
;
Fit_Window:
.Fit_Window_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
.Fit_Window_Monitor:
  call      GetCurrentMonitor                                   ; get number of the monitor
  mov       ebx, eax                                            ; keep the number
  mov       ecx, eax                                            ; load the number
  call      GetMonitorWidth                                     ; get its width
  mov       esi, eax                                            ; keep the width
  mov       ecx, ebx                                            ; load the number
  call      GetMonitorHeight                                    ; get its height
  mov       edi, eax                                            ; keep the height
.Fit_Window_Size:
  lea       eax, [rdi*2]                                        ; load the height twice
  xor       edx, edx                                            ; clear the upper half
  mov       ecx, 3                                              ; load the divisor
  div       ecx                                                 ; calculate height of the window
  sub       edi, eax                                            ; calculate the free rows
  shl       eax, 4                                              ; multiply by 16
  xor       edx, edx                                            ; clear the upper half
  mov       ecx, 9                                              ; load the divisor
  div       ecx                                                 ; calculate width of the window
  sub       esi, eax                                            ; calculate the free columns
  mov       ecx, eax                                            ; load the width
  imul      edx, eax, 9                                         ; multiply by 9
  shr       edx, 4                                              ; calculate the height again
  call      SetWindowSize                                       ; set the size
  mov       ecx, esi                                            ; load the free columns
  sar       ecx, 1                                              ; put half of them to the left
  mov       edx, edi                                            ; load the free rows
  sar       edx, 1                                              ; put half of them above
  call      SetWindowPosition                                   ; move the window
.Fit_Window_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Opens the window.
;
; @details The game always starts in a window with a fixed size. The menu changes
;          to the full screen. The window stays hidden until it has its size.
;
; @param   None
; @retval  eax  1 if the window is open, else 0
;
Open_Window:
.Open_Window_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Open_Window_Open:
  mov       ecx, FLAG_VSYNC_HINT|FLAG_WINDOW_HIDDEN             ; load what the window can do
  call      SetConfigFlags                                      ; set it before the window opens
  mov       ecx, WINDOW_WIDTH                                   ; load first width
  mov       edx, WINDOW_HEIGHT                                  ; load first height
  mov       r8, [Game_Config+Config.title]                      ; load name of the game
  lea       rax, [Main_Title]                                   ; load name of the engine
  test      r8, r8                                              ; test the name
  cmovz     r8, rax                                             ; use the engine without a game
  call      InitWindow                                          ; open the window
  call      IsWindowReady                                       ; test the window
  movzx     eax, al                                             ; extend the result
  test      eax, eax                                            ; test the result
  jz        .Open_Window_Pop_Registers                          ; branch if there is none
  call      GetWindowHandle                                     ; get the window
  mov       rcx, rax                                            ; load the window
  call      PlatformSetIcons                                    ; set the icons
  xor       ecx, ecx                                            ; load no key
  call      SetExitKey                                          ; Escape opens the menu
  call      Fit_Window                                          ; set size and place
  mov       ecx, FLAG_WINDOW_HIDDEN                             ; load the hidden state
  call      ClearWindowState                                    ; show the window
  mov       eax, 1                                              ; load result, the window is open
.Open_Window_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Starts a map.
;
; @details Also used to go to the next map. What the player owns stays.
;
; @param   None
; @retval  None
;
global MapEnter
MapEnter:
.MapEnter_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.MapEnter_Load:
  mov       dword [Main_Playing], 0                             ; nothing can be drawn yet
  mov       rcx, [Game_Options+Options.map]                     ; load name of the map
  call      MapLoad                                             ; load the map
  test      eax, eax                                            ; test result
  jz        .MapEnter_Pop_Registers                             ; branch if there is none
  call      MoversLoad                                          ; find lifts and doors
  call      LooksLoad                                           ; find textures that change
  call      SwitchesLoad                                        ; find switches
  mov       ecx, 1                                              ; load lifts and doors
  call      ViewLoad                                            ; send them to the graphics card
  xor       ecx, ecx                                            ; load all that stands still
  call      ViewLoad                                            ; send it to the graphics card
  mov       [Main_Playing], eax                                 ; remember if the map can be drawn
  call      PlayerStart                                         ; put the player at the start
  call      ExitStart                                           ; watch the exits of this map
  call      EffectsClear                                        ; forget missiles and smoke
  call      ItemsLoad                                           ; put weapons and ammunition on the map
  call      EnemiesLoad                                         ; put the enemies on the map
  mov       dword [Health_Berserk], 0                           ; the fists are weak
  mov       dword [Keys_Owned], 0                               ; every map has its own keys
  call      EventEnter                                          ; take the others along
.MapEnter_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Prepares everything and starts the first map.
;
; @details Without a map the list of lumps is shown.
;
; @param   None
; @retval  None
;
Start_Game:
.Start_Game_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Start_Game_Prepare:
  call      TexInit                                             ; prepare textures
  call      LooksInit                                           ; read the list of animations
  call      ViewInit                                            ; prepare the shaders
  call      MapEnter                                            ; start the first map
  cmp       dword [Main_Playing], 0                             ; test for a map
  je        .Start_Game_Pop_Registers                           ; branch if there is none
  call      EffectsLoad                                         ; load missiles and smoke
  call      WeaponLoad                                          ; load pictures and sounds of the weapons
  call      WeaponStart                                         ; give the first weapons
  call      HealthStart                                         ; give full health
  call      BoothLoad                                           ; load the picture of the Booth mode
  mov       dword [Main_Details], 1                             ; show the details at the start
  call      DisableCursor                                       ; keep the mouse in the window
.Start_Game_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Draws the details of the picture.
;
; @details F1 hides and shows them.
;
; @param   None
; @retval  None
;
Draw_Details:
.speed                        equ 32                            ; place of argument 5
.Draw_Details_Push_Registers:
  sub       rsp, 56                                             ; reserve space on the stack
.Draw_Details_Key:
  mov       ecx, KEY_F1                                         ; load the key
  call      IsKeyPressed                                        ; test the key
  movzx     eax, al                                             ; keep the result byte only
  xor       [Main_Details], eax                                 ; change if it is pressed
  cmp       dword [Main_Details], 0                             ; test if they are wanted
  je        .Draw_Details_Pop_Registers                         ; branch if they are not
  call      GetFPS                                              ; get pictures per second
  mov       [rsp+.speed], eax                                   ; store them as argument 5
  lea       rcx, [Main_Details_Format]                          ; load the format
  lea       rdx, [Game_Options+Options.map]                     ; load name of the map
  mov       r8d, [View_Width]                                   ; load width of the window
  imul      r8d, [View_Scale]                                   ; calculate width of the scene
  mov       r9d, [View_Height]                                  ; load height of the window
  imul      r9d, [View_Scale]                                   ; calculate height of the scene
  call      TextFormat                                          ; write the line
  mov       rcx, rax                                            ; load the line
  mov       edx, 1                                              ; load the column
  xor       r8d, r8d                                            ; load the row
  mov       r9d, WHITE                                          ; load the color
  call      BrowserCell                                         ; draw the line
.Draw_Details_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Moves lifts and doors.
;
; @details Sends their surfaces again if something moved.
;
; @param   None
; @retval  None
;
Move_Map:
.Move_Map_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  call      LooksUpdate                                         ; move the clock of the animations
  call      MoversUpdate                                        ; move lifts and doors
  call      SwitchesUpdate                                      ; let switches come back
  or        eax, [Movers_Moved]                                 ; add what moved
  jz        .Move_Map_Pop_Registers                             ; branch if nothing moved
  mov       ecx, 1                                              ; load lifts and doors
  call      ViewLoad                                            ; send them again
.Move_Map_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Runs the map for one frame.
;
; @details Everything moves, then the picture is drawn.
;
; @param   None
; @retval  None
;
Run_World:
.Run_World_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  call      Move_Map                                            ; move lifts and doors
  call      PlayerUpdate                                        ; move the player
  cmp       dword [Health_Dead], 0                              ; test the player
  jne       .Run_World_Booth                                    ; branch if the player is dead
  call      ExitUpdate                                          ; look for an exit
.Run_World_Booth:
  call      BoothUpdate                                         ; run the Booth mode
  call      SpriteClear                                         ; forget the sprites of the last frame
  call      ItemsUpdate                                         ; show what lies on the map
  call      EnemiesUpdate                                       ; move the enemies
  call      MatesUpdate                                         ; move the other players
  call      EffectsUpdate                                       ; move missiles and smoke
  call      HealthUpdate                                        ; run the health
  cmp       dword [Health_Dead], 0                              ; test the player
  jne       .Run_World_View                                     ; branch if the player is dead
  call      WeaponUpdate                                        ; run the weapon
.Run_World_View:
  call      ViewDraw                                            ; draw the map
  call      Draw_Details                                        ; draw the details
  cmp       dword [Menu_Open], 0                                ; test for the menu
  jne       .Run_World_Mode                                     ; branch if it covers the display
  call      HudDraw                                             ; draw the display
.Run_World_Mode:
  call      BoothDraw                                           ; draw the Booth mode
.Run_World_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Draws what belongs to the game now.
;
; @details The menu stops a game without others. With others the map goes on behind
;          it, because nobody can stop the time for everybody.
;
; @param   ecx  1 if the menu is open, else 0
; @retval  None
;
Draw_Map:
.Draw_Map_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  cmp       dword [Exit_Shown], 0                               ; test for the end of the map
  jne       .Draw_Map_Finished                                  ; branch if it is finished
  test      ecx, ecx                                            ; test the menu
  jz        .Draw_Map_Run                                       ; branch if it is closed
  cmp       dword [Net_Role], ROLE_HOST                         ; test for a game with others
  jae       .Draw_Map_Run                                       ; branch if the time goes on
  call      ViewDraw                                            ; draw the map as it was
  jmp       .Draw_Map_Pop_Registers                             ; branch to the end
.Draw_Map_Run:
  call      Run_World                                           ; run the map
  jmp       .Draw_Map_Pop_Registers                             ; branch to the end
.Draw_Map_Finished:
  call      SwitchesUpdate                                      ; test the switch of the exit
  test      eax, eax                                            ; test result
  jz        .Draw_Map_Sprites                                   ; branch if it did not change
  mov       ecx, 1                                              ; load the part that moves
  call      ViewLoad                                            ; make its surfaces
.Draw_Map_Sprites:
  call      SpriteClear                                         ; remove all sprites
  call      ViewDraw                                            ; draw the map
  call      ExitDraw                                            ; draw the result
.Draw_Map_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Draws the map, or the list of lumps without a map.
;
; @details The menu lies over the picture.
;
; @param   None
; @retval  None
;
Draw_Screen:
.Draw_Screen_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  call      MenuUpdate                                          ; run the menu
  mov       ebx, eax                                            ; keep if it is open
  cmp       dword [Main_Playing], 0                             ; test for a map
  je        .Draw_Screen_List                                   ; branch if there is none
  mov       ecx, ebx                                            ; load the menu
  call      Draw_Map                                            ; draw the map
  jmp       .Draw_Screen_Menu                                   ; branch to the menu
.Draw_Screen_List:
  test      ebx, ebx                                            ; test the menu
  jnz       .Draw_Screen_Menu                                   ; branch if it is open
  call      BrowserUpdate                                       ; run the list
  call      BrowserDraw                                         ; draw the list
.Draw_Screen_Menu:
  test      ebx, ebx                                            ; test the menu
  jz        .Draw_Screen_Pop_Registers                          ; branch if it is closed
  call      MenuDraw                                            ; draw it
.Draw_Screen_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Starts a game with others if the command line asks for one.
;
; @details For tests, and for a shortcut to a friend.
;
; @param   None
; @retval  None
;
Start_Others:
.Start_Others_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
  mov       rcx, [Game_Options+Options.host]                    ; load the address to listen at
  test      rcx, rcx                                            ; test it
  jz        .Start_Others_Join                                  ; branch if there is none
  call      NetHost                                             ; start a game for others
.Start_Others_Join:
  mov       rcx, [Game_Options+Options.join]                    ; load the address of a host
  test      rcx, rcx                                            ; test it
  jz        .Start_Others_Pop_Registers                         ; branch if there is none
  call      NetJoin                                             ; go to the host
.Start_Others_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Runs one frame.
;
; @details With -shot it saves the picture of one frame.
;
; @param   None
; @retval  eax  1 to go on, 0 to quit
;
Run_Frame:
.Run_Frame_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Run_Frame_Draw:
  call      MusicUpdate                                         ; keep the music going
  call      NetUpdate                                           ; hear what the others do
  call      BeginDrawing                                        ; start the picture
  mov       ecx, BLACK                                          ; load the color
  call      ClearBackground                                     ; clear the picture
  call      Draw_Screen                                         ; draw the map or the list
  call      EndDrawing                                          ; show the picture
.Run_Frame_Shot:
  inc       dword [Main_Frame]                                  ; count the frame
  mov       rcx, [Game_Options+Options.shot]                    ; load path of the picture
  mov       eax, [Menu_Quit]                                    ; load the wish to quit
  xor       eax, 1                                              ; load result, go on without it
  jz        .Run_Frame_Pop_Registers                            ; branch if the player quits
  test      rcx, rcx                                            ; test the path
  jz        .Run_Frame_Pop_Registers                            ; branch if no picture is wanted
  cmp       dword [Main_Frame], SHOT_FRAME                      ; compare with the frame to save
  jb        .Run_Frame_Pop_Registers                            ; branch if it is too early
  call      TakeScreenshot                                      ; save the picture
  xor       eax, eax                                            ; load result, quit
.Run_Frame_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Starts the engine.
;
; @details Everything is loaded before the window opens, except for the music.
;
; @param   ecx  number of words of the command line
; @param   rdx  address of the list of words
; @retval  eax  0 after a normal end, 1 if there is no window
;
global main
main:
.main_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.main_Load:
  call      OptionsRead                                         ; read the command line
  call      ConfigLoad                                          ; read game.cfg
  call      Load_Wads                                           ; load the WAD files
  call      Choose_Map                                          ; choose the first map
  call      Open_Window                                         ; open the window
  test      eax, eax                                            ; test result
  mov       eax, 1                                              ; load result, there is no window
  jz        .main_Pop_Registers                                 ; branch if it is not open
  call      InitAudioDevice                                     ; open the sound device
  mov       rcx, [Game_Config+Config.music]                     ; load the music of game.cfg
  call      MusicPlay                                           ; play it without end
  call      Start_Game                                          ; start the first map
  call      Start_Others                                        ; start a game with others
.main_Frame:
  call      WindowShouldClose                                   ; test for the end
  test      al, al                                              ; test result
  jnz       .main_Close                                         ; branch if the player quits
  call      Run_Frame                                           ; run one frame
  test      eax, eax                                            ; test result
  jnz       .main_Frame                                         ; branch until it is over
.main_Close:
  call      NetClose                                            ; say goodbye to the others
  call      MusicStop                                           ; stop the music
  call      SoundUnload                                         ; release the sounds
  call      CloseAudioDevice                                    ; close the sound device
  call      CloseWindow                                         ; close the window
  call      WadUnload                                           ; release the WAD files
  xor       eax, eax                                            ; load result, a normal end
.main_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Main_Details_Format:
  db        "%.8s  %d x %d  %d FPS", 0                          ; details of the picture
Main_Title:
  db        "FighterVex", 0                                     ; name of the engine

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global Main_Playing                                             ; accessible to other modules
Main_Playing:
  resd      1                                                   ; 1 while a map is on the screen
Main_Details:
  resd      1                                                   ; 1 to show the details
Main_Frame:
  resd      1                                                   ; number of frames so far
