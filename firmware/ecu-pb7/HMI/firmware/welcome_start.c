#include "welcome_start.h"

void welcome_start_init(WelcomeStart *state, uint32_t now_ms, bool button_pressed, bool ignition_on)
{
    *state = (WelcomeStart) {
        .ignition_on = ignition_on,
        .sampled_pressed = button_pressed,
        .stable_pressed = button_pressed,
        .sample_changed_at = now_ms,
        .started_at = now_ms,
        .phase = WELCOME_IDLE
    };
}

bool welcome_start_request(WelcomeStart *state, uint32_t now_ms, bool parked_and_clear)
{
    if (!parked_and_clear) return false;
    if (!state->ignition_on) {
        state->ignition_on = true;
        state->started_at = now_ms;
        state->phase = WELCOME_ROTATION;
    }
    return true;
}

void welcome_start_update(WelcomeStart *state, uint32_t now_ms, bool button_pressed, bool parked_and_clear)
{
    if (button_pressed != state->sampled_pressed) {
        state->sampled_pressed = button_pressed;
        state->sample_changed_at = now_ms;
    }

    if (state->stable_pressed != state->sampled_pressed && now_ms - state->sample_changed_at >= 30u) {
        state->stable_pressed = state->sampled_pressed;
        if (state->stable_pressed && parked_and_clear) {
            if (state->ignition_on) {
                state->ignition_on = false;
                state->phase = WELCOME_IDLE;
            } else {
                welcome_start_request(state, now_ms, parked_and_clear);
            }
        }
    }

    if (!parked_and_clear) {
        state->phase = WELCOME_IDLE;
    }
    if (state->phase == WELCOME_IDLE) {
        return;
    }

    uint32_t elapsed_ms = now_ms - state->started_at;
    if (elapsed_ms < 960u) {
        state->phase = WELCOME_ROTATION;
    } else if (elapsed_ms < 1200u) {
        state->phase = WELCOME_FIRST_FLASH;
    } else if (elapsed_ms < 1380u) {
        state->phase = WELCOME_GAP;
    } else if (elapsed_ms < 1620u) {
        state->phase = WELCOME_SECOND_FLASH;
    } else if (elapsed_ms < 1960u) {
        state->phase = WELCOME_SETTLE;
    } else {
        state->phase = WELCOME_IDLE;
    }
}

bool welcome_start_lamps_on(const WelcomeStart *state)
{
    return state->phase == WELCOME_FIRST_FLASH || state->phase == WELCOME_SECOND_FLASH;
}
