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
// File:    map_dump.c
// Desc:    Load a map with the engine, check its surfaces and walk through it.
// Created: 2026

#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/** @brief Number of steps of the walk. */
#define STEPS 4000
/** @brief Number of bullets. */
#define SHOTS 400
/** @brief Places that are tested on the way of a bullet. */
#define PARTS 64
/** @brief Texture that stands for the sky. */
#define SKY 1

/** @brief One corner, laid out like Corner in structs.inc. */
typedef struct {
    float x, y, z;    ///< Place on the map.
    float u, v;       ///< Place in the texture.
    float light;      ///< Light from 0 to 1.
    uint32_t texture; ///< Number of the texture.
    uint32_t pad;     ///< Keeps the size a power of 2.
} Corner;

/** @brief One texture, laid out like Texture in structs.inc. */
typedef struct {
    char name[8];        ///< Packed name.
    uint32_t id, kind;   ///< Number of the picture and kind.
    float width, height; ///< Size in map units.
    uint64_t pad;        ///< Keeps the size a power of 2.
} Texture;

/** @brief One sector, laid out like MapSector in structs.inc. */
typedef struct {
    float floor, ceiling, light;             ///< Heights and light.
    uint32_t floor_texture, ceiling_texture; ///< Textures.
    uint32_t special, tag, pad;              ///< Type and tag.
} Sector;

/** @brief One thing, laid out like MapThing in structs.inc. */
typedef struct {
    float x, y, angle;    ///< Place and angle.
    uint32_t type, flags; ///< Type and flags.
    uint32_t pad[3];      ///< Keeps the size a power of 2.
} Thing;

/** @brief Somebody on the map, laid out like Body in structs.inc. */
typedef struct {
    float x, y, z, ground; ///< Place, and the ground below.
    float radius, height;  ///< Size.
    uint32_t kind, tough;  ///< Kind, and if explosions do not hurt.
} Body;

/** @brief Textures of the engine, here only their sizes matter. */
Texture Tex_Table[4096];
/** @brief Surfaces that MeshBuild makes. */
extern Corner *Mesh_Surfaces;
/** @brief Things of the map. */
extern Thing *Map_Things;
/** @brief Sectors of the map. */
extern Sector *Map_Sectors;
/** @brief Numbers of vertices, sectors, sides, lines and things. */
extern int Map_Vertex_Count, Map_Sector_Count, Map_Side_Count, Map_Line_Count, Map_Thing_Count;
/** @brief First corner of each texture. */
extern uint32_t Mesh_First[];
/** @brief Load a WAD. @param path Path of the file. @return 1 if loaded, else 0. */
int WadAdd(const char *path);
/** @brief Pack a lump name. @param name The name. @return The packed name. */
uint64_t WadPackName(const char *name);
/** @brief Load a map. @param name Packed name. @return 1 if loaded, else 0. */
int MapLoad(uint64_t name);
/** @brief Release the map. */
void MapUnload(void);
/** @brief Find a sector. @param x X. @param y Y. @return The sector, or NULL. */
const Sector *MapFindSector(float x, float y);
/** @brief Make all surfaces. @param moving 0 for all that stands still. @return Number of surfaces. */
int MeshBuild(int moving);
/** @brief Sort all surfaces. @return Six corners for each. */
Corner *MeshSort(void);
/** @brief Test a body. @param body The body. @return 1 if it is clear of walls. */
int BodyFits(const Body *body);
/** @brief Find the ground. @param body The body. */
void BodyFindGround(Body *body);
/** @brief Move a body. @param body The body. @param x Way along X. @param y Way along Y. */
void BodyMove(Body *body, float x, float y);
/** @brief Part of the way until the hit. */
extern float Trace_Part;
/** @brief Follow a way. @param start Start. @param way Way. @return 0 if it is free. */
int Trace(const float *start, const float *way);

/**
 * @brief Stand in for the texture system, which needs a graphics card.
 *
 * @param name  Name in the map.
 * @param kind  Kind of the texture.
 * @return int  1 for the sky, 0 for no texture, 2 for all others.
 */
int TexFind(const char *name, int kind) {
    (void)kind;
    if (name[0] == '-' || name[0] == 0) return 0;
    return strncmp(name, "F_SKY1", 8) == 0 ? SKY : 2;
}

/** @brief Stand in for switches. @param line Line. @param side Its side. @return The same side. */
const void *SwitchSide(const void *line, const void *side) { return (void)line, side; }

/** @brief Calculate the area of a flat surface. @param c Its corners. @return The area. */
static double flat_area(const Corner *c) {
    return fabs(((double)c[1].x - c[0].x + c[2].x - c[3].x) * ((double)c[2].y - c[0].y)) / 2;
}

/**
 * @brief Test if the sector below the middle of a floor has the same height.
 *
 * @param c     Corners of the floor.
 * @return int  1 if it is the right one, or if the floor is too thin to tell.
 */
static int right_sector(const Corner *c) {
    float x = (c[0].x + c[1].x + c[2].x + c[3].x) / 4, y = (c[0].y + c[2].y) / 2;
    const Sector *sector = MapFindSector(x, y);
    return flat_area(c) < 4 || (sector && sector->floor == c->z);
}

