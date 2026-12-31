// MIT License
//
// Copyright (c) 2026 Kevin Thomas
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.
//
// Author:  Kevin Thomas
// Email:   kevin@mytechnotalent.com
// GitHub:  https://github.com/mytechnotalent
// File:    mover_dump.c
// Desc:    Use lifts and doors of a map and print how they move.
// Created: 2026

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/** @brief Frames of one second. */
#define FRAMES 60

/** @brief One sector, laid out like MapSector in structs.inc. */
typedef struct {
    float floor, ceiling, light;             ///< Heights and light.
    uint32_t floor_texture, ceiling_texture; ///< Textures.
    uint32_t special, tag, moves;            ///< Type, tag, and if it moves.
} Sector;

/** @brief One line, laid out like MapLine in structs.inc. */
typedef struct {
    uint32_t start, end, flags; ///< Corners and flags.
    uint32_t special, tag;      ///< Action and tag.
    int32_t front, back, pad;   ///< Sides.
} Line;

/** @brief Place of the player. */
float Player_Body[8] = {0, 0, 0, 0, 16, 56};
/** @brief Time of one frame. */
float Player_Time = 1.0f / FRAMES;
/** @brief Sectors of the map. */
extern Sector *Map_Sectors;
/** @brief Number of sectors. */
extern int Map_Sector_Count;
/** @brief Lines of the map. */
extern Line *Map_Lines;
/** @brief Number of lines. */
extern int Map_Line_Count;

/** @brief Add a WAD. @param path Its path. @return 1 on success. */
int WadAdd(const char *path);
/** @brief Pack a name. @param name The name. @return Packed name. */
uint64_t WadPackName(const char *name);
/** @brief Load a map. @param name Packed name. @return 1 on success. */
int MapLoad(uint64_t name);
/** @brief Find lifts and doors. */
void MoversLoad(void);
/** @brief Move them. @return 1 if something moved. */
int MoversUpdate(void);
/** @brief Use a line. @param line The line. @param how 0 by hand, 1 by walking. */
void MoverTrigger(Line *line, int how);

/** @brief Stand in for textures. @return Always the same one. */
int TexFind(void) { return 2; }
/** @brief Stand in for the game with others. */
int Net_Role;
/** @brief Stand in for switches. */
void SwitchPress(void) {}
/** @brief Stand in for sounds. */
void EventSoundAt(void) {}
/** @brief Stand in for the game with others. */
void EventUse(void) {}
/** @brief Stand in for enemies. @return 0, nobody is there. */
int EnemiesHead(void) { return 0; }

/** @brief Only one player lives. The function uses r9 for its number and its result. */
__asm__(".globl MateNext\nMateNext:\n"
        "test %r9, %r9\nlea Player_Body(%rip), %r9\nje 1f\nxor %r9d, %r9d\n1: ret\n");

/** @brief Use all lines of the map. @param how 0 by hand, 1 by walking. */
static void use_all(int how) {
    for (int i = 0; i < Map_Line_Count; i++)
        if (Map_Lines[i].special) MoverTrigger(Map_Lines + i, how);
}

/** @brief Print the sectors that move. @param second Time. @param moved If something moved. */
static void print_state(int second, int moved) {
    for (int i = 0; i < Map_Sector_Count; i++)
        if (Map_Sectors[i].moves)
            printf("state|%d|%d|%.0f|%.0f\n", second, moved, Map_Sectors[i].floor, Map_Sectors[i].ceiling);
}

/**
 * @brief Use everything at the start and after 12 seconds.
 *
 * @param argc  Number of words.
 * @param argv  WAD file, how to use the lines, and X and Y of the player.
 * @return int  0 on success.
 */
int main(int argc, char **argv) {
    if (argc < 5 || !WadAdd(argv[1]) || !MapLoad(WadPackName("MAP01"))) return 1;
    Player_Body[0] = strtof(argv[3], NULL), Player_Body[1] = strtof(argv[4], NULL);
    MoversLoad();
    for (int second = 0; second <= 14; second++) {
        if (second % 12 == 0) use_all(atoi(argv[2]));
        int moved = 0;
        for (int i = 0; i < FRAMES; i++) moved |= MoversUpdate();
        print_state(second + 1, moved);
    }
    return 0;
}
