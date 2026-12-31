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
// File:    weapon_dump.c
// Desc:    Fire every weapon without a screen and count what happens.
// Created: 2026

#include <math.h>
#include <stdint.h>
#include <stdio.h>

/** @brief Seconds that each trigger is held. */
#define SECONDS 20
/** @brief Number of weapons. */
#define WEAPONS 9

/** @brief Something to pick up, laid out like Pickup in structs.inc. */
typedef struct {
    int type, weapon, ammo, amount; ///< What it is and what is in it.
    char sprite[8];                 ///< Name of the sprite.
    const char *title;              ///< Name for the player.
} Pickup;

/** @brief Time of a frame. */
float Player_Time;
/** @brief Speed of the player. */
float Player_Speed[4];
/** @brief Place of the player. */
float Player_Body[8];
/** @brief Eye and axes: right, up, forward. */
float Player_View[12] = {0, 0, 41, 0, -1, 0, 0, 0, 1, 1, 0, 0};
/** @brief 1 if the fists are strong. */
int Health_Berserk;
/** @brief 1 if ammunition never ends. */
int Booth_On;
/** @brief End of a bullet. */
float Trace_Place[4];
/** @brief Kinds of effects, here only their addresses matter. */
int Effect_Ball, Effect_Plasma, Effect_Puff, Effect_Rocket;
/** @brief State of the weapons. */
extern int Weapon_Owned, Weapon_Now, Weapon_Next, Weapon_Ammo[4];
/** @brief Give the first weapons. */
void WeaponStart(void);
/** @brief Run one frame. */
void WeaponUpdate(void);
/** @brief Give something. @param pickup What it is. @return Packed name of a sound, or 0. */
uint64_t WeaponGive(const Pickup *pickup);

/** @brief Counts bullets, missiles, and the largest spread to the side and upward. */
static float bullets, missiles, side, high;
/** @brief Counts noises and damage. */
static int noises, damage;
/** @brief Trigger, and the key that was pressed. */
static int trigger, pressed;

/** @brief Stand in for the mouse. @param button Button. @return Trigger. */
int IsMouseButtonDown(int button) { return button == 0 && trigger; }
/** @brief Stand in for held keys. @param key Key. @return 0 always. */
int IsKeyDown(int key) { return key < 0; }
/** @brief Stand in for pressed keys. @param key Key. @return 1 for the right key. */
int IsKeyPressed(int key) { return key == pressed; }
/** @brief Stand in for the wheel. @return 0 always. */
float GetMouseWheelMove(void) { return 0; }
/** @brief Stand in for the map. @param x X. @param y Y. @return No sector. */
void *MapFindSector(float x, float y) { return x > y ? NULL : NULL; }
/** @brief Stand in for sounds. @param name Name. */
void SoundFind(uint64_t name) { (void)name; }
/** @brief Stand in for sounds. @param name Name. */
void SoundPlay(uint64_t name) { (void)name; }
/** @brief Stand in for the menu. */
int Menu_Open;
/** @brief Stand in for the game with others. */
void EventSound(void) {}
/** @brief Stand in for sprites. */
void SpriteScreen(void) {}
/** @brief Stand in for textures. @return No texture. */
int TexFind(void) { return 0; }

/** @brief Count missiles. @param kind Kind of the effect. */
void EffectAdd(const int *kind) { missiles += kind != &Effect_Puff; }

/** @brief Stand in for the dice. @param sides Sides. @return The largest number. */
int DiceRoll(int sides) { return sides; }
/** @brief Count a noise. */
void NoiseMake(void) { noises++; }

/** @brief Count a bullet. @param start Start. @param way Way. @param hurt Damage. @return A hit. */
int FightBullet(const float *start, const float *way, int hurt) {
    (void)start;
    damage += hurt;
    bullets++;
    side = fmaxf(side, fabsf(way[1] / way[0]));
    high = fmaxf(high, fabsf(way[2] / way[0]));
    return 1;
}

/** @brief Run the weapons. @param seconds How long. @param rate Frames per second. */
static void run(float seconds, int rate) {
    Player_Time = 1.0f / rate;
    for (int i = 0; i < seconds * rate; i++) WeaponUpdate(), pressed = 0;
}

/** @brief Hold a weapon and its trigger. @param weapon Number. @param rate Frames per second. */
static void fire(int weapon, int rate) {
    WeaponStart();
    Weapon_Owned = 0x1FF;
    Weapon_Next = weapon;
    for (int i = 0; i < 4; i++) Weapon_Ammo[i] = 100000;
    trigger = 0, run(1, rate);
    bullets = missiles = side = high = 0, noises = damage = 0;
    trigger = 1, run(SECONDS, rate);
    int used = 0;
    for (int i = 0; i < 4; i++) used += 100000 - Weapon_Ammo[i];
    printf("fire|%d|%d|%.0f|%.0f|%d|%.3f|%.3f|%d|%d\n", weapon, rate, bullets, missiles, used, side, high, noises, damage);
}

/** @brief Pick something up and print the result. @param p What it is. */
static void give(Pickup p) {
    uint64_t sound[2] = {WeaponGive(&p), 0};
    printf("give|%s|%d|%d|%d|%d|%d\n", (char *)sound, Weapon_Next, Weapon_Ammo[0], Weapon_Ammo[1],
           Weapon_Ammo[2], Weapon_Ammo[3]);
}

/** @brief Pick up weapons, ammunition and backpacks. */
static void check_gifts(void) {
    WeaponStart();
    give((Pickup){.weapon = 3, .ammo = 1, .amount = 8});
    give((Pickup){.weapon = 3, .ammo = 1, .amount = 80});
    give((Pickup){.weapon = 3, .ammo = 1, .amount = 8});
    give((Pickup){.weapon = -1, .ammo = 4});
    give((Pickup){.weapon = -1, .ammo = 1, .amount = 80});
    give((Pickup){.weapon = 1, .ammo = -1});
}

/** @brief Press a key and print the weapon. @param key Key. */
static void press(int key) {
    pressed = key, run(1, 60);
    printf("key|%c|%d\n", key, Weapon_Now);
}

/** @brief Choose weapons with keys. */
static void check_keys(void) {
    trigger = 0, WeaponStart(), press('3'), press('1');
    Weapon_Owned = 0x1FF;
    for (const char *key = "3345671122"; *key; key++) press(*key);
}

/** @brief Shoot until the pistol is empty, then with endless ammunition. */
static void check_empty(void) {
    trigger = 1, bullets = 0, WeaponStart(), run(60, 60);
    printf("empty|%d|%d\n", Weapon_Now, Weapon_Ammo[0]);
    Booth_On = 1, bullets = 0, WeaponStart(), Weapon_Ammo[0] = 0, run(SECONDS, 60);
    printf("booth|%d|%d|%.0f\n", Weapon_Now, Weapon_Ammo[0], bullets);
}

/** @brief Run all checks. @return 0 always. */
int main(void) {
    for (int weapon = 0; weapon < WEAPONS; weapon++) fire(weapon, 60), fire(weapon, 165), fire(weapon, 20);
    check_gifts();
    check_keys();
    check_empty();
    return 0;
}