/** @brief Add up all floors, and look up the sector of each. @param count Number of surfaces. */
static void check_floors(int count) {
    double area = 0;
    int wrong = 0;
    for (int i = 0; i < count; i++) {
        const Corner *c = Mesh_Surfaces + 4 * i;
        if (c[0].z != c[2].z) break;
        area += flat_area(c) / 2;
        if (i % 2 == 0) wrong += !right_sector(c);
    }
    printf("floors|%.1f|%d\n", area, wrong);
}

/** @brief Check that sorting keeps all corners. @param count Number of surfaces. */
static void check_sorting(int count) {
    Corner *corners = MeshSort();
    uint32_t wrong = Mesh_First[3] != 6u * count;
    for (uint32_t t = 0; t < 3; t++)
        for (uint32_t i = Mesh_First[t]; i < Mesh_First[t + 1]; i++) wrong += corners[i].texture != t;
    printf("sorting|%u\n", wrong);
    free(corners);
}

/** @brief Find the start of the player. @return The start, or NULL. */
static const Thing *find_start(void) {
    for (int i = 0; i < Map_Thing_Count; i++)
        if (Map_Things[i].type == 1) return Map_Things + i;
    return NULL;
}

/**
 * @brief Make one long step and test the new place.
 *
 * @param body   Who walks.
 * @param angle  Direction.
 * @return int   1 if the body is in a wall or outside of the map, else 0.
 */
static int walk_step(Body *body, float angle) {
    BodyMove(body, 40 * cosf(angle), 40 * sinf(angle));
    body->z = body->ground;
    return !BodyFits(body) || !MapFindSector(body->x, body->y);
}

/** @brief Walk around by chance and count bad places. */
static void check_walk(void) {
    const Thing *start = find_start();
    if (!start) return;
    Body body = {start->x, start->y, 1e5f, 0, 16, 56};
    BodyFindGround(&body);
    body.z = body.ground;
    int wrong = 0;
    float angle = start->angle, far = 0;
    for (int i = 0; i < STEPS; i++) {
        if (i % 16 == 0) angle = (float)(rand() % 628) / 100;
        wrong += walk_step(&body, angle);
        far = fmaxf(far, hypotf(body.x - start->x, body.y - start->y));
    }
    printf("walk|%d|%.0f\n", wrong, far);
}

/**
 * @brief Test if a place is in the air.
 *
 * @param p     X, Y and height.
 * @param gap   Distance that still counts as air.
 * @return int  1 if it is between floor and ceiling, else 0.
 */
static int in_air(const float *p, float gap) {
    const Sector *s = MapFindSector(p[0], p[1]);
    return s && p[2] >= s->floor - gap && p[2] <= s->ceiling + gap;
}

/** @brief Find a place on a way. @param p The place. @param a Start. @param w Way. @param t Part. */
static void go(float *p, const float *a, const float *w, float t) {
    for (int i = 0; i < 3; i++) p[i] = a[i] + w[i] * t;
}

/**
 * @brief Shoot once and compare the way with many single places on it.
 *
 * @param a     Start.
 * @param w     Way.
 * @param bad   Counts places in walls, and hits without anything behind them.
 * @return int  1 if something was hit, else 0.
 */
static int shoot(const float *a, const float *w, int *bad) {
    float p[4], length = hypotf(hypotf(w[0], w[1]), w[2]);
    int hit = Trace(a, w);
    for (int i = 1; i < PARTS; i++) {
        go(p, a, w, Trace_Part * i / PARTS);
        bad[0] += !in_air(p, 0.1f);
    }
    go(p, a, w, Trace_Part + 0.1f / length);
    bad[1] += hit && in_air(p, -0.01f);
    return hit != 0;
}

/** @brief Shoot by chance from floors where the player fits. @param count Number of surfaces. */
static void check_shots(int count) {
    int bad[2] = {0, 0}, hits = 0, shots = 0;
    for (int i = 0; i < SHOTS; i++) {
        const Corner *c = Mesh_Surfaces + 4 * (rand() % count);
        float a[4] = {(c[0].x + c[2].x) / 2, (c[0].y + c[2].y) / 2, c[0].z + 41};
        float turn = (float)(rand() % 6283) / 1000, w[4] = {3000 * cosf(turn), 3000 * sinf(turn)};
        w[2] = (float)(rand() % 2000 - 1000);
        Body body = {a[0], a[1], c[0].z, c[0].z, 16, 56};
        if (c[0].z != c[2].z || !in_air(a, -0.1f) || !BodyFits(&body)) continue;
        hits += shoot(a, w, bad), shots++;
    }
    printf("shots|%d|%d|%d|%d\n", shots, hits, bad[0], bad[1]);
}

/** @brief Give all textures a size. */
static void size_textures(void) {
    for (int i = 0; i < 4096; i++) Tex_Table[i].width = Tex_Table[i].height = 64;
}

/**
 * @brief Load one map and print the results.
 *
 * @param argc  Number of words.
 * @param argv  WAD file and name of the map.
 * @return int  0 always.
 */
int main(int argc, char **argv) {
    size_textures();
    if (argc < 3 || !WadAdd(argv[1])) return 1;
    int loaded = MapLoad(WadPackName(argv[2]));
    printf("map|%d|%d|%d|%d|%d|%d\n", loaded, Map_Vertex_Count, Map_Sector_Count, Map_Side_Count,
           Map_Line_Count, Map_Thing_Count);
    if (!loaded) return 0;
    int count = MeshBuild(0);
    check_floors(count);
    check_sorting(count);
    check_walk();
    check_shots(count);
    MapUnload();
    return 0;
}
