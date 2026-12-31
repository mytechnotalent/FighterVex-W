# FighterVex: how to build it with your own sounds, music and WAD

You can change sounds, music and maps without compiling. You only need to compile when you change the assembler files in `src`.

## Good to know first

- Work with copies. Keep `game.wad` as it is and make your own files next to it.
- `game.cfg` says which files the game uses. All paths start at the folder of the game.
- The WADs are loaded in this order: `base`, `pack`, `wad`. If two WADs have an entry with the same name, the **later** one wins. That is how your sound replaces an old one.

## 1. Compile the game

You need NASM, MSYS2 with `gcc`, and PowerShell 7. The finished sound and graphics library is already in `lib`, so one command is enough:

```powershell
.\build.ps1
```

It takes a few seconds and makes `FighterVex.exe`. If `gcc.exe` is in another folder than `C:\msys64\mingw64\bin`, name it:

```powershell
.\build.ps1 -Mingw "D:\tools\mingw64\bin"
```

Only if you change raylib in `vendor`, or if `lib` is missing, build the library first:

```powershell
.\tools\build_raylib.ps1
```

## 2. Your own music

1. Put your file into `assets/music`. It can be OGG, MP3, WAV, FLAC or QOA.
2. Change one line in `game.cfg`:

```text
music = assets/music/my_song.ogg
```

3. Start the game. The music repeats without end.

Tracker modules (`.mod`, `.xm`, `.it`) and MIDI do not work. Export them as OGG or WAV first, for example with OpenMPT.

## 3. Your own sounds

1. Make a folder, for example `my_sounds`.
2. Save each sound as WAV or OGG. The **name of the file** says which sound it replaces, with 8 letters at most:

| File | Sound |
| --- | --- |
| `DSPISTOL.wav` | pistol |
| `DSSHOTGN.wav` | shotgun |
| `DSDSHTGN.wav` | double shotgun |
| `DSPLASMA.wav` | plasma gun |
| `DSRLAUNC.wav` | rocket launcher |
| `DSRXPLOD.wav`, `DSBAREXP.wav` | explosions |
| `DSITEMUP.wav`, `DSWPNUP.wav` | picking up an item or a weapon |
| `DSDOROPN.wav`, `DSDORCLS.wav` | door opens, door closes |
| `DSSWTCHN.wav` | switch |
| `DSPLPAIN.wav`, `DSPLDETH.wav` | player is hurt, player dies |

These are the usual names of Doom. `wads/freedoom2.wad` has all 109 of them, every name that starts with `DS`.

3. Make a copy of the game WAD with your sounds inside. It needs Python:

```text
python tools/add_to_wad.py game.wad my_sounds my_game.wad
```

`game.wad` is only read, and an existing WAD is never overwritten. For a second try, delete `my_game.wad` first or use a new name.

4. Use the new WAD, see step 4.

## 4. Your own WAD

There are two ways.

**Try it once.** Give the WAD to the game. It is loaded last, so it wins:

```text
.\FighterVex.exe my_game.wad
```

**Use it always.** Change `game.cfg`:

```text
wad   = my_game.wad
map   = MAP01
```

To make a new one from nothing, go on with step 5.

## 5. Make a new WAD in Ultimate Doom Builder, step by step

FighterVex has no game configuration of its own, and it needs none. It uses **Doom: Doom 2 (Doom format)**, which every UDB has already.

### A. Set up the game configuration and the resources, once

Resources are the WADs that show you textures, enemies and weapons in the editor. They are not copied into your map.

1. Start UDB. Press F6, or choose **Tools, Game Configurations**.
2. Find **Doom: Doom 2 (Doom format)** in the list on the left and set its check mark. Take the one with "Doom:" in front, not "Boom:" or "Eternity:".
3. Open the tab **Resources**.
4. Press **Add Resource**, open the tab **From WAD File** and choose `wads\freedoom2.wad` of the FighterVex folder. Press OK. It must be the **first** one in the list.
5. Press **Add Resource** again and choose `wads\otex.wad` in the same way. It is the second one.
6. Leave all other check marks empty and press OK.

Every new map now gets both WADs by itself.

### B. Make the map

1. Press Ctrl+N, or choose **File, New Map**.
2. Game Configuration: **Doom: Doom 2 (Doom format)**. Level name: `MAP01`. The list of resources below must show both WADs. Press OK.
3. Press Ctrl+D to draw. Click the corners of a room and click the first corner again to close it. 512 x 512 units is a good size to begin with.
4. Press S for sectors and right-click the room. Choose textures for floor and ceiling and set the heights, for example floor 0 and ceiling 128.
5. Press L for lines, select the walls and right-click them. Choose a middle texture. Take names that begin with `O`, they come from OTEX.
6. Press T for things and right-click into the room. Choose **Player 1 start**, number 1. Without it the map does not start.
7. Put in more things the same way, for example a shotgun (2001), shells (2008) or an imp (3001).
8. Press W to look at the room in 3D, and W again to go back.

### C. Save it as your own WAD

1. Press Ctrl+S.
2. Save it in the FighterVex folder as `my_map.wad`. **Do not choose `game.wad`**, that is the finished level.

### D. Set up the test key, once

UDB can't start a program that lies in a OneDrive folder. It says "Unable to start the test program, Unknown error (0xfffffffe)". On many computers the Desktop is such a folder. So UDB gets a small starter outside of OneDrive, and the starter runs the game right here.

1. Open PowerShell 7 in the FighterVex folder and make the starter:

```powershell
.\tools\make_udb_start.ps1
```

It shows you the path of the new file, for example `C:\Users\YOU\FighterVex\FighterVex.bat`. Copy this path.

2. In UDB press F6, choose **Doom: Doom 2 (Doom format)** and open the tab **Testing**.
3. Press the button next to **Application**. Set the file type at the bottom right to **Batch Files (*.bat)**, paste the path into **File name** and press Open. Then press OK.
4. From now on F9 starts your map in FighterVex. A small black window stays open behind the game and closes with it.

If you move the FighterVex folder, run the script again.

### E. Play it

Try it once:

```text
.\FighterVex.exe my_map.wad -warp 1
```

Use it always, with two lines in `game.cfg`:

```text
wad   = my_map.wad
map   = MAP01
```

You can add your own sounds to this WAD too, with the command of step 3.

## 6. Change the engine

1. Change a file in `src`, for example the number `VOICES` in `src/sound.asm`. It says how often a sound can overlap itself.
2. Compile again, see step 1.
3. Check the code and test the engine:

```text
python tools/check_standard.py
python tests/test_engine.py
```

## If something does not work

| What you see | What to do |
| --- | --- |
| Old sound is still there | Check the name of the file, and that `game.cfg` names your WAD |
| Your sound is silent | Save it as WAV with 16 bits. Very short sounds are skipped |
| No music | Check the path in `game.cfg`. The kind of the file must be one from step 2 |
| UDB shows no textures or enemies | The resources are missing. Press F2 in the open map and add both WADs, see step 5 A |
| The game starts another map | Check `wad` and `map` in `game.cfg`. The name must be the level name from UDB |
| `exists already` | The helper never overwrites a WAD. Choose another name |
| `Assembling ... failed` | Read the line above it. It names the file and the line |

If you share your version, look into `CREDITS.md` first. OTEX is not for commercial use, and your own sounds and music need a licence that allows sharing.
