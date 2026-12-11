#ifndef CE437_WELCOME_START_H
#define CE437_WELCOME_START_H

#include <stdbool.h>
#include <stdint.h>

typedef enum {
    WELCOME_IDLE = 0,
    WELCOME_FIRST_FLASH = 1,
    WELCOME_GAP = 2,
    WELCOME_SECOND_FLASH = 3,
    WELCOME_SETTLE = 4,
    WELCOME_ROTATION = 5
} WelcomePhase;

typedef struct {
    bool ignition_on;
    bool sampled_pressed;
    bool stable_pressed;
    uint32_t sample_changed_at;
    uint32_t started_at;
    WelcomePhase phase;
} WelcomeStart;

void welcome_start_init(WelcomeStart *state, uint32_t now_ms, bool button_pressed, bool ignition_on);
/* CAN command 3, value 1: ACK success only when this returns true. */
bool welcome_start_request(WelcomeStart *state, uint32_t now_ms, bool parked_and_clear);
void welcome_start_update(WelcomeStart *state, uint32_t now_ms, bool button_pressed, bool parked_and_clear);
bool welcome_start_lamps_on(const WelcomeStart *state);

#endif
